package com.cern.cern_auth_service.dto.request;

import com.cern.cern_auth_service.model.ConsumerRole;

public record RegisterClientRequest(String clientId, ConsumerRole role) {}
