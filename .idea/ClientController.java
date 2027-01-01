package com.cern.auth.service;

import java.util.*;
import java.security.SecureRandom;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/v1/client")
class ClientController {
    private final Consumers consumers;
    private final PasswordEncoder encoder;
    private final SecureRandom random = new SecureRandom();
    ClientController(Consumers consumers, PasswordEncoder encoder) {
        this.consumers = consumers;
        this.encoder = encoder;
    }
    record Register(String clientId, Consumers.Role role) {}
    record Status(String clientId, Boolean enabled) {}
    private void check(String id, Object required) {
        if (id == null || !id.matches("[A-Za-z0-9_-]{3,64}") || required == null)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
    }
    @PostMapping(value="/registration",consumes="application/json")
    ResponseEntity<?> register(@RequestBody Register body) {
        check(body.clientId(),body.role());
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String secret = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        UUID id = UUID.randomUUID();
        consumers.add(new Consumers.Client(id,body.clientId(),encoder.encode(secret),body.role(),true));
        return ResponseEntity.status(201).cacheControl(CacheControl.noStore()).body(Map.of(
            "consumerId",id,"clientId",body.clientId(),"clientSecret",secret,"role",body.role()));
    }
    @PatchMapping(value="/status",consumes="application/json")
    ResponseEntity<Void> update(@RequestBody Status body) {
        check(body.clientId(),body.enabled());
        consumers.status(body.clientId(),body.enabled());
        return ResponseEntity.noContent().build();
    }
}
