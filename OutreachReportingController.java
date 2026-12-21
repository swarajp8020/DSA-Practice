package com.cern.communication.controller;

import com.cern.communication.dto.request.OutreachReportRequest;
import com.cern.communication.dto.response.ApiResponse;
import com.cern.communication.dto.response.OutreachReportResponse;
import com.cern.communication.service.OutreachReportingService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.ModelAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("${app.internal.namespace.path}/v1/reporting")
public class OutreachReportingController {
    private final OutreachReportingService service;

    public OutreachReportingController(OutreachReportingService service) {
        this.service = service;
    }

    @GetMapping("/business-funnel")
    public ResponseEntity<ApiResponse<OutreachReportResponse>> getBusinessFunnel(
            @ModelAttribute OutreachReportRequest request) {
        request.validate();
        return ResponseEntity.ok(ApiResponse.success(
                service.getBusinessFunnel(request), "Outreach report retrieved", HttpStatus.OK));
    }
}
