package com.cern.cern_auth_service.dto.request;

public record UpdateClientStatusRequest(String clientId, Boolean enabled) {}
