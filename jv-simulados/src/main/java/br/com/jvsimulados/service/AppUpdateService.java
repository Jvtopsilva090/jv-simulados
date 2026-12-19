package br.com.jvsimulados.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.regex.Pattern;

public final class AppUpdateService {
    public static final String VERSION = "0.1.47";
    public static final String RELEASE_PAGE = "https://github.com/Jvtopsilva090/jv-simulados/releases/latest";
    private static final String API = "https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases/latest";
    private static final Pattern TAG = Pattern.compile("^v([0-9]+\\.[0-9]+\\.[0-9]+)-pc([0-9]+\\.[0-9]+\\.[0-9]+)$");
    private final CredentialStore credentials;
    public AppUpdateService(CredentialStore credentials) { this.credentials = credentials; }

    public static int compareVersions(String a, String b) {
        String[] left=a.split("\\."), right=b.split("\\.");
        for (int i=0;i<3;i++) {
            int comparison=new java.math.BigInteger(left[i]).compareTo(new java.math.BigInteger(right[i]));
            if (comparison!=0) return comparison;
        }
        return 0;
    }
    private static boolean hasAsset(JsonNode release, String name) {
        for (JsonNode asset:release.path("assets"))
            if (name.equals(asset.path("name").asText()) && asset.path("size").asLong()>0) return true;
        return false;
    }
    public static String availableVersion(JsonNode release, String installed) {
        if (!release.path("draft").isBoolean() || release.path("draft").asBoolean() ||
            !release.path("prerelease").isBoolean() || release.path("prerelease").asBoolean()) return "";
        var match=TAG.matcher(release.path("tag_name").asText());
        if (!match.matches() || compareVersions(match.group(2),installed)<=0) return "";
        if (!hasAsset(release,"Simulados-v"+match.group(1)+".apk") ||
            !hasAsset(release,"JVSimulados-"+match.group(2)+".exe")) return "";
        return match.group(2);
    }
    public String check() throws Exception {
        String token=credentials.githubToken();
        var builder=HttpRequest.newBuilder(URI.create(API)).timeout(Duration.ofSeconds(12))
                .header("Accept","application/vnd.github+json").GET();
        if (!token.isBlank()) builder.header("Authorization","Bearer "+token);
        try (var client=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build()) {
            var response=client.send(builder.build(),HttpResponse.BodyHandlers.ofString());
            if (response.statusCode()!=200)
                throw new IllegalStateException("Confira a conexão e o acesso ao repositório GitHub.");
            return availableVersion(new ObjectMapper().readTree(response.body()),VERSION);
        } catch (java.io.IOException e) {
            throw new IllegalStateException("GitHub indisponível no momento.");
        }
    }
}
