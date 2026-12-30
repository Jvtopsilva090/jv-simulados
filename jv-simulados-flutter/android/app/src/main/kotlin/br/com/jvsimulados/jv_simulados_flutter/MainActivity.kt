package br.com.jvsimulados.jv_simulados_flutter

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "br.com.jvsimulados/update")
            .setMethodCallHandler { call, result ->
                if (call.method != "install") { result.notImplemented(); return@setMethodCallHandler }
                val address = call.argument<String>("url") ?: ""
                val digest = call.argument<String>("sha256") ?: ""
                val name = call.argument<String>("name") ?: ""
                val size = (call.argument<Number>("size"))?.toLong() ?: 0L
                val pattern = Regex("https://github\\.com/Jvtopsilva090/jv-simulados/releases/download/v[0-9]+\\.[0-9]+\\.[0-9]+-pc[0-9]+\\.[0-9]+\\.[0-9]+/Simulados-v[0-9]+\\.[0-9]+\\.[0-9]+\\.apk")
                if (!pattern.matches(address) || !Regex("[0-9a-fA-F]{64}").matches(digest) ||
                    !Regex("Simulados-v[0-9]+\\.[0-9]+\\.[0-9]+\\.apk").matches(name) ||
                    !address.endsWith("/$name") || size !in 1..250_000_000L) {
                    result.error("invalid", "Dados de atualização inválidos.", null); return@setMethodCallHandler
                }
                Thread {
                    try {
                        val dir = File(cacheDir, "updates").apply { mkdirs() }
                        val file = File(dir, name)
                        val connection = URL(address).openConnection() as HttpURLConnection
                        connection.connectTimeout = 15000
                        connection.readTimeout = 60000
                        connection.instanceFollowRedirects = false
                        var current = connection
                        var redirects = 0
                        while (current.responseCode in 300..399 && redirects++ < 5) {
                            val next = URL(current.url, current.getHeaderField("Location"))
                            current.disconnect()
                            if (next.protocol != "https" || !(next.host == "github.com" || next.host.endsWith(".githubusercontent.com")))
                                throw IllegalStateException("Redirecionamento inválido.")
                            current = next.openConnection() as HttpURLConnection
                            current.connectTimeout = 15000; current.readTimeout = 60000
                            current.instanceFollowRedirects = false
                        }
                        if (current.responseCode != 200) throw IllegalStateException("Download indisponível.")
                        val hash = MessageDigest.getInstance("SHA-256")
                        var count = 0L
                        try {
                            current.inputStream.use { input -> file.outputStream().use { out ->
                                val buffer = ByteArray(65536)
                                while (true) {
                                    val n = input.read(buffer); if (n < 0) break
                                    count += n; if (count > size) throw IllegalStateException("Tamanho inválido.")
                                    hash.update(buffer, 0, n); out.write(buffer, 0, n)
                                }
                            } }
                        } finally { current.disconnect() }
                        val actual = hash.digest().joinToString("") { "%02x".format(it) }
                        if (count != size || !actual.equals(digest, ignoreCase = true)) {
                            file.delete(); throw IllegalStateException("SHA-256 ou tamanho não confere.")
                        }
                        runOnUiThread {
                            try {
                                if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                    result.error("permission", "Permita instalar apps desta fonte e tente novamente.", null)
                                } else {
                                    val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
                                    startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                    result.success(null)
                                }
                            } catch (e: Exception) { result.error("install", e.message, null) }
                        }
                    } catch (e: Exception) { runOnUiThread { result.error("download", e.message, null) } }
                }.start()
            }
    }
}
