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
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import java.net.ServerSocket
import java.net.Socket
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
 * Answers the phone also while the TV is off: `/hello` says who is here, and
 * `/wake` switches the screen on and opens the app, and `/close`, from the TV
 * itself only, puts the app away again.
 */
class WakeService : Service() {
    private var server: ServerSocket? = null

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
                val path = request.readLine()?.split(' ')?.getOrNull(1)
                if (path != "/hello" && path != "/wake" && path != "/close") return
                while (!request.readLine().isNullOrEmpty()) { /* headers */ }
                if (path == "/wake") {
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
                val body = "mein-trainer-tv"
                it.getOutputStream().write(
                    "HTTP/1.1 200 OK\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n$body"
                        .toByteArray(),
                )
            }
        } catch (e: Exception) {
            Log.w("WakeService", "request failed", e)
        }
    }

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
