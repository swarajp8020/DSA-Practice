package com.cern.analytics.service.impl;

import com.cern.analytics.dto.request.OutreachReportRequest;
import com.cern.analytics.dto.response.OutreachReportResponse;
import com.cern.analytics.dto.response.OutreachReportResponse.*;
import com.cern.analytics.repository.OutreachReportingRepository;
import com.cern.analytics.repository.OutreachReportingRepository.Row;
import com.cern.analytics.service.OutreachReportingService;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.function.ToLongFunction;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;

@Service
public class OutreachReportingServiceImpl implements OutreachReportingService {
    private record Campaign(long journeyId, String refBatchId) {}

    private final OutreachReportingRepository repository;

    public OutreachReportingServiceImpl(OutreachReportingRepository repository) {
        this.repository = repository;
    }

    @Override
    public OutreachReportResponse getBusinessFunnel(OutreachReportRequest request) {
        var result = repository.fetch(request);
        var batches = result.rows().stream().collect(Collectors.groupingBy(
                row -> new Campaign(row.journeyId(), row.refBatchId()), LinkedHashMap::new, Collectors.toList()));
        var reports = batches.values().stream().map(rows -> report(rows, request.channel())).toList();
        long pages = result.total() == 0 ? 0 : 1 + (result.total() - 1) / request.size();
        return new OutreachReportResponse(reports,
                new Pagination(request.page(), request.size(), result.total(), pages));
    }

    private static OutreachDetails report(List<Row> matching, List<String> filter) {
        Row key = matching.get(0);
        var byChannel = matching.stream().collect(Collectors.toMap(Row::channel, r -> r));
        // The Metabase grid includes zero channels. Explicit filters restrict that grid.
        List<Row> rows = List.of("SMS","EMAIL","WHATSAPP","UNKNOWN").stream()
                .filter(ch -> filter.isEmpty() || filter.contains(ch))
                .filter(ch -> !ch.equals("UNKNOWN") || byChannel.containsKey(ch))
                .map(ch -> byChannel.getOrDefault(ch, new Row(key.refBatchId(),key.journeyId(),
                        key.journeyName(),key.date(),ch,0,0,0,0,0,0,0,0,0,0))).toList();
        Row first = rows.get(0);
        var summary = new JourneySummary(sum(rows, Row::sessions), sum(rows, Row::notStarted),
                sum(rows, Row::menu), sum(rows, Row::chose), sum(rows, Row::noNode),
                sum(rows, Row::multiple));
        var outcomes = List.of(
                outcome(rows, "PAY_NOW", "Add money now", Row::pay),
                outcome(rows, "MONEY_COMING_SOON", "Money is coming soon", Row::soon),
                outcome(rows, "UNAWARE_OF_REQUIREMENT", "Unaware of requirement", Row::unaware),
                outcome(rows, "LOW_ACCOUNT_USE", "Rarely use this account", Row::lowUse));
        return new OutreachDetails(first.journeyId(), first.journeyName(), first.refBatchId(),
                first.journeyName(), first.date(),
                rows.stream().map(Row::channel).toList(), summary, outcomes);
    }

    private static JourneyOutcome outcome(List<Row> rows, String code, String label,
                                           ToLongFunction<Row> metric) {
        var channels = rows.stream().map(row ->
                new ChannelCount(row.channel(), metric.applyAsLong(row))).toList();
        return new JourneyOutcome(code, label, sum(rows, metric), channels);
    }

    private static long sum(List<Row> rows, ToLongFunction<Row> metric) {
        return rows.stream().mapToLong(metric).sum();
    }

    @Override
    public List<java.util.Map<String,Object>> compareMetabase(String batchId) {
        var labels = List.of("journey","channel","Total Sessions","Not Started","Reached Options Menu",
                "Chose Any Option","Add money now","Money is coming soon","Unaware of requirement",
                "Rarely use this account");
        return repository.fetchMetabaseReference(batchId).stream().map(item -> {
            Object[] values = (Object[]) item;
            java.util.Map<String,Object> row = new LinkedHashMap<>();
            for (int i=0; i<labels.size(); i++) row.put(labels.get(i),values[i]);
            return row;
        }).toList();
    }
}
