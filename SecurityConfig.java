package com.cern.cern_auth_service.config;

import com.cern.cern_auth_util.util.ConsumerAuth;
import com.nimbusds.jose.jwk.*;
import com.nimbusds.jose.jwk.gen.RSAKeyGenerator;
import com.nimbusds.jose.jwk.source.*;
import com.nimbusds.jose.proc.SecurityContext;
import java.util.*;
import java.security.KeyStore;
import java.security.interfaces.RSAPrivateKey;
import java.security.interfaces.RSAPublicKey;
import java.nio.file.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.*;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.*;
import org.springframework.security.crypto.factory.PasswordEncoderFactories;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jwt.*;
import org.springframework.security.oauth2.server.authorization.OAuth2TokenType;
import org.springframework.security.oauth2.server.authorization.settings.AuthorizationServerSettings;
import org.springframework.security.oauth2.server.authorization.token.*;
import org.springframework.security.provisioning.InMemoryUserDetailsManager;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
class SecurityConfig {
    @Bean @Order(1)
    SecurityFilterChain oauth(HttpSecurity http) throws Exception {
        http.oauth2AuthorizationServer(server -> http.securityMatcher(server.getEndpointsMatcher()))
            .authorizeHttpRequests(r -> r.anyRequest().authenticated());
        return http.build();
    }

    @Bean @Order(2)
    SecurityFilterChain admin(HttpSecurity http) throws Exception {
        http.securityMatcher("/v1/client/**")
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .csrf(c -> c.disable())
            .httpBasic(b -> {})
            .authorizeHttpRequests(r -> r
                .requestMatchers(HttpMethod.POST,"/v1/client/registration").hasRole("ADMIN")
                .requestMatchers(HttpMethod.PATCH,"/v1/client/status").hasRole("ADMIN")
                .anyRequest().denyAll());
        return http.build();
    }

    @Bean @Order(3) @Profile("local")
    SecurityFilterChain probe(HttpSecurity http) throws Exception {
        http.securityMatcher("/probe/**")
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .oauth2ResourceServer(o -> o.jwt(j -> {}))
            .authorizeHttpRequests(r -> r
                .requestMatchers("/probe/report").hasAuthority("SCOPE_" + ConsumerAuth.REPORT)
                .requestMatchers("/probe/trigger").hasAuthority("SCOPE_" + ConsumerAuth.TRIGGER)
                .anyRequest().denyAll());
        return http.build();
    }
    @Bean @Order(4)
    SecurityFilterChain otherwise(HttpSecurity http) throws Exception {
        return http.csrf(c -> c.disable()).authorizeHttpRequests(r -> r
            .dispatcherTypeMatchers(jakarta.servlet.DispatcherType.ERROR).permitAll()
            .anyRequest().denyAll()).build();
    }

    @Bean PasswordEncoder encoder() { return PasswordEncoderFactories.createDelegatingPasswordEncoder(); }

    @Bean
    @Profile("local")
    UserDetailsService localAdmins(
            @Value("${server.address:}") String address,
            PasswordEncoder encoder) throws java.io.IOException {
        if (!"127.0.0.1".equals(address)) {
            throw new IllegalStateException("Local testing requires server.address=127.0.0.1");
        }
        // macOS/Linux only. Create a fresh owner-only file outside the repository.
        byte[] random = new byte[32];
        new java.security.SecureRandom().nextBytes(random);
        String password = Base64.getUrlEncoder().withoutPadding().encodeToString(random);
        var permissions = java.nio.file.attribute.PosixFilePermissions.asFileAttribute(
                java.nio.file.attribute.PosixFilePermissions.fromString("rw-------"));
        Path file = Files.createTempFile(Path.of(System.getProperty("user.home")),
                ".cern-local-admin-", ".txt", permissions);
        file.toFile().deleteOnExit();
        Files.writeString(file, password, StandardOpenOption.WRITE);
        System.out.println("Local cern-admin password file (temporary): " + file);
        return adminAccount(password, encoder);
    }

    @Bean
    @Profile("!local")
    UserDetailsService admins(@Value("${CERN_ADMIN_PASSWORD}") String password,
                              PasswordEncoder encoder) {
        return adminAccount(password, encoder);
    }

    private UserDetailsService adminAccount(String password, PasswordEncoder encoder) {
        if (password.isBlank() || password.length()<24 || password.length()>64)
            throw new IllegalArgumentException("Use a random 24-64 character admin secret");
        return new InMemoryUserDetailsManager(User.withUsername("cern-admin")
            .password(encoder.encode(password)).roles("ADMIN").build());
    }

    @Bean AuthorizationServerSettings settings(@Value("${cern.issuer}") String issuer) {
        return AuthorizationServerSettings.builder().issuer(issuer).build();
    }
    @Bean @Profile("local")
    RSAKey localKey() throws Exception {
        return new RSAKeyGenerator(2048).keyID(UUID.randomUUID().toString()).generate();
    }
    @Bean @Profile("!local")
    RSAKey signingKey(@Value("${CERN_KEYSTORE}") String path,
                      @Value("${CERN_KEY_ALIAS}") String alias,
                      @Value("${CERN_KEY_PASSWORD}") String password) throws Exception {
        var store = KeyStore.getInstance("PKCS12");
        try (var in = Files.newInputStream(Path.of(path))) { store.load(in,password.toCharArray()); }
        return new RSAKey.Builder((RSAPublicKey)store.getCertificate(alias).getPublicKey())
            .privateKey((RSAPrivateKey)store.getKey(alias,password.toCharArray())).keyID(alias).build();
    }
    @Bean JWKSource<SecurityContext> keys(RSAKey key) {
        return new ImmutableJWKSet<>(new JWKSet(key));
    }
    @Bean JwtDecoder decoder(RSAKey key,@Value("${cern.issuer}") String issuer) throws Exception {
        return ConsumerAuth.validate(NimbusJwtDecoder.withPublicKey(key.toRSAPublicKey()).build(),issuer,"cern-outreach");
    }
    @Bean OAuth2TokenCustomizer<JwtEncodingContext> claims() {
        return ctx -> {
            if (!OAuth2TokenType.ACCESS_TOKEN.equals(ctx.getTokenType())) return;
            var client = ctx.getRegisteredClient();
            ctx.getClaims().subject(client.getId()).audience(List.of("cern-outreach"))
                .claim("client_id",client.getClientId())
                .claim("grant_type",ctx.getAuthorizationGrantType().getValue());
        };
    }
}
