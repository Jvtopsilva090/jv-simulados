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
    public static final String VERSION = "0.1.60";
    public static final String RELEASE_PAGE = "https://github.com/Jvtopsilva090/jv-simulados/releases?per_page=100";
    private static final String API = "https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases?per_page=100";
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
    private static JsonNode installer(JsonNode release,String pc) {
        String tag=release.path("tag_name").asText();
        for(var asset:release.path("assets")) {
            String name=asset.path("name").asText();
            if(!name.equals("JVSimulados-"+pc+".exe") && !name.equals("JVSimulados-v"+pc+".exe")) continue;
            String url="https://github.com/Jvtopsilva090/jv-simulados/releases/download/"+tag+"/"+name;
            if(asset.path("size").asLong()>0 && asset.path("browser_download_url").asText().equals(url) &&
                asset.path("digest").asText().matches("sha256:[0-9a-fA-F]{64}")) return asset;
        }
        return null;
    }
    public static String availableVersion(JsonNode release, String installed) { return availableVersion(release,installed,false); }
    public static String availableVersion(JsonNode release, String installed, boolean beta) {
        if (!release.path("draft").isBoolean() || release.path("draft").asBoolean() ||
            !release.path("prerelease").isBoolean() || release.path("prerelease").asBoolean()!=beta) return "";
        var match=TAG.matcher(release.path("tag_name").asText());
        if (!match.matches() || compareVersions(match.group(2),installed)<=0) return "";
        if (installer(release,match.group(2))==null) return "";
        return match.group(2);
    }
    public static JsonNode select(JsonNode releases, String installed, boolean beta) {
        if (!releases.isArray()) throw new IllegalStateException("Resposta de releases inválida.");
        JsonNode best=null; String version="";
        for (var release:releases) {
            String candidate=availableVersion(release,installed,beta);
            if (!candidate.isEmpty() && (best==null || compareVersions(candidate,version)>0)) {
                best=release; version=candidate;
            }
        }
        return best;
    }
    private JsonNode fetch(boolean beta) throws Exception {
        try (var client=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build()) {
            var request=HttpRequest.newBuilder(URI.create(API)).timeout(Duration.ofSeconds(20))
                .header("Accept","application/vnd.github+json").header("Cache-Control","no-cache").build();
            var response=client.send(request,HttpResponse.BodyHandlers.ofString());
            int code=response.statusCode();
            if(code==403||code==429)throw new IllegalStateException("GitHub recusou a consulta ou atingiu o limite. Tente mais tarde.");
            if(code==401||code==404)throw new IllegalStateException("Repositório indisponível ou acesso não autorizado.");
            if(code!=200)throw new IllegalStateException("GitHub indisponível (HTTP "+code+").");
            return select(new ObjectMapper().readTree(response.body()),VERSION,beta);
        } catch (java.io.IOException e) { throw new IllegalStateException("Falha de rede ao consultar o GitHub.",e); }
    }
    public java.nio.file.Path download() throws Exception { return download(true); }
    public java.nio.file.Path download(boolean beta) throws Exception {
        try (var client=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NORMAL).connectTimeout(Duration.ofSeconds(10)).build()) {
            var release=fetch(beta);
            if(release==null)throw new IllegalStateException("Nenhuma versão mais recente neste canal.");
            String version=availableVersion(release,VERSION,beta);
            JsonNode asset=installer(release,version);
            if(asset==null)throw new IllegalStateException("Instalador ausente.");
            String name=asset.path("name").asText();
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
    public String check() throws Exception { return check(true); }
    public String check(boolean beta) throws Exception {
        var release=fetch(beta);
        return release==null?"":availableVersion(release,VERSION,beta);
    }
}
