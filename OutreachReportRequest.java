package com.cern.analytics.dto.request;

import java.time.LocalDate;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

public record OutreachReportRequest(
        String outreachId,
        List<String> useCase,
        @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate businessDate,
        List<String> channel,
        Integer page,
        Integer size,
        Long journeyId,
        String refBatchId) {

    public OutreachReportRequest {
        if (refBatchId != null) refBatchId = refBatchId.strip();
        page = page == null ? 0 : page;
        size = size == null ? 20 : size;
        useCase = normalize(useCase).stream()
                .map(v -> ("AMB".equals(v) || "NOT_MET_AMB_DYNAMIC".equals(v)) ? "NOT_MET_AMB" : v)
                .distinct().toList();
        channel = normalize(channel);
        if (outreachId != null) outreachId = outreachId.strip();
    }

    private static List<String> normalize(List<String> values) {
        if (values == null) return List.of();
        return values.stream().map(v -> v == null ? "" : v)
                .flatMap(v -> java.util.Arrays.stream(v.split(",", -1)))
                .map(String::strip)
                .map(v -> v.toUpperCase(Locale.ROOT)).distinct().toList();
    }

    public String batchKey() {
        return refBatchId == null ? outreachId : refBatchId;
    }

    public void validate() {
        if (refBatchId != null && refBatchId.isBlank()) invalid("Blank refBatchId");
        if (refBatchId != null && outreachId != null && !refBatchId.equals(outreachId))
            invalid("Conflicting refBatchId and outreachId");
        if (page < 0 || size < 1 || size > 100) invalid("Require page >= 0 and size between 1 and 100");
        if (outreachId != null && outreachId.isBlank()) invalid("Blank outreachId");
        if (!Set.of("NOT_MET_AMB").containsAll(useCase)) invalid("Unsupported reporting useCase");
        if (!Set.of("SMS", "EMAIL", "WHATSAPP", "UNKNOWN").containsAll(channel))
            invalid("Unsupported reporting channel");
    }

    private static void invalid(String message) {
        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, message);
    }
}
