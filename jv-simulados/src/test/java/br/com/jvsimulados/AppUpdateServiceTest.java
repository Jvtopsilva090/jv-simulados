package br.com.jvsimulados;

import br.com.jvsimulados.service.AppUpdateService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class AppUpdateServiceTest {
    private final ObjectMapper json=new ObjectMapper();
    private final String release="""
        {"tag_name":"v0.5.44-pc0.1.48","draft":false,"prerelease":false,
        "assets":[{"name":"Simulados-v0.5.44.apk","size":123},
        {"name":"JVSimulados-0.1.48.exe","size":456,"browser_download_url":"https://github.com/Jvtopsilva090/jv-simulados/releases/download/v0.5.44-pc0.1.48/JVSimulados-0.1.48.exe","digest":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]}
        """;
    @Test void comparesStableCompleteReleases() throws Exception {
        assertEquals("0.1.48", AppUpdateService.availableVersion(json.readTree(release),"0.1.47"));
        assertEquals("", AppUpdateService.availableVersion(json.readTree(release),"0.1.48"));
        assertTrue(AppUpdateService.compareVersions("0.10.0","0.9.9")>0);
    }
    @Test void ignoresIncompleteOrUnstableReleases() throws Exception {
        var data=(com.fasterxml.jackson.databind.node.ObjectNode)json.readTree(release);
        data.put("prerelease",true);
        assertEquals("",AppUpdateService.availableVersion(data,"0.1.47"));
        assertEquals("0.1.48",AppUpdateService.availableVersion(data,"0.1.47",true));
        data.put("prerelease",false); data.putArray("assets");
        assertEquals("",AppUpdateService.availableVersion(data,"0.1.47"));
    }
    @Test void selectsChannelAndPlatformWithoutDependingOnOrder() throws Exception {
        var stable=(com.fasterxml.jackson.databind.node.ObjectNode)json.readTree(release);
        var beta=stable.deepCopy(); beta.put("prerelease",true);
        var releases=json.createArrayNode().add(stable).add(beta);
        assertNotNull(AppUpdateService.select(releases,"0.1.47",true));
        assertTrue(AppUpdateService.select(releases,"0.1.47",true).path("prerelease").asBoolean());
        assertFalse(AppUpdateService.select(releases,"0.1.47",false).path("prerelease").asBoolean());
        assertNull(AppUpdateService.select(releases,"0.1.48",true));
        ((com.fasterxml.jackson.databind.node.ObjectNode)beta.path("assets").get(1)).put("browser_download_url","https://example.org/file.exe");
        assertNull(AppUpdateService.select(json.createArrayNode().add(beta),"0.1.47",true));
    }
}
