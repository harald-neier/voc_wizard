package at.vocwizard.voc_wizard_parent

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val pending = ArrayDeque<Uri>()
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) enqueue(intent)
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        enqueue(intent)
    }
    @Suppress("DEPRECATION")
    private fun enqueue(intent: Intent?) {
        val uri = when (intent?.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) ?: intent.clipData?.getItemAt(0)?.uri
            else -> null
        } ?: return
        if (uri.scheme != "content" && uri.scheme != "file") return
        pending.addLast(uri)
        channel?.invokeMethod("available", null)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vocwizard/csv")
        channel!!.setMethodCallHandler { call, result ->
            if (call.method != "take") { result.notImplemented(); return@setMethodCallHandler }
            val uri = pending.removeFirstOrNull()
            if (uri == null) { result.success(null); return@setMethodCallHandler }
            try {
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                } ?: uri.lastPathSegment ?: "Import.csv"
                val mime = contentResolver.getType(uri)
                require(name.endsWith(".csv", true) || mime == "text/csv" || mime == "application/csv") { "Keine CSV-Datei" }
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val out = ByteArrayOutputStream(); val buffer = ByteArray(8192)
                    while (true) { val n = input.read(buffer); if (n < 0) break; require(out.size() + n <= 16_000_000) { "CSV zu groß" }; out.write(buffer, 0, n) }
                    out.toByteArray()
                } ?: error("Datei nicht lesbar")
                result.success(mapOf("name" to name, "bytes" to bytes))
            } catch (e: Exception) { result.error("CSV", e.message, null) }
        }
    }
}
