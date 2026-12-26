package com.noaisu.loliSnatcher

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/**
 * 69 mod: keeps the app working on its downloads while another app is open or the screen is off,
 * and shows them in one notification (file 3 of 20, a bar, a Stop button).
 * The downloads themselves still run in the app; Android just no longer pauses it.
 */
class Mod69DownloadService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            channel?.invokeMethod("stop", null)
            if (instance == null) stopSelf()
            return START_NOT_STICKY
        }
        instance = this
        try {
            val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0
            ServiceCompat.startForeground(this, ID_RUNNING, last ?: running(this, null), type)
        } catch (e: Exception) {
            Log.w(TAG, "could not stay in front", e)
        }
        if (!wanted) {
            close()
            return START_NOT_STICKY
        }
        lock()
        return START_NOT_STICKY
    }

    private var lockedAt = 0L

    @Suppress("DEPRECATION")
    private fun lock() {
        val now = SystemClock.elapsedRealtime()
        if (wakeLock?.isHeld == true && now - lockedAt < 5 * 60 * 1000L) return
        lockedAt = now
        if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "69LoliSnatcher:downloads")
                .apply { setReferenceCounted(false) }
            wifiLock = (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
                .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "69LoliSnatcher:downloads")
                .apply { setReferenceCounted(false) }
        }
        // runs out by itself when nothing reports progress for this long (a long video conversion fits in)
        wakeLock?.acquire(60 * 60 * 1000L)
        runCatching { wifiLock?.acquire() }
    }

    private fun close() {
        runCatching { if (wakeLock?.isHeld == true) wakeLock?.release() }
        runCatching { if (wifiLock?.isHeld == true) wifiLock?.release() }
        instance = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    // Android 15+: this kind of background work may run 6 hours a day while the app is hidden
    override fun onTimeout(startId: Int, fgsType: Int) {
        timedOut = true
        close()
        note(this, "Downloads paused by Android", "Open the app to go on")
    }

    override fun onDestroy() {
        runCatching { if (wakeLock?.isHeld == true) wakeLock?.release() }
        runCatching { if (wifiLock?.isHeld == true) wifiLock?.release() }
        if (instance == this) instance = null
        super.onDestroy()
    }

    companion object {
        private const val TAG = "Mod69Downloads"
        private const val CHANNEL_RUNNING = "mod69_downloads"
        private const val CHANNEL_DONE = "mod69_downloads_done"
        private const val ID_RUNNING = 6901
        private const val ID_DONE = 6902
        private const val ACTION_STOP = "com.noaisu.loliSnatcher.mod69.STOP_DOWNLOADS"

        private var instance: Mod69DownloadService? = null
        private var last: Notification? = null
        private var channel: MethodChannel? = null
        private var timedOut = false
        private val main = Handler(Looper.getMainLooper())

        /** true from the first file until the queue is empty */
        @Volatile
        var wanted = false
            private set

        fun attach(activity: Activity, ch: MethodChannel) {
            channel = ch
            val app = activity.applicationContext
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        askOnce(activity)
                        update(app, call.arguments as? Map<*, *>)
                        result.success(null)
                    }
                    "finish" -> {
                        stop(app)
                        finished(app, call.arguments as? Map<*, *> ?: emptyMap<Any, Any>())
                        result.success(null)
                    }
                    // Battery > "Restricted" in the app's settings
                    "restricted" -> result.success(
                        Build.VERSION.SDK_INT >= 28 &&
                            app.getSystemService(ActivityManager::class.java).isBackgroundRestricted
                    )
                    "batterySettings" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", app.packageName, null))
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        /** the 6 hours start again when the app is opened */
        fun appVisible() {
            timedOut = false
        }

        private fun update(app: Context, info: Map<*, *>?) {
            val first = !wanted
            wanted = true
            val n = running(app, info)
            last = n
            val service = instance
            if (first || service == null) {
                if (timedOut) return
                if (first) manager(app).cancel(ID_DONE)
                try {
                    ContextCompat.startForegroundService(app, Intent(app, Mod69DownloadService::class.java))
                } catch (e: Exception) {
                    Log.w(TAG, "could not start in the background", e)
                }
            } else {
                manager(app).notify(ID_RUNNING, n)
                service.lock()
            }
        }

        fun stop(c: Context) {
            if (!wanted) return
            wanted = false
            last = null
            // not started yet: it closes itself as soon as Android starts it
            instance?.close()
        }

        private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)

        private fun channels(c: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            manager(c).createNotificationChannel(
                NotificationChannel(CHANNEL_RUNNING, "Downloads running", NotificationManager.IMPORTANCE_LOW)
            )
            manager(c).createNotificationChannel(
                NotificationChannel(CHANNEL_DONE, "Downloads finished", NotificationManager.IMPORTANCE_LOW)
            )
        }

        private fun open(c: Context): PendingIntent? =
            c.packageManager.getLaunchIntentForPackage(c.packageName)?.let {
                PendingIntent.getActivity(c, 1, it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            }

        private fun int(m: Map<*, *>?, k: String, d: Int = 0) = (m?.get(k) as? Number)?.toInt() ?: d

        private fun mb(b: Long) = String.format(java.util.Locale.US, "%.1f MB", b / 1048576.0)

        private fun running(c: Context, m: Map<*, *>?): Notification {
            channels(c)
            val percent = int(m, "percent", -1)
            val got = (m?.get("got") as? Number)?.toLong() ?: 0
            val size = (m?.get("size") as? Number)?.toLong() ?: 0
            val text = when {
                m?.get("saving") == true -> "Saving to your folder…"
                percent >= 0 -> "$percent%  ·  ${mb(got)} of ${mb(size)}"
                got > 0 -> mb(got)
                else -> "Starting…"
            }
            val stop = PendingIntent.getService(
                c, 2, Intent(c, Mod69DownloadService::class.java).setAction(ACTION_STOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            return NotificationCompat.Builder(c, CHANNEL_RUNNING)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle("Downloading ${int(m, "number", 1)} of ${int(m, "all", 1)}")
                .setContentText(text)
                .setProgress(100, percent.coerceAtLeast(0), percent < 0)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .setContentIntent(open(c))
                .addAction(0, "Stop", stop)
                .build()
        }

        private fun finished(c: Context, m: Map<*, *>) {
            val ok = int(m, "ok")
            val failed = int(m, "failed")
            val parts = listOfNotNull(
                "$ok saved",
                int(m, "exists").takeIf { it > 0 }?.let { "$it already there" },
                failed.takeIf { it > 0 }?.let { "$it failed" },
                int(m, "cancelled").takeIf { it > 0 }?.let { "$it stopped" },
            )
            note(c, if (failed > 0) "Downloads finished with errors" else "Downloads finished", parts.joinToString("  ·  "), failed > 0)
        }

        private fun note(c: Context, title: String, text: String, warn: Boolean = false) {
            channels(c)
            manager(c).notify(
                ID_DONE,
                NotificationCompat.Builder(c, CHANNEL_DONE)
                    .setSmallIcon(if (warn) android.R.drawable.stat_notify_error else android.R.drawable.stat_sys_download_done)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setAutoCancel(true)
                    .setSilent(true)
                    .setContentIntent(open(c))
                    .build(),
            )
        }

        /** Android 13+: notifications need a yes; asked one time, with the first download. */
        private fun askOnce(a: Activity) {
            if (Build.VERSION.SDK_INT < 33 || wanted) return
            if (a.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
            val prefs = a.getSharedPreferences("mod69_downloads", Context.MODE_PRIVATE)
            if (prefs.getBoolean("asked", false)) return
            prefs.edit().putBoolean("asked", true).apply()
            main.post { runCatching { a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 6903) } }
        }
    }
}
