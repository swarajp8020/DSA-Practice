package com.cern.analytics.controller;

import com.cern.analytics.dto.request.OutreachReportRequest;
import com.cern.analytics.dto.response.ApiResponse;
import com.cern.analytics.dto.response.OutreachReportResponse;
import com.cern.analytics.service.OutreachReportingService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.util.MultiValueMap;
import org.springframework.web.server.ResponseStatusException;
import java.util.List;
import java.util.Map;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("${app.internal.namespace.path}/v1/reporting")
public class OutreachReportingController {
    private final OutreachReportingService service;

    public OutreachReportingController(OutreachReportingService service) {
        this.service = service;
    }

    @GetMapping(value="/business-funnel", params="!mode")
    public ResponseEntity<ApiResponse<OutreachReportResponse>> getBusinessFunnel(
            @RequestParam MultiValueMap<String,String> params) {
        var request = OutreachReportRequest.parse(params);
        return ResponseEntity.ok(ApiResponse.success(
                service.getBusinessFunnel(request), "Outreach report retrieved", HttpStatus.OK));
    }

    @GetMapping(value="/business-funnel", params="mode")
    public ResponseEntity<ApiResponse<List<Map<String,Object>>>> compare(
            @RequestParam MultiValueMap<String,String> params) {
        if (params.size()!=2 || !List.of("metabase").equals(params.get("mode"))
                || params.get("refBatchId")==null || params.get("refBatchId").size()!=1
                || params.get("refBatchId").get(0).isBlank())
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Use mode=metabase with refBatchId only");
        return ResponseEntity.ok(ApiResponse.success(
                service.compareMetabase(params.get("refBatchId").get(0).strip()), "Metabase rows", HttpStatus.OK));
    }
}
