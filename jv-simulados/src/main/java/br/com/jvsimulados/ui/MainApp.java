package br.com.jvsimulados.ui;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import javafx.application.Application;
import javafx.concurrent.Worker;
import javafx.scene.Scene;
import javafx.scene.control.Alert;
import javafx.scene.control.ButtonType;
import javafx.scene.image.Image;
import javafx.scene.web.WebView;
import javafx.stage.Stage;
import javafx.stage.Screen;
import javafx.geometry.Rectangle2D;
import com.sun.jna.platform.win32.User32;
import com.sun.jna.platform.win32.WinDef;
import com.sun.jna.ptr.IntByReference;
import netscape.javascript.JSObject;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.channels.Selector;
import java.util.HashSet;
import java.util.Set;

public final class MainApp extends Application {
    private AppBridge bridge;
    @Override public void start(Stage stage) {
        try {
            Path dataPath = Database.defaultPath();
            Files.createDirectories(dataPath.getParent());
            configureNetworkSocketDirectory(dataPath.getParent());
            Database database = new Database(dataPath);
            ExamService service = new ExamService(database);
            service.initialize();
            // Local pages need no HTTP/2; avoids a JDK selector failure in some Windows hosts.
            System.setProperty("com.sun.webkit.useHTTP2Loader", "false");
            WebView web = new WebView();
            web.getEngine().setJavaScriptEnabled(true);
            String appPage=getClass().getResource("/app/index.html").toExternalForm();
            web.getEngine().setCreatePopupHandler(features -> null);
            web.getEngine().locationProperty().addListener((observable,previous,location) -> {
                if(location!=null && !location.isEmpty() && !"about:blank".equals(location) && !appPage.equals(location)) {
                    web.getEngine().getLoadWorker().cancel();
                    web.getEngine().load(appPage);
                }
            });
            web.getEngine().setConfirmHandler(message -> {
                Alert dialog = new Alert(Alert.AlertType.CONFIRMATION, message, ButtonType.YES, ButtonType.NO);
                dialog.setTitle("Confirmar entrega");
                dialog.setHeaderText("Finalizar simulado?");
                return dialog.showAndWait().orElse(ButtonType.NO) == ButtonType.YES;
            });
            web.getEngine().getLoadWorker().stateProperty().addListener((obs, oldState, newState) -> {
                if (newState == Worker.State.SUCCEEDED) {
                    try {
                        JSObject window = (JSObject) web.getEngine().executeScript("window");
                        bridge = new AppBridge(service, database, web.getEngine(), stage);
                        window.setMember("app", bridge);
                        web.getEngine().executeScript("window.boot()");
                    } catch (Exception | LinkageError error) {
                        error.printStackTrace(System.err);
                        Alert dialog=new Alert(Alert.AlertType.ERROR,"Falha ao carregar a interface: "+error.getMessage());
                        dialog.initOwner(stage);dialog.showAndWait();
                    }
                }
            });
            web.getEngine().load(appPage);
            stage.setTitle("J.V. Simulados — TCE-GO 2027");
            stage.getIcons().add(new Image(getClass().getResourceAsStream("/app/icon.png")));
            stage.setScene(new Scene(web, 1280, 820));
            stage.setMinWidth(900); stage.setMinHeight(620);
            stage.setOnCloseRequest(event -> {
                try { web.getEngine().executeScript("window.flushEssay && window.flushEssay()"); }
                catch (Exception ignored) { /* Debounced autosave is the fallback. */ }
            });
            chooseOtherScreenThanFiveM().ifPresentOrElse(screen -> placeOn(stage,screen), () -> {
                if ("1".equals(System.getenv("JV_SIMULADOS_SECONDARY_SCREEN")))
                    Screen.getScreens().stream().filter(screen -> !screen.equals(Screen.getPrimary())).findFirst()
                            .ifPresent(screen -> placeOn(stage,screen));
            });
            stage.show();
        } catch (Exception e) {
            new Alert(Alert.AlertType.ERROR, "Falha ao iniciar: " + e.getMessage()).showAndWait();
        }
    }
    private static void configureNetworkSocketDirectory(Path dataDirectory) {
        for (Path candidate : new Path[]{Path.of(System.getProperty("user.dir")), dataDirectory}) {
            System.setProperty("jdk.net.unixdomain.tmpdir", candidate.toAbsolutePath().toString());
            try (Selector ignored = Selector.open()) { return; }
            catch (Exception ignored) { /* Try the next writable directory. */ }
        }
    }
    private static java.util.Optional<Screen> chooseOtherScreenThanFiveM() {
        if (Screen.getScreens().size()<2 || !System.getProperty("os.name","").startsWith("Windows")) return java.util.Optional.empty();
        Set<Long> gamePids=new HashSet<>();
        try(var processes=ProcessHandle.allProcesses()) {
            processes.forEach(process -> {
                String command=process.info().command().orElse("").toLowerCase(java.util.Locale.ROOT);
                if(command.contains("fivem_") && command.contains("gtaprocess"))gamePids.add(process.pid());
            });
        }
        if(gamePids.isEmpty())return java.util.Optional.empty();
        final Screen[] gameScreen={null};
        User32.INSTANCE.EnumWindows((window,data) -> {
            IntByReference pid=new IntByReference();User32.INSTANCE.GetWindowThreadProcessId(window,pid);
            if(!gamePids.contains((long)pid.getValue()) || !User32.INSTANCE.IsWindowVisible(window))return true;
            WinDef.RECT rect=new WinDef.RECT();if(!User32.INSTANCE.GetWindowRect(window,rect))return true;
            if(rect.right-rect.left<500 || rect.bottom-rect.top<400)return true;
            double centerX=(rect.left+rect.right)/2.0,centerY=(rect.top+rect.bottom)/2.0;
            gameScreen[0]=Screen.getScreens().stream().filter(screen -> screen.getBounds().contains(centerX,centerY))
                    .findFirst().orElse(null);
            return gameScreen[0]==null;
        },null);
        if(gameScreen[0]==null)return java.util.Optional.empty();
        return Screen.getScreens().stream().filter(screen -> !screen.equals(gameScreen[0])).findFirst();
    }
    private static void placeOn(Stage stage,Screen screen) {
        Rectangle2D bounds=screen.getVisualBounds();
        stage.setX(bounds.getMinX()+Math.max(16,(bounds.getWidth()-1280)/2));
        stage.setY(bounds.getMinY()+Math.max(16,(bounds.getHeight()-820)/2));
    }
    public static void main(String[] args) { launch(args); }
}
