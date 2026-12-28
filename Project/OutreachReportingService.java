package com.cern.analytics.service;

import com.cern.analytics.dto.request.OutreachReportRequest;
import com.cern.analytics.dto.response.OutreachReportResponse;

public interface OutreachReportingService {
    OutreachReportResponse getBusinessFunnel(OutreachReportRequest request);
    java.util.List<java.util.Map<String,Object>> compareMetabase(String batchId);
}
