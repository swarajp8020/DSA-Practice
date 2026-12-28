package com.cern.communication.service.impl;

import com.cern.communication.dto.request.OutreachReportRequest;
import com.cern.communication.repository.OutreachReportingRepository;
import com.cern.communication.repository.OutreachReportingRepository.*;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class OutreachReportingServiceImplTest {
    private final OutreachReportRequest request =
            new OutreachReportRequest(null, null, LocalDate.of(2026,12,23), null, null, null);

    private OutreachReportingServiceImpl service(Result fixture) {
        return new OutreachReportingServiceImpl(new OutreachReportingRepository() {
            @Override public Result fetch(OutreachReportRequest input) { return fixture; }
        });
    }

    @Test void groupsChannelsAndKeepsOverlappingChoices() {
        var date = LocalDate.of(2026,12,15);
        var result = service(new Result(2,List.of(
            new Row("B","NOT_MET_AMB",date,"SMS",2,1,1,1,1,1,1,1,0,0),
            new Row("B","NOT_MET_AMB",date,"EMAIL",1,0,0,1,0,0,0,0,1,0),
            new Row("A","NOT_MET_AMB",date,"WHATSAPP",1,0,0,1,0,0,0,0,0,1)
        ))).getBusinessFunnel(request);
        assertEquals(2,result.outreaches().size());
        var batch = result.outreaches().get(0);
        assertEquals(List.of("SMS","EMAIL"),batch.channels());
        assertEquals(3L,batch.summary().totalSessions());
        assertEquals(2L,batch.summary().choseAnyOption());
        assertEquals(1L,batch.summary().multipleOutcomes());
        assertEquals(4,batch.outcomes().size());
        assertEquals(1L,batch.outcomes().get(0).count());
        assertEquals(0L,batch.outcomes().get(0).channelBreakdown().get(1).count());
    }

    @Test void retainsPageMetadataOnEmptyPage() {
        var page = new OutreachReportRequest(null,null,LocalDate.of(2026,12,23),null,3,2);
        var result = service(new Result(5,List.of())).getBusinessFunnel(page);
        assertEquals(3L,result.pagination().totalPages());
        assertTrue(result.outreaches().isEmpty());
    }

    @Test void defaultsAndNormalizesFilters() {
        var input = new OutreachReportRequest(" B ", List.of("not_met_amb"), LocalDate.of(2026,12,23),
                List.of("sms","SMS","EMAIL"),null,null);
        input.validate();
        assertEquals(List.of("SMS","EMAIL"),input.channel());
        assertEquals("B",input.outreachId());
        assertEquals(20,input.size().intValue());
    }

    @Test void rejectsMissingDateEvenForOneBatch() {
        for (String batch : new String[]{null, "B"}) {
            try {
                new OutreachReportRequest(batch, null, null, null, null, null).validate();
                throw new AssertionError("Missing businessDate accepted");
            } catch (org.springframework.web.server.ResponseStatusException expected) {
                assertEquals(true, expected.getMessage().contains("businessDate"));
            }
        }
    }
}
