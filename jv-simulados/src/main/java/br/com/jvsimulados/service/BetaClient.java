package br.com.jvsimulados.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.Map;

/** Optional beta connection. Only the public project key is accepted. */
public final class BetaClient {
    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10))
            .followRedirects(HttpClient.Redirect.NEVER).build();
    private String token, refresh;
    private long expires;
    private String localUrl="", localKey="";
    private final CredentialStore store;
    public BetaClient() { this(null); }
    public BetaClient(CredentialStore store) {
        this.store=store;
        if(store!=null)try {
            String raw=store.readPrivate("beta_config");
            if(!raw.isEmpty()){var data=json.readTree(raw);localUrl=data.path("url").asText();localKey=data.path("publicKey").asText();}
        } catch(Exception ignored) { /* Configuration can be entered again. */ }
    }
    public void configure(String url,String key) throws Exception {
        String oldUrl=localUrl, oldKey=localKey;
        localUrl=url.trim();localKey=key.trim();
        if(!configured()){localUrl=oldUrl;localKey=oldKey;throw new IllegalArgumentException("Informe URL HTTPS e chave publicável.");}
        logout();
        if(store!=null)store.savePrivate("beta_config",json.writeValueAsString(Map.of("url",localUrl,"publicKey",localKey)));
    }
    private void remember(JsonNode data) throws Exception {
        String access=data.path("access_token").asText(""), next=data.path("refresh_token").asText("");
        if(access.isBlank()||next.isBlank())throw new IllegalStateException("Sessão inválida.");
        token=access;refresh=next;expires=System.currentTimeMillis()+data.path("expires_in").asLong(3600)*1000;
        if(store!=null)store.savePrivate("beta_session",json.writeValueAsString(Map.of("access",token,"refresh",refresh,"expires",expires)));
    }
    public boolean restore() throws Exception {
        if(!configured()||store==null)return false;
        String raw=store.readPrivate("beta_session");if(raw.isEmpty())return false;
        JsonNode data=json.readTree(raw);token=data.path("access").asText(null);
        refresh=data.path("refresh").asText(null);expires=data.path("expires").asLong(0);
        if(token==null||refresh==null)throw new IllegalStateException("Sessão inválida.");
        ensureSession();return true;
    }
    private void ensureSession() throws Exception {
        if(refresh==null)throw new IllegalStateException("Entre na conta beta.");
        if(expires<System.currentTimeMillis()+60000)remember(post("/auth/v1/token?grant_type=refresh_token",Map.of("refresh_token",refresh),false));
    }
    public Object recover(String email) throws Exception { return browserFlow(email); }
    public void setPassword(String password) throws Exception {
        ensureSession();
        var req=HttpRequest.newBuilder(URI.create(url()+"/auth/v1/user")).timeout(Duration.ofSeconds(15))
            .header("apikey",key()).header("Authorization","Bearer "+token).header("Content-Type","application/json")
            .PUT(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(Map.of("password",password)))).build();
        var response=http.send(req,HttpResponse.BodyHandlers.discarding());
        if(response.statusCode()<200||response.statusCode()>=300)throw new IllegalStateException("Não foi possível alterar a senha.");
    }
    private String url() { return (!localUrl.isEmpty()?localUrl:System.getProperty("jv.beta.url", System.getenv().getOrDefault("JV_BETA_URL","https://kcpejfuprqksqliijhot.supabase.co"))).replaceAll("/$",""); }
    private String key() { return !localKey.isEmpty()?localKey:System.getProperty("jv.beta.publicKey", System.getenv().getOrDefault("JV_BETA_PUBLIC_KEY","sb_publishable_A-6rnhJDElrSno24ebF4Ew_X_aJueVD")); }
    public boolean configured() {
        try {
            URI u=URI.create(url());
            return u.getHost()!=null && u.getUserInfo()==null &&
                ("https".equals(u.getScheme()) || ("http".equals(u.getScheme()) && java.util.Set.of("localhost","127.0.0.1").contains(u.getHost())))
                && publicKey(key());
        } catch(Exception e) { return false; }
    }
    static boolean publicKey(String key) {
        if (key.startsWith("sb_publishable_")) return true;
        try {
            String[] parts=key.split("\\.");
            return parts.length==3 && new ObjectMapper().readTree(java.util.Base64.getUrlDecoder().decode(parts[1]))
                    .path("role").asText().equals("anon");
        } catch(Exception e) { return false; }
    }
    public boolean googleEnabled() throws Exception {
        if(!configured())return false;
        var req=HttpRequest.newBuilder(URI.create(url()+"/auth/v1/settings")).timeout(Duration.ofSeconds(12))
            .header("apikey",key()).GET().build();
        var response=http.send(req,HttpResponse.BodyHandlers.ofString());
        if(response.statusCode()!=200)throw new IllegalStateException("Não foi possível consultar o login.");
        return json.readTree(response.body()).path("external").path("google").asBoolean(false);
    }
    private JsonNode post(String path,Object body,boolean auth) throws Exception {
        if(!configured()) throw new IllegalStateException("Servidor beta não configurado.");
        if(auth) ensureSession();
        var builder=HttpRequest.newBuilder(URI.create(url()+path)).timeout(Duration.ofSeconds(15))
            .header("apikey",key()).header("Content-Type","application/json");
        if(auth) builder.header("Authorization","Bearer "+token);
        HttpResponse<String> res;
        try { res=http.send(builder.POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body))).build(),HttpResponse.BodyHandlers.ofString()); }
        catch(Exception e) { throw new IllegalStateException("Beta indisponível. O treino offline continua disponível."); }
        if(res.statusCode()<200 || res.statusCode()>=300) throw new IllegalStateException(switch(res.statusCode()) {
            case 401 -> "Sessão inválida. Entre novamente.";
            case 403 -> "Conta sem acesso à beta.";
            case 429 -> "Limite de uso atingido.";
            default -> "Beta indisponível (HTTP "+res.statusCode()+").";
        });
        return json.readTree(res.body());
    }
    public Object googleLogin() throws Exception { return browserFlow(null); }
    private Object browserFlow(String email) throws Exception {
        if (!configured()) throw new IllegalStateException("Servidor beta não configurado.");
        token=null;
        var random=new java.security.SecureRandom();
        byte[] verifierBytes=new byte[32], stateBytes=new byte[32];
        random.nextBytes(verifierBytes);random.nextBytes(stateBytes);
        var b64=java.util.Base64.getUrlEncoder().withoutPadding();
        String verifier=b64.encodeToString(verifierBytes), state=b64.encodeToString(stateBytes);
        String challenge=b64.encodeToString(java.security.MessageDigest.getInstance("SHA-256")
            .digest(verifier.getBytes(java.nio.charset.StandardCharsets.US_ASCII)));
        var server=com.sun.net.httpserver.HttpServer.create(new java.net.InetSocketAddress("127.0.0.1",0),0);
        var result=new java.util.concurrent.CompletableFuture<String>();
        String callback="http://127.0.0.1:"+server.getAddress().getPort()+"/callback/"+state;
        server.createContext("/callback", exchange -> {
            String code=null;
            var query=exchange.getRequestURI().getRawQuery();
            if(query!=null) for(String pair:query.split("&")) {
                String[] kv=pair.split("=",2);
                if(kv.length==2) {
                    String value=java.net.URLDecoder.decode(kv[1],java.nio.charset.StandardCharsets.UTF_8);
                    if(kv[0].equals("code")) code=value;
                }
            }
            boolean valid=exchange.getRequestURI().getPath().equals("/callback/"+state) && code!=null;
            byte[] message=(valid?"Login concluído. Volte ao aplicativo.":"Retorno inválido.").getBytes(java.nio.charset.StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type","text/plain; charset=utf-8");
            exchange.getResponseHeaders().set("Cache-Control","no-store");
            exchange.sendResponseHeaders(valid?200:400,message.length);
            try(var out=exchange.getResponseBody()){out.write(message);}
            if(valid) result.complete(code);
        });
        server.start();
        try {
            // A random callback path binds the response to this login attempt.
            String redirect=java.net.URLEncoder.encode(callback,java.nio.charset.StandardCharsets.UTF_8);
            if(email==null) {
                URI auth=URI.create(url()+"/auth/v1/authorize?provider=google&redirect_to="+redirect+
                    "&code_challenge="+challenge+"&code_challenge_method=s256");
                java.awt.Desktop.getDesktop().browse(auth);
            } else {
                post("/auth/v1/recover?redirect_to="+redirect,Map.of("email",email,"code_challenge",challenge,"code_challenge_method","s256"),false);
            }
            String code=result.get(180,java.util.concurrent.TimeUnit.SECONDS);
            var data=post("/auth/v1/token?grant_type=pkce",Map.of("auth_code",code,"code_verifier",verifier),false);
            remember(data);
            return Map.of("signedIn",true);
        } finally { server.stop(0); }
    }
    public Object login(String email,String password) throws Exception {
        token=null;
        var data=post("/auth/v1/token?grant_type=password",Map.of("email",email,"password",password),false);
        remember(data);
        return Map.of("signedIn",true);
    }
    public Object action(String action,String topic,int count,String id,java.util.List<Integer> answers) throws Exception {
        return post("/functions/v1/beta-exam",switch(action) {
            case "start" -> Map.of("action",action,"topic",topic,"count",count);
            case "finish" -> Map.of("action",action,"id",id,"answers",answers);
            case "history" -> Map.of("action",action);
            default -> throw new IllegalArgumentException("Ação inválida.");
        },true);
    }
    public void logout() throws Exception { token=null;refresh=null;expires=0;if(store!=null)store.clearPrivate("beta_session"); }
}
