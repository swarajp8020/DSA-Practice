package com.cern.communication.service;

import com.cern.communication.dto.request.OutreachReportRequest;
import com.cern.communication.dto.response.OutreachReportResponse;

public interface OutreachReportingService {
    OutreachReportResponse getBusinessFunnel(OutreachReportRequest request);
}
