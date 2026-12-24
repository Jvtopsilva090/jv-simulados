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
    public static final String VERSION = "0.1.54";
    public static final String RELEASE_PAGE = "https://github.com/Jvtopsilva090/jv-simulados/releases/latest";
    private static final String API = "https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases/latest";
    private static final Pattern TAG = Pattern.compile("^v([0-9]+\\.[0-9]+\\.[0-9]+)-pc([0-9]+\\.[0-9]+\\.[0-9]+)$");
    public AppUpdateService() {}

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
    public java.nio.file.Path download() throws Exception {
        try (var client=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NORMAL).connectTimeout(Duration.ofSeconds(10)).build()) {
            var request=HttpRequest.newBuilder(URI.create(API)).timeout(Duration.ofSeconds(20)).header("Accept","application/vnd.github+json").build();
            var response=client.send(request,HttpResponse.BodyHandlers.ofString());
            if(response.statusCode()!=200)throw new IllegalStateException("GitHub indisponível.");
            var release=new ObjectMapper().readTree(response.body());
            String version=availableVersion(release,VERSION);
            if(version.isEmpty())throw new IllegalStateException("Nenhuma versão estável mais recente.");
            String name="JVSimulados-"+version+".exe";
            JsonNode asset=null;
            for(var a:release.path("assets"))if(name.equals(a.path("name").asText()))asset=a;
            if(asset==null)throw new IllegalStateException("Instalador ausente.");
            String digest=asset.path("digest").asText();
            if(!digest.matches("sha256:[0-9a-fA-F]{64}"))throw new IllegalStateException("Release sem SHA-256 verificável.");
            URI url=URI.create(asset.path("browser_download_url").asText());
            String expected="https://github.com/Jvtopsilva090/jv-simulados/releases/download/"+release.path("tag_name").asText()+"/"+name;
            if(!url.toString().equals(expected))throw new IllegalStateException("Endereço de instalador inválido.");
            var dir=java.nio.file.Files.createTempDirectory("jv-update-");
            var file=dir.resolve(name);
            try {
                var download=client.send(HttpRequest.newBuilder(url).timeout(Duration.ofMinutes(5)).build(),HttpResponse.BodyHandlers.ofFile(file));
                if(download.statusCode()!=200||java.nio.file.Files.size(file)!=asset.path("size").asLong())
                    throw new IllegalStateException("Download incompleto.");
                var hash=java.security.MessageDigest.getInstance("SHA-256");
                try(var in=java.nio.file.Files.newInputStream(file)){byte[] buf=new byte[65536];int n;while((n=in.read(buf))!=-1)hash.update(buf,0,n);}
                if(!java.util.HexFormat.of().formatHex(hash.digest()).equalsIgnoreCase(digest.substring(7)))
                    throw new IllegalStateException("SHA-256 do instalador não confere.");
                return file;
            } catch(Exception e){java.nio.file.Files.deleteIfExists(file);java.nio.file.Files.deleteIfExists(dir);throw e;}
        }
    }
    public String check() throws Exception {
        var builder=HttpRequest.newBuilder(URI.create(API)).timeout(Duration.ofSeconds(12))
                .header("Accept","application/vnd.github+json").GET();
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
