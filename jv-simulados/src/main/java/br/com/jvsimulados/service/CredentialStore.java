package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;
import com.sun.jna.platform.win32.Crypt32Util;

import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.util.Base64;

/** Protects the API key with Windows DPAPI for the current user. */
public final class CredentialStore {
    private final Database db;
    public CredentialStore(Database db) { this.db=db; }

    public void saveGithubToken(String token) throws Exception {
        if (token == null || token.isBlank()) throw new IllegalArgumentException("Token vazio");
        String encrypted = Base64.getEncoder().encodeToString(
                Crypt32Util.cryptProtectData(token.trim().getBytes(StandardCharsets.UTF_8)));
        try (Connection c=db.connect(); var p=c.prepareStatement(
                "INSERT INTO settings(key,value) VALUES('github_update_token_dpapi',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")) {
            p.setString(1, encrypted); p.executeUpdate();
        }
    }
    public String githubToken() throws Exception {
        try (Connection c=db.connect(); var p=c.prepareStatement(
                "SELECT value FROM settings WHERE key='github_update_token_dpapi'"); var r=p.executeQuery()) {
            return r.next() ? new String(Crypt32Util.cryptUnprotectData(
                    Base64.getDecoder().decode(r.getString(1))), StandardCharsets.UTF_8) : "";
        }
    }
    public void removeGithubToken() throws Exception {
        try (Connection c=db.connect(); var p=c.prepareStatement("DELETE FROM settings WHERE key='github_update_token_dpapi'")) {
            p.executeUpdate();
        }
    }

    public boolean hasKey() throws Exception {
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT 1 FROM settings WHERE key='quest_api_key_dpapi'")) {
            try(ResultSet rs=p.executeQuery()){return rs.next();}
        }
    }
    public void saveKey(String key) throws Exception {
        if(key==null||key.isBlank())throw new IllegalArgumentException("Chave vazia");
        byte[] protectedBytes=Crypt32Util.cryptProtectData(key.trim().getBytes(StandardCharsets.UTF_8));
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('quest_api_key_dpapi',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,Base64.getEncoder().encodeToString(protectedBytes));p.executeUpdate();
        }
    }

    /** Replace the key and clear data belonging to the previous account atomically. */
    public void replaceKey(String key) throws Exception {
        if (key == null || key.isBlank()) throw new IllegalArgumentException("Chave vazia");
        byte[] protectedBytes = Crypt32Util.cryptProtectData(key.trim().getBytes(StandardCharsets.UTF_8));
        try (Connection c = db.connect()) {
            c.setAutoCommit(false);
            try (PreparedStatement save = c.prepareStatement(
                    "INSERT INTO settings(key,value) VALUES('quest_api_key_dpapi',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value");
                 PreparedStatement clear = c.prepareStatement(
                    "DELETE FROM settings WHERE key IN ('quest_exam_dpapi','quest_history_dpapi')")) {
                save.setString(1, Base64.getEncoder().encodeToString(protectedBytes));
                save.executeUpdate();
                clear.executeUpdate();
                c.commit();
            } catch (Exception e) {
                c.rollback();
                throw e;
            }
        }
    }
    public String key() throws Exception {
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='quest_api_key_dpapi'")){
            try(ResultSet rs=p.executeQuery()){
                if(!rs.next())throw new IllegalStateException("Configure sua API Key em Configurações");
                return new String(Crypt32Util.cryptUnprotectData(Base64.getDecoder().decode(rs.getString(1))),StandardCharsets.UTF_8);
            }
        }
    }
    public void removeKey() throws Exception {
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("DELETE FROM settings WHERE key='quest_api_key_dpapi'")){p.executeUpdate();}
    }
    public void saveDraft(String value) throws Exception {
        if(value==null||value.length()>2_000_000)throw new IllegalArgumentException("Progresso inválido");
        String encrypted=Base64.getEncoder().encodeToString(Crypt32Util.cryptProtectData(value.getBytes(StandardCharsets.UTF_8)));
        try(Connection c=db.connect();var p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('quest_exam_dpapi',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")) {
            p.setString(1,encrypted);p.executeUpdate();
        }
    }
    public String readDraft() throws Exception {
        try(Connection c=db.connect();var p=c.prepareStatement("SELECT value FROM settings WHERE key='quest_exam_dpapi'");var r=p.executeQuery()) {
            return r.next()?new String(Crypt32Util.cryptUnprotectData(Base64.getDecoder().decode(r.getString(1))),StandardCharsets.UTF_8):"";
        }
    }
    public void clearDraft() throws Exception {
        try(Connection c=db.connect();var p=c.prepareStatement("DELETE FROM settings WHERE key='quest_exam_dpapi'")){p.executeUpdate();}
    }

    public String readHistory() throws Exception {
        try(Connection c=db.connect();var p=c.prepareStatement("SELECT value FROM settings WHERE key='quest_history_dpapi'");var r=p.executeQuery()) {
            return r.next()?new String(Crypt32Util.cryptUnprotectData(Base64.getDecoder().decode(r.getString(1))),StandardCharsets.UTF_8):"[]";
        }
    }
    public synchronized void saveHistory(String value) throws Exception {
        if(value==null||value.length()>10_000_000)throw new IllegalArgumentException("Histórico inválido");
        String encrypted=Base64.getEncoder().encodeToString(Crypt32Util.cryptProtectData(value.getBytes(StandardCharsets.UTF_8)));
        try(Connection c=db.connect();var p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('quest_history_dpapi',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")) {
            p.setString(1,encrypted);p.executeUpdate();
        }
    }
    public synchronized void clearHistory() throws Exception {
        try(Connection c=db.connect();var p=c.prepareStatement("DELETE FROM settings WHERE key='quest_history_dpapi'")){p.executeUpdate();}
    }
}
