package com.ir2816.anime.view.anime_viewer

import android.Manifest
import android.app.PictureInPictureParams
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.Context
import android.content.pm.PackageManager
import android.media.session.MediaSession
import android.os.Build
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import com.ir2816.animetube.ab.AbEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CREATE_BACKUP_REQUEST = 4101
        private const val OPEN_BACKUP_REQUEST = 4102
        private const val OPEN_SUBTITLE_REQUEST = 4104
        private const val MAX_BACKUP_BYTES = 8 * 1024 * 1024
        private const val MEDIA_NOTIFICATION_ID = 2816
        private const val MEDIA_CHANNEL_ID = "animetube_playback"
        private const val ACTION_MEDIA_PREFIX = "com.ir2816.animetube.MEDIA_"
        private const val MEDIA_NOTIFICATION_PERMISSION_REQUEST = 4103
    }

    private var pipEnabled = false
    private var playbackActive = false
    private var pendingBackupContents: String? = null
    private var pendingBackupResult: MethodChannel.Result? = null
    private var mediaChannel: MethodChannel? = null
    private var mediaSession: MediaSession? = null
    private var pendingMediaNotification: Pair<String, Boolean>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val abEngine = AbEngine.get(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "animetube/ab_downloads")
            .setMethodCallHandler { call, result ->
                abEngine.call(call.method, call.arguments as? Map<*, *> ?: emptyMap<String, Any>()) { value, error ->
                    if (error == null) result.success(value) else result.error("ab_download", error, null)
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "animetube/ab_download_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    abEngine.listener = { rows -> events.success(rows) }
                }
                override fun onCancel(arguments: Any?) { abEngine.listener = null }
            })
        mediaChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.ir2816.animetube/picture_in_picture",
        ).also { channel -> channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(isPipSupported())
                "setEnabled" -> {
                    pipEnabled = call.arguments as? Boolean ?: false
                    result.success(null)
                }
                "setPlaybackActive" -> {
                    playbackActive = call.arguments as? Boolean ?: false
                    result.success(null)
                }
                "setPrivacyShield" -> {
                    val enabled = call.arguments as? Boolean ?: false
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                "setScreenBrightness" -> {
                    val value = (call.arguments as? Number)?.toFloat()
                    if (value != null) {
                        val attributes = window.attributes
                        attributes.screenBrightness = value.coerceIn(0.05f, 1.0f)
                        window.attributes = attributes
                    }
                    result.success(null)
                }
                "setMediaPlayback" -> {
                    val arguments = call.arguments as? Map<*, *>
                    val title = arguments?.get("title")?.toString() ?: "AnimeTube"
                    val playing = arguments?.get("playing") as? Boolean ?: false
                    showMediaNotification(title, playing)
                    result.success(null)
                }
                "clearMediaPlayback" -> {
                    clearMediaNotification()
                    result.success(null)
                }
                "enter" -> result.success(enterPip())
                else -> result.notImplemented()
            }
        } }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.ir2816.animetube/backup_file",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "exportBackup" -> {
                    if (pendingBackupResult != null) {
                        result.error("busy", "Pemilih file backup masih aktif.", null)
                        return@setMethodCallHandler
                    }
                    val arguments = call.arguments as? Map<*, *>
                    val contents = arguments?.get("contents") as? String
                    val filename = arguments?.get("filename") as? String
                        ?: "AnimeTube_Backup.animetube-backup"
                    if (contents == null || contents.toByteArray().size > MAX_BACKUP_BYTES) {
                        result.error("invalid_backup", "Backup kosong atau terlalu besar.", null)
                        return@setMethodCallHandler
                    }
                    pendingBackupContents = contents
                    pendingBackupResult = result
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, filename)
                    }
                    startActivityForResult(intent, CREATE_BACKUP_REQUEST)
                }
                "importBackup" -> {
                    if (pendingBackupResult != null) {
                        result.error("busy", "Pemilih file backup masih aktif.", null)
                        return@setMethodCallHandler
                    }
                    pendingBackupResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(intent, OPEN_BACKUP_REQUEST)
                }
                "importSubtitle" -> {
                    if (pendingBackupResult != null) {
                        result.error("busy", "Pemilih dokumen masih aktif.", null)
                        return@setMethodCallHandler
                    }
                    pendingBackupResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "text/*"
                        putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("text/plain", "application/x-subrip", "text/vtt"))
                    }
                    startActivityForResult(intent, OPEN_SUBTITLE_REQUEST)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.action ?: return
        if (action.startsWith(ACTION_MEDIA_PREFIX)) {
            mediaChannel?.invokeMethod("mediaAction", action.removePrefix(ACTION_MEDIA_PREFIX).lowercase())
        }
    }

    private fun mediaPendingIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            this.action = ACTION_MEDIA_PREFIX + action
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun showMediaNotification(title: String, playing: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            pendingMediaNotification = title to playing
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                MEDIA_NOTIFICATION_PERMISSION_REQUEST,
            )
            return
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    MEDIA_CHANNEL_ID,
                    "Kontrol pemutaran AnimeTube",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { description = "Kontrol video yang sedang diputar" },
            )
        }
        if (mediaSession == null) {
            mediaSession = MediaSession(this, "AnimeTubePlayback").apply { isActive = true }
        }
        val toggleAction = if (playing) "PAUSE" else "PLAY"
        val toggleIcon = if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, MEDIA_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(title)
            .setContentText(if (playing) "Sedang diputar" else "Pemutaran dijeda")
            .setContentIntent(mediaPendingIntent("OPEN", 20))
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(toggleIcon, if (playing) "Jeda" else "Putar", mediaPendingIntent(toggleAction, 21))
            .addAction(android.R.drawable.ic_media_next, "Berikutnya", mediaPendingIntent("NEXT", 22))
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(mediaSession!!.sessionToken)
                    .setShowActionsInCompactView(0, 1),
            )
            .build()
        try {
            manager.notify(MEDIA_NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Android 13+ may deny notification permission; playback stays usable.
        }
    }

    private fun clearMediaNotification() {
        pendingMediaNotification = null
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(MEDIA_NOTIFICATION_ID)
        mediaSession?.release()
        mediaSession = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MEDIA_NOTIFICATION_PERMISSION_REQUEST) return
        val pending = pendingMediaNotification
        pendingMediaNotification = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED && pending != null) {
            showMediaNotification(pending.first, pending.second)
        }
    }

    @Deprecated("Deprecated in Android API, retained for document picker compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != CREATE_BACKUP_REQUEST && requestCode != OPEN_BACKUP_REQUEST && requestCode != OPEN_SUBTITLE_REQUEST) return
        val result = pendingBackupResult ?: return
        pendingBackupResult = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pendingBackupContents = null
            if (requestCode == CREATE_BACKUP_REQUEST) result.success(false) else result.success(null)
            return
        }
        val uri = data.data!!
        try {
            if (requestCode == CREATE_BACKUP_REQUEST) {
                val contents = pendingBackupContents ?: ""
                contentResolver.openOutputStream(uri, "wt").use { output ->
                    requireNotNull(output) { "Dokumen tujuan tidak dapat dibuka." }
                    output.write(contents.toByteArray(Charsets.UTF_8))
                }
                pendingBackupContents = null
                result.success(true)
            } else {
                val bytes = contentResolver.openInputStream(uri).use { input ->
                    requireNotNull(input) { "File backup tidak dapat dibuka." }
                    val output = ByteArrayOutputStream()
                    val chunk = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val read = input.read(chunk)
                        if (read < 0) break
                        total += read
                        require(total <= MAX_BACKUP_BYTES) { "File backup terlalu besar." }
                        output.write(chunk, 0, read)
                    }
                    output.toByteArray()
                }
                result.success(bytes.toString(Charsets.UTF_8))
            }
        } catch (error: Exception) {
            pendingBackupContents = null
            result.error("backup_io", error.message ?: "Operasi backup gagal.", null)
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipEnabled && playbackActive) enterPip()
    }

    private fun isPipSupported(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun enterPip(): Boolean {
        if (!isPipSupported() || isInPictureInPictureMode) return false
        val params = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
            .build()
        return enterPictureInPictureMode(params)
    }
}
