package com.cern.cern_auth_service.model;

import com.cern.cern_auth_util.util.ConsumerAuth;
import java.util.Set;

public enum ConsumerRole {
    OUTREACH_OPERATOR(ConsumerAuth.TRIGGER, ConsumerAuth.STATUS, ConsumerAuth.REPORT),
    OUTREACH_VIEWER(ConsumerAuth.STATUS, ConsumerAuth.REPORT),
    OUTREACH_REPORTER(ConsumerAuth.REPORT);

    private final Set<String> scopes;

    ConsumerRole(String... scopes) {
        this.scopes = Set.of(scopes);
    }

    public Set<String> scopes() {
        return scopes;
    }
}
