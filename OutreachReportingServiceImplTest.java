package com.cern.analytics.service.impl;

import com.cern.analytics.dto.request.OutreachReportRequest;
import com.cern.analytics.repository.OutreachReportingRepository;
import com.cern.analytics.repository.OutreachReportingRepository.*;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class OutreachReportingServiceImplTest {
    private final OutreachReportRequest request =
            new OutreachReportRequest(null, null, null, null, null, null, null, null);

    private OutreachReportingServiceImpl service(Result fixture) {
        return new OutreachReportingServiceImpl(new OutreachReportingRepository() {
            @Override public Result fetch(OutreachReportRequest input) { return fixture; }
        });
    }

    @Test void groupsChannelsAndKeepsOverlappingChoices() {
        var date = LocalDate.of(2026,12,15);
        var result = service(new Result(3,List.of(
            new Row("B",1L,"AMB",date,"SMS",2,1,1,1,1,1,1,1,0,0),
            new Row("B",1L,"AMB",date,"EMAIL",1,0,0,1,0,0,0,0,1,0),
            new Row("B",2L,"NOT_MET_AMB_DYNAMIC",date,"SMS",1,0,0,1,0,0,0,0,0,1),
            new Row("A",1L,"AMB",date,"WHATSAPP",1,0,0,1,0,0,0,0,0,1)
        ))).getBusinessFunnel(request);
        assertEquals(3,result.outreaches().size());
        assertEquals(2L,result.outreaches().get(1).journeyId());
        assertEquals("AMB",result.outreaches().get(0).journeyName());
        assertEquals("A",result.outreaches().get(2).refBatchId());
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
        var page = new OutreachReportRequest(null,null,null,null,3,2,null,null);
        var result = service(new Result(5,List.of())).getBusinessFunnel(page);
        assertEquals(3L,result.pagination().totalPages());
        assertTrue(result.outreaches().isEmpty());
    }

    @Test void defaultsAndNormalizesFilters() {
        var input = new OutreachReportRequest(" B ", List.of("not_met_amb"), null,
                List.of("sms","SMS","EMAIL"),null,null,1L,"B");
        input.validate();
        assertEquals(List.of("SMS","EMAIL"),input.channel());
        assertEquals("B",input.outreachId());
        assertEquals(20,input.size().intValue());
    }
}
