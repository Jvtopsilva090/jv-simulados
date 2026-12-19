import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.CredentialStore;
import br.com.jvsimulados.service.QuestApiClient;
import java.nio.file.Path;

/** Read-only quota check using the current Windows user's DPAPI credential. */
public class QuotaProbe {
    public static void main(String[] args) {
        try {
            var db = new Database(Path.of(System.getenv("LOCALAPPDATA"), "JVSimulados", "jv-simulados.db"));
            var credentials = new CredentialStore(db);
            if (!credentials.hasKey()) {
                System.out.println("Credencial ausente");
                System.exit(1);
            }
            var quota = new QuestApiClient(credentials).quota();
            if (!quota.isObject()) throw new IllegalStateException("Resposta de cota inválida");
            System.out.println("Consulta autenticada de cota concluída.");
        } catch (Exception e) {
            System.out.println("Consulta não concluída: " +
                (e instanceof IllegalStateException ? e.getMessage() : e.getClass().getSimpleName()));
            System.exit(1);
        }
    }
}
