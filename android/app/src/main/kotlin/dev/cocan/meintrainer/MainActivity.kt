package dev.cocan.meintrainer

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.cocan.meintrainer/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "about" -> result.success(about())
                    "email" -> result.success(
                        email(
                            call.argument<String>("to").orEmpty(),
                            call.argument<String>("subject").orEmpty(),
                            call.argument<String>("body").orEmpty(),
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun about(): Map<String, String> {
        val maker = Build.MANUFACTURER
        val model = Build.MODEL
        val phone = if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model"
        val version = packageManager.getPackageInfo(packageName, 0).versionName.orEmpty()
        return mapOf(
            "phone" to "$phone, Android ${Build.VERSION.RELEASE}",
            "version" to version,
        )
    }

    /** Opens an email app with the message written. The rider presses send. */
    private fun email(to: String, subject: String, body: String): Boolean {
        val uri = Uri.parse(
            "mailto:${Uri.encode(to, "@")}?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}",
        )
        return try {
            startActivity(Intent(Intent.ACTION_SENDTO, uri))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
