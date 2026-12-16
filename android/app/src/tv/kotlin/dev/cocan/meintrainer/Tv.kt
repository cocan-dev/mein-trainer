package dev.cocan.meintrainer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import java.io.File
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.ConcurrentHashMap
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import kotlin.concurrent.thread

class TvActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        current = this
        startForegroundService(Intent(this, WakeService::class.java))
    }

    override fun onDestroy() {
        if (current === this) current = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        onScreen = true
    }

    override fun onPause() {
        onScreen = false
        super.onPause()
    }

    companion object {
        @Volatile
        var onScreen = false

        /** Only touched on the main thread. */
        var current: TvActivity? = null
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                context.startForegroundService(Intent(context, WakeService::class.java))
        }
    }
}

/**
 * Answers the phone also while the TV is off. `/hello` says who is here.
 * `/wake` switches the screen on and opens the app: for anyone until a first
 * phone has been allowed, and from then on only for a phone that signs a
 * number it got from `/nonce`. `/close`, from the TV itself only, puts the app
 * away again.
 */
class WakeService : Service() {
    private var server: ServerSocket? = null

    /** The numbers handed out to be signed, and until when each one counts. */
    private val nonces = ConcurrentHashMap<String, Long>()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("phone", "Waiting for your phone", NotificationManager.IMPORTANCE_MIN),
        )
        startForeground(
            1,
            Notification.Builder(this, "phone")
                .setSmallIcon(android.R.drawable.ic_media_play)
                .setContentTitle("Waiting for your phone")
                .build(),
        )
        if (server == null) {
            try {
                val socket = ServerSocket(47800)
                server = socket
                thread {
                    while (!socket.isClosed) {
                        try {
                            val client = socket.accept()
                            thread { answer(client) }
                        } catch (e: Exception) {
                            if (!socket.isClosed) Log.e("WakeService", "accept failed", e)
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e("WakeService", "cannot listen", e)
            }
        }
        return START_STICKY
    }

    private fun answer(client: Socket) {
        try {
            client.use {
                it.soTimeout = 3000
                val request = it.getInputStream().bufferedReader()
                val target = request.readLine()?.split(' ')?.getOrNull(1) ?: return
                val path = target.substringBefore('?')
                if (path !in setOf("/hello", "/nonce", "/wake", "/close")) return
                while (!request.readLine().isNullOrEmpty()) { /* headers */ }
                var body = "mein-trainer-tv"
                if (path == "/nonce") body = "${read("tv-id").trim()} ${newNonce()}"
                if (path == "/wake") {
                    if (!mayWake(target.substringAfter('?', ""))) {
                        it.getOutputStream().write(
                            "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                                .toByteArray(),
                        )
                        return
                    }
                    @Suppress("DEPRECATION")
                    getSystemService(PowerManager::class.java).newWakeLock(
                        PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                        "meintrainer:wake",
                    ).acquire(15_000)
                    open()
                }
                // Only the app itself may put the app away: it does when a
                // phone it has allowed says so.
                if (path == "/close") {
                    if (!it.inetAddress.isLoopbackAddress) return
                    close()
                }
                it.getOutputStream().write(
                    "HTTP/1.1 200 OK\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n$body"
                        .toByteArray(),
                )
            }
        } catch (e: Exception) {
            Log.w("WakeService", "request failed", e)
        }
    }

    private fun read(name: String): String =
        File(filesDir, name).let { if (it.exists()) it.readText() else "" }

    private fun newNonce(): String {
        val now = SystemClock.elapsedRealtime()
        nonces.entries.removeAll { it.value < now }
        if (nonces.size > 256) nonces.clear()
        val bytes = ByteArray(16).also { SecureRandom().nextBytes(it) }
        return hex(bytes).also { nonces[it] = now + 30_000 }
    }

    /** The proof is made by `wakeProof` in `tv_secret.dart`. Each number counts once. */
    private fun mayWake(query: String): Boolean {
        val keys = read("phones2").lines().map { it.trim() }.filter { it.isNotEmpty() }
        if (keys.isEmpty()) return true
        val said = query.split('&').associate { it.substringBefore('=') to it.substringAfter('=', "") }
        val nonce = said["n"] ?: return false
        val proof = said["p"] ?: return false
        val until = nonces.remove(nonce) ?: return false
        if (until < SystemClock.elapsedRealtime()) return false
        return keys.any { key ->
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(key.toByteArray(), "HmacSHA256"))
            val right = hex(mac.doFinal("wake:$nonce".toByteArray()))
            MessageDigest.isEqual(right.toByteArray(), proof.toByteArray())
        }
    }

    private fun hex(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it) }

    private val main = Handler(Looper.getMainLooper())

    /**
     * Opens the app, and for a while opens it again whenever it is not on
     * screen: a TV that has just woken up likes to put its own home screen
     * over whatever was opened.
     */
    private fun open() {
        main.post {
            main.removeCallbacksAndMessages(null)
            if (!TvActivity.onScreen) start()
            for (after in 1500L..12_000L step 750L) {
                main.postDelayed({ if (!TvActivity.onScreen) start() }, after)
            }
        }
    }

    /**
     * Leaves the TV to whatever was on before. The app stays in memory, so the
     * next ride opens at once.
     */
    private fun close() {
        main.post {
            main.removeCallbacksAndMessages(null)
            if (TvActivity.onScreen) TvActivity.current?.moveTaskToBack(true)
        }
    }

    private fun start() {
        startActivity(Intent(this, TvActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    override fun onDestroy() {
        server?.close()
    }
}
