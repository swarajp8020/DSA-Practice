package com.cern.analytics.dto.response;

import java.time.LocalDate;
import java.util.List;

public record OutreachReportResponse(List<OutreachDetails> outreaches, Pagination pagination) {
    public record OutreachDetails(long journeyId, String journeyName, String refBatchId,
                                  String useCase, LocalDate businessDate,
                                  List<String> channels, JourneySummary summary,
                                  List<JourneyOutcome> outcomes) {}

    public record JourneySummary(long totalSessions, long notStarted, long reachedOptionsMenu,
                                 long choseAnyOption, long noJourneyNodeRecorded,
                                 long multipleOutcomes) {}

    public record JourneyOutcome(String outcomeCode, String outcomeLabel, long count,
                                 List<ChannelCount> channelBreakdown) {}

    public record ChannelCount(String channel, long count) {}

    public record Pagination(int page, int size, long totalElements, long totalPages) {}
}
