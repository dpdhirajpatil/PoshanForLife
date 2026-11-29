package com.poshanforlife.api.security;

import com.poshanforlife.api.entity.Role;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;

class JwtServiceTest {

    private static final String SECRET = "01234567890123456789012345678901";

    private final JwtService jwtService = new JwtService(new JwtProperties(SECRET, 60_000L, 120_000L));

    @Test
    void generatesAndParsesAValidToken() {
        String token = jwtService.generateToken("user-123", "practitioner@example.com", Role.PRACTITIONER);

        Optional<AuthenticatedUser> result = jwtService.parseToken(token);

        assertThat(result).isPresent();
        assertThat(result.orElseThrow().id()).isEqualTo("user-123");
        assertThat(result.orElseThrow().email()).isEqualTo("practitioner@example.com");
        assertThat(result.orElseThrow().role()).isEqualTo(Role.PRACTITIONER);
    }

    @Test
    void returnsEmptyWhenTokenIsInvalid() {
        assertThat(jwtService.parseToken("not-a-valid-token")).isEmpty();
    }

    /** Tokens issued before the DOCTOR → PRACTITIONER rename (V21) must keep working until they expire. */
    @Test
    void acceptsLegacyDoctorRoleAsPractitioner() {
        String legacy = Jwts.builder()
                .subject("user-123")
                .claim("email", "practitioner@example.com")
                .claim("role", "DOCTOR")
                .expiration(new Date(System.currentTimeMillis() + 60_000L))
                .signWith(Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8)))
                .compact();

        assertThat(jwtService.parseToken(legacy).orElseThrow().role()).isEqualTo(Role.PRACTITIONER);
    }
}
