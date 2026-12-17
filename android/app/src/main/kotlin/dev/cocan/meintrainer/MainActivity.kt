package dev.cocan.meintrainer

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.view.WindowManager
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
                    "secure" -> {
                        if (call.argument<Boolean>("on") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "copySecret" -> {
                        copySecret(call.argument<String>("text").orEmpty())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Copies text and marks it sensitive, so Android hides it from other apps. */
    private fun copySecret(text: String) {
        val clip = ClipData.newPlainText("Col du Sofa key", text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            clip.description.extras = PersistableBundle().apply {
                putBoolean("android.content.extra.IS_SENSITIVE", true)
            }
        }
        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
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
