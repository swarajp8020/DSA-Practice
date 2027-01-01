package com.cern.cern_auth_service.service;

import com.cern.cern_auth_service.dto.request.RegisterClientRequest;
import com.cern.cern_auth_service.dto.request.UpdateClientStatusRequest;
import com.cern.cern_auth_service.dto.response.ClientRegistrationResponse;
import com.cern.cern_auth_service.repository.ConsumerClientRepository;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class ClientService {
    private final ConsumerClientRepository repository;
    private final PasswordEncoder encoder;
    private final SecureRandom random = new SecureRandom();

    public ClientService(ConsumerClientRepository repository, PasswordEncoder encoder) {
        this.repository = repository;
        this.encoder = encoder;
    }

    public ClientRegistrationResponse register(RegisterClientRequest request) {
        validate(request.clientId(), request.role());
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String secret = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        UUID id = UUID.randomUUID();
        repository.add(new ConsumerClientRepository.Client(
            id, request.clientId(), encoder.encode(secret), request.role(), true));
        return new ClientRegistrationResponse(id, request.clientId(), secret, request.role());
    }

    public void updateStatus(UpdateClientStatusRequest request) {
        validate(request.clientId(), request.enabled());
        repository.status(request.clientId(), request.enabled());
    }

    private static void validate(String clientId, Object requiredField) {
        if (clientId == null || !clientId.matches("[A-Za-z0-9_-]{3,64}") || requiredField == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        }
    }
}
