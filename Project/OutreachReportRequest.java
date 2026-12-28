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
        useCase = normalize(useCase);
        channel = normalize(channel).stream().map(v -> switch (v) {
            case "WA" -> "WHATSAPP";
            case "E-MAIL" -> "EMAIL";
            default -> v;
        }).distinct().toList();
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
        if (journeyId != null && journeyId < 1) invalid("Invalid journeyId");
        if (page < 0 || size < 1 || size > 100) invalid("Require page >= 0 and size between 1 and 100");
        if (outreachId != null && outreachId.isBlank()) invalid("Blank outreachId");
        if (!Set.of("NOT_MET_AMB","NOT_MET_AMB_DYNAMIC","AMB").containsAll(useCase)) invalid("Unsupported reporting useCase");
        if (!Set.of("SMS", "EMAIL", "WHATSAPP", "UNKNOWN").containsAll(channel))
            invalid("Unsupported reporting channel");
    }

    public static OutreachReportRequest parse(java.util.Map<String,List<String>> params) {
        var allowed = Set.of("channel","useCase","outreachId","refBatchId","businessDate","journeyId","page","size");
        for (var entry : params.entrySet()) {
            String key = entry.getKey();
            if (!allowed.contains(key)) invalid("Unsupported query parameter");
            var values = entry.getValue();
            if (values == null || values.isEmpty() || values.stream().anyMatch(v -> v == null || v.isBlank()))
                invalid("Empty " + key);
            if (!key.equals("channel") && !key.equals("useCase") && values.size() != 1)
                invalid("Repeated " + key);
        }
        try {
            var req = new OutreachReportRequest(one(params,"outreachId"), params.get("useCase"),
                    params.containsKey("businessDate") ? LocalDate.parse(one(params,"businessDate")) : null,
                    params.get("channel"),
                    params.containsKey("page") ? Integer.valueOf(one(params,"page")) : null,
                    params.containsKey("size") ? Integer.valueOf(one(params,"size")) : null,
                    params.containsKey("journeyId") ? Long.valueOf(one(params,"journeyId")) : null,
                    one(params,"refBatchId"));
            req.validate();
            return req;
        } catch (NumberFormatException | java.time.format.DateTimeParseException e) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Expected ISO date and integer journeyId, page and size");
        }
    }

    private static String one(java.util.Map<String,List<String>> params, String name) {
        return params.containsKey(name) ? params.get(name).get(0).strip() : null;
    }

    private static void invalid(String message) {
        throw new ResponseStatusException(HttpStatus.BAD_REQUEST, message);
    }
}
