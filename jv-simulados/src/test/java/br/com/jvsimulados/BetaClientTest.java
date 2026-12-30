package br.com.jvsimulados.service;

import org.junit.jupiter.api.Test;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import static org.junit.jupiter.api.Assertions.*;

class BetaClientTest {
    private String token(String role) {
        return "header."+Base64.getUrlEncoder().withoutPadding().encodeToString(
            ("{\"role\":\""+role+"\"}").getBytes(StandardCharsets.UTF_8))+".signature";
    }
    @Test void acceptsDedicatedPublishableConfiguration() {
        assertTrue(new BetaClient().configured());
        assertTrue(BetaClient.publicKey("sb_publishable_A-6rnhJDElrSno24ebF4Ew_X_aJueVD"));
    }
    @Test void acceptsOnlyPublicProjectKeys() {
        assertTrue(BetaClient.publicKey("sb_publishable_test"));
        assertTrue(BetaClient.publicKey(token("anon")));
        assertFalse(BetaClient.publicKey("sb_secret_test"));
        assertFalse(BetaClient.publicKey(token("service_role")));
        assertFalse(BetaClient.publicKey("invalid"));
    }
}
