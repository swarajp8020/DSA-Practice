package com.cern.auth.service;

import java.util.*;
import java.time.Duration;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.core.*;
import org.springframework.security.oauth2.server.authorization.client.*;
import org.springframework.security.oauth2.server.authorization.settings.TokenSettings;
import org.springframework.stereotype.Repository;
import org.springframework.web.server.ResponseStatusException;
import static com.cern.auth.util.ConsumerAuth.*;

@Repository
public class Consumers implements RegisteredClientRepository {
    enum Role {
        OUTREACH_OPERATOR(TRIGGER, STATUS, REPORT),
        OUTREACH_VIEWER(STATUS, REPORT),
        OUTREACH_REPORTER(REPORT);
        final Set<String> scopes;
        Role(String... values) { scopes = Set.of(values); }
    }

    record Client(UUID id, String name, String hash, Role role, boolean enabled) {
        RegisteredClient registration() {
            if (!enabled) return null;
            return RegisteredClient.withId(id.toString()).clientId(name).clientName(name)
                .clientSecret(hash)
                .clientAuthenticationMethod(ClientAuthenticationMethod.CLIENT_SECRET_BASIC)
                .authorizationGrantType(AuthorizationGrantType.CLIENT_CREDENTIALS)
                .scopes(s -> s.addAll(role.scopes))
                .tokenSettings(TokenSettings.builder().accessTokenTimeToLive(Duration.ofMinutes(10)).build())
                .build();
        }
    }

    private final JdbcTemplate db;
    private final Map<String,Client> memory = new ConcurrentHashMap<>();
    public Consumers(ObjectProvider<JdbcTemplate> templates, org.springframework.core.env.Environment env) {
        db = env.matchesProfiles("local") ? null : templates.getObject();
    }

    void add(Client client) {
        try {
            if (db == null) {
                if (memory.putIfAbsent(client.name(),client) != null)
                    throw new DuplicateKeyException("duplicate");
            } else db.update("insert into cern_auth.consumer (consumer_id,client_id,secret_hash,role,enabled) values (?,?,?,?,?)",
                client.id(),client.name(),client.hash(),client.role().name(),client.enabled());
        } catch (DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,"Client already exists");
        }
    }

    void status(String name, boolean enabled) {
        boolean found = db == null
            ? memory.computeIfPresent(name, (k,c) -> new Client(c.id(),k,c.hash(),c.role(),enabled)) != null
            : db.update("update cern_auth.consumer set enabled=?,updated_at=current_timestamp where client_id=?",enabled,name)==1;
        if (!found) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
    }

    private RegisteredClient lookup(String name, UUID id) {
        if (db == null) {
            Client c = name != null ? memory.get(name) :
                memory.values().stream().filter(v -> v.id().equals(id)).findFirst().orElse(null);
            return c == null ? null : c.registration();
        }
        return db.query("select consumer_id,client_id,secret_hash,role,enabled from cern_auth.consumer where "
            + (name == null ? "consumer_id=?" : "client_id=?"),
            (rs,i) -> new Client(rs.getObject(1, UUID.class), rs.getString(2), rs.getString(3),
                Role.valueOf(rs.getString(4)), rs.getBoolean(5)), name == null ? id : name)
            .stream().findFirst().map(Client::registration).orElse(null);
    }
    @Override public RegisteredClient findById(String id) { return lookup(null, UUID.fromString(id)); }
    @Override public RegisteredClient findByClientId(String name) { return lookup(name,null); }
    @Override public void save(RegisteredClient client) {
        throw new UnsupportedOperationException("Use the administrator registration API");
    }
}
