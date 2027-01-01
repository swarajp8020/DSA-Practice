package com.cern.cern_auth_service.dto.response;

import com.cern.cern_auth_service.model.ConsumerRole;
import java.util.UUID;

public record ClientRegistrationResponse(UUID consumerId, String clientId, String clientSecret, ConsumerRole role) {
    @Override public String toString() {
        return "ClientRegistrationResponse[consumerId=" + consumerId + ", role=" + role + "]";
    }
}
