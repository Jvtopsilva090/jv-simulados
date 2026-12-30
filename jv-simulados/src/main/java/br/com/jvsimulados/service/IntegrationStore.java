package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;
import com.sun.jna.platform.win32.Crypt32Util;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;

public final class IntegrationStore {
    private final Database db;
    public IntegrationStore(Database db){this.db=db;}
    private String name(String provider){
        if(!provider.equals("gemini"))throw new IllegalArgumentException("Integração inválida.");
        return "integration_gemini_dpapi";
    }
    public String read(String provider) throws Exception {
        try(var c=db.connect();var p=c.prepareStatement("SELECT value FROM settings WHERE key=?")){
            p.setString(1,name(provider));try(var r=p.executeQuery()){
                return r.next()?new String(Crypt32Util.cryptUnprotectData(Base64.getDecoder().decode(r.getString(1))),StandardCharsets.UTF_8):"";
            }
        }
    }
    public void save(String provider,String key) throws Exception {
        validate(key);
        String encrypted=Base64.getEncoder().encodeToString(Crypt32Util.cryptProtectData(key.getBytes(StandardCharsets.UTF_8)));
        try(var c=db.connect();var p=c.prepareStatement("INSERT INTO settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,name(provider));p.setString(2,encrypted);p.executeUpdate();
        }
    }
    public void remove(String provider) throws Exception {
        try(var c=db.connect();var p=c.prepareStatement("DELETE FROM settings WHERE key=?")){p.setString(1,name(provider));p.executeUpdate();}
    }
    private void validate(String key){
        if(key==null||key.length()<12||key.length()>500||key.chars().anyMatch(Character::isWhitespace))
            throw new IllegalArgumentException("Chave inválida.");
    }
    public void test(String key) throws Exception {
        validate(key);
        var req=HttpRequest.newBuilder(URI.create("https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-lite"))
            .timeout(Duration.ofSeconds(20)).header("x-goog-api-key",key).GET().build();
        var r=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NEVER).build()
            .send(req,HttpResponse.BodyHandlers.discarding());
        if(r.statusCode()!=200)throw new IllegalStateException("Gemini HTTP "+r.statusCode()+". Confira chave e acesso ao modelo.");
    }
}
