package io.github.tiago_pujia.boxhome

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Google Picker necesita la sesión de Google del navegador. En Android
        // esa sesión vive en Chrome; otros navegadores (p. ej. Firefox) piden
        // iniciar sesión de nuevo o bloquean las cookies del selector.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "boxhome/browser")
            .setMethodCallHandler { call, result ->
                if (call.method != "openInChrome") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    .setPackage("com.android.chrome")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    startActivity(intent)
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
    }
}
