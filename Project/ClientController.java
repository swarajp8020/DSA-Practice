package com.cern.cern_auth_service.controller;

import com.cern.cern_auth_service.dto.request.RegisterClientRequest;
import com.cern.cern_auth_service.dto.request.UpdateClientStatusRequest;
import com.cern.cern_auth_service.dto.response.ClientRegistrationResponse;
import com.cern.cern_auth_service.service.ClientService;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/v1/client")
public class ClientController {
    private final ClientService service;

    public ClientController(ClientService service) {
        this.service = service;
    }

    @PostMapping(value = "/registration", consumes = "application/json")
    public ResponseEntity<ClientRegistrationResponse> register(@RequestBody RegisterClientRequest body) {
        return ResponseEntity.status(201).cacheControl(CacheControl.noStore()).body(service.register(body));
    }

    @PatchMapping(value = "/status", consumes = "application/json")
    public ResponseEntity<Void> update(@RequestBody UpdateClientStatusRequest body) {
        service.updateStatus(body);
        return ResponseEntity.noContent().build();
    }
}
