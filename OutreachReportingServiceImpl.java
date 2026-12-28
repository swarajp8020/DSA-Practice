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
        var reports = batches.values().stream().map(OutreachReportingServiceImpl::report).toList();
        long pages = result.total() == 0 ? 0 : 1 + (result.total() - 1) / request.size();
        return new OutreachReportResponse(reports,
                new Pagination(request.page(), request.size(), result.total(), pages));
    }

    private static OutreachDetails report(List<Row> rows) {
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
                "NOT_MET_AMB", first.date(),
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
}
