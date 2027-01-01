package com.cern.cern_auth_util.util;

import java.util.*;
import org.springframework.security.oauth2.core.*;
import org.springframework.security.oauth2.jwt.*;

public final class ConsumerAuth {
    private ConsumerAuth() {}
    public static final String REPORT = "outreach.report.read";
    public static final String STATUS = "outreach.status.read";
    public static final String TRIGGER = "outreach.trigger";

    public static JwtDecoder decoder(String issuer, String jwks, String audience) {
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withJwkSetUri(jwks).build();
        return validate(decoder, issuer, audience);
    }

    public static JwtDecoder validate(NimbusJwtDecoder decoder, String issuer, String audience) {
        OAuth2TokenValidator<Jwt> consumer = jwt -> {
            try {
                consumerId(jwt);
                if (jwt.getExpiresAt() != null && jwt.getAudience() != null
                        && jwt.getAudience().contains(audience)
                        && "client_credentials".equals(jwt.getClaimAsString("grant_type"))
                        && jwt.getClaimAsString("client_id") != null
                        && !jwt.getClaimAsString("client_id").isBlank()) {
                    return OAuth2TokenValidatorResult.success();
                }
            } catch (IllegalArgumentException ignored) {
                // Return the same error for malformed and missing identities.
            }
            return OAuth2TokenValidatorResult.failure(
                new OAuth2Error("invalid_token", "Invalid consumer claims", null));
        };
        decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(
            JwtValidators.createDefaultWithIssuer(issuer), consumer));
        return decoder;
    }

    // Only pass a Jwt supplied by the configured Spring Security authentication chain.
    public static UUID consumerId(Jwt jwt) {
        String subject = jwt.getSubject();
        if (subject == null) throw new IllegalArgumentException("Missing subject");
        UUID id = UUID.fromString(subject);
        if (!id.toString().equals(subject)) throw new IllegalArgumentException("Invalid subject");
        return id;
    }
}
