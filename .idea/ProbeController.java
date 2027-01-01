package com.cern.auth.service;

import com.cern.auth.util.ConsumerAuth;
import java.util.Map;
import org.springframework.context.annotation.Profile;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@Profile("local")
class ProbeController {
    @GetMapping({"/probe/report","/probe/trigger"})
    Map<String,Object> who(@AuthenticationPrincipal Jwt jwt) {
        return Map.of("consumerId", ConsumerAuth.consumerId(jwt), "clientId",jwt.getClaimAsString("client_id"));
    }
}
