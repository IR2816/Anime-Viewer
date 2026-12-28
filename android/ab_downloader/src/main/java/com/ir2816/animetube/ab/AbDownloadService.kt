package com.ir2816.animetube.ab

import android.app.*
import android.content.Intent
import android.os.*
import kotlinx.coroutines.*

/** Keeps the AB engine alive independently of the Flutter screen/activity. */
class AbDownloadService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var runner: Job? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val notificationId = 2817
    private val channelId = "animetube_ab_downloads"

    override fun onCreate() {
        super.onCreate()
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(channelId, "Unduhan AnimeTube · AB", NotificationManager.IMPORTANCE_LOW),
        )
        startForeground(notificationId, notification("Menyiapkan unduhan…"))
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "AnimeTube:ABDownload")
            .apply { acquire(6 * 60 * 60 * 1000L) }
    }

    private fun notification(text: String, progress: Int? = null): Notification {
        val builder = Notification.Builder(this, channelId)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("AnimeTube · AB Download Manager")
            .setContentText(text).setOnlyAlertOnce(true)
        if (progress != null) builder.setProgress(100, progress, false)
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            builder.setContentIntent(PendingIntent.getActivity(this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        return builder.build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (runner?.isActive != true) {
            runner = scope.launch {
                val engine = AbEngine.get(this@AbDownloadService)
                try {
                    // Enqueue commits its record under the engine mutex before the first tick.
                    while (isActive) {
                        val rows = withContext(Dispatchers.IO) { engine.tick() }
                        // A detached Flutter engine must not interrupt native transfers.
                        runCatching { engine.listener?.invoke(rows) }
                            .onFailure { engine.listener = null }
                        val active = rows.count { it["status"] in listOf("running", "enqueued") }
                        val running = rows.firstOrNull { it["status"] == "running" }
                        val total = (running?.get("total") as? Number)?.toLong() ?: -1
                        val bytes = (running?.get("bytes") as? Number)?.toLong() ?: 0
                        val percent = if (total > 0) ((bytes * 100 / total).toInt().coerceIn(0, 100)) else null
                        val progressText = if (running != null)
                            android.text.format.Formatter.formatFileSize(this@AbDownloadService, bytes) +
                                (if (total > 0) " / " + android.text.format.Formatter.formatFileSize(this@AbDownloadService, total) else "")
                            else "Menunggu jaringan atau antrean"
                        getSystemService(NotificationManager::class.java).notify(notificationId,
                            notification(if (active > 0) "$active aktif · $progressText" else "Unduhan selesai atau dijeda", percent))
                        if (active == 0) break
                        delay(1000)
                    }
                } catch (_: Exception) {
                    withContext(NonCancellable + Dispatchers.IO) { engine.pauseEverything() }
                } finally {
                    stopForeground(STOP_FOREGROUND_DETACH)
                    stopSelf()
                }
            }
        }
        // Restored tasks stay paused until explicitly resumed, avoiding surprise traffic.
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        // Android requires foreground-service shutdown promptly. The runner's
        // NonCancellable cleanup saves/pauses core jobs without delaying shutdown.
        runner?.cancel()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        runner?.cancel()
        scope.cancel()
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }
    override fun onBind(intent: Intent?) = null
}
