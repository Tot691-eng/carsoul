package com.example.car_soul_flutter

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Управление сторонним плеером через Android MediaSession.
 * Метаданные и transport-controls доступны только при включённом
 * Notification Listener (системная настройка пользователя).
 */
class CarsoulMediaSessionBridge(
    private val context: Context,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pollRunnable: Runnable? = null
    private var lastPayload: Map<String, Any?>? = null

    private val sessionListener =
        MediaSessionManager.OnActiveSessionsChangedListener { sessions ->
            pushNowPlaying(sessions)
        }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isNotificationAccessGranted" ->
                result.success(isNotificationAccessGranted())
            "openNotificationAccessSettings" -> {
                openNotificationAccessSettings()
                result.success(true)
            }
            "openAppDetailsSettings" -> {
                openAppDetailsSettings()
                result.success(true)
            }
            "getNowPlaying" -> result.success(buildNowPlaying(activeControllers()))
            "playPause" -> result.success(playPause())
            "play" ->
                result.success(
                    transport { it.play() } ||
                        dispatchMediaKey(android.view.KeyEvent.KEYCODE_MEDIA_PLAY),
                )
            "pause" -> {
                // Не дублируем KEYCODE, если transport.pause уже принят — лишний key
                // у части OEM ставит play обратно / дёргает сессию.
                val ok = transport { it.pause() }
                result.success(
                    ok || dispatchMediaKey(android.view.KeyEvent.KEYCODE_MEDIA_PAUSE),
                )
            }
            "setPollIntervalMs" -> {
                val ms = (call.argument<Number>("ms") ?: 1000).toLong().coerceIn(400L, 5000L)
                pollIntervalMs = ms
                if (pollRunnable != null) startPolling()
                result.success(true)
            }
            "skipNext" -> result.success(transport { it.skipToNext() })
            "skipPrevious" -> result.success(transport { it.skipToPrevious() })
            "seekTo" -> {
                val pos = (call.argument<Number>("positionMs") ?: 0).toLong()
                result.success(transport { it.seekTo(pos) })
            }
            "adjustVolume" -> {
                val dir = call.argument<Int>("direction") ?: 0
                result.success(adjustVolume(dir))
            }
            "listMusicApps" -> result.success(listMusicApps())
            "launchApp" -> {
                val pkg = call.argument<String>("package")
                result.success(launchApp(pkg))
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        registerSessionListener()
        startPolling()
        pushNowPlaying(activeControllers())
    }

    override fun onCancel(arguments: Any?) {
        stopPolling()
        unregisterSessionListener()
        eventSink = null
    }

    fun dispose() {
        stopPolling()
        unregisterSessionListener()
        eventSink = null
    }

    private fun registerSessionListener() {
        if (!isNotificationAccessGranted()) return
        try {
            mediaSessionManager()?.addOnActiveSessionsChangedListener(
                sessionListener,
                notificationListenerComponent(),
            )
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }
    }

    private fun unregisterSessionListener() {
        try {
            mediaSessionManager()?.removeOnActiveSessionsChangedListener(sessionListener)
        } catch (_: Exception) {
        }
    }

    @Volatile
    private var pollIntervalMs: Long = 1000L

    private fun startPolling() {
        stopPolling()
        val r =
            object : Runnable {
                override fun run() {
                    pushNowPlaying(activeControllers())
                    // 500 ms только когда Flutter явно просит (видимый плеер);
                    // иначе 1–2 s — меньше wakeups / нагрев.
                    mainHandler.postDelayed(this, pollIntervalMs)
                }
            }
        pollRunnable = r
        mainHandler.post(r)
    }

    private fun stopPolling() {
        pollRunnable?.let { mainHandler.removeCallbacks(it) }
        pollRunnable = null
    }

    private fun pushNowPlaying(sessions: List<MediaController>?) {
        val payload = buildNowPlaying(sessions ?: activeControllers())
        if (payload == lastPayload) return
        lastPayload = payload
        mainHandler.post {
            try {
                eventSink?.success(payload)
            } catch (_: Exception) {
            }
        }
    }

    private fun buildNowPlaying(sessions: List<MediaController>): Map<String, Any?> {
        val access = isNotificationAccessGranted()
        if (!access) {
            return mapOf(
                "available" to false,
                "accessGranted" to false,
                "playing" to false,
                "title" to null,
                "artist" to null,
                "durationMs" to null,
                "positionMs" to null,
                "packageName" to null,
                "appLabel" to null,
            )
        }
        val ctrl = pickController(sessions)
        if (ctrl == null) {
            return mapOf(
                "available" to true,
                "accessGranted" to true,
                "playing" to false,
                "title" to null,
                "artist" to null,
                "durationMs" to null,
                "positionMs" to null,
                "packageName" to null,
                "appLabel" to null,
            )
        }
        val meta = ctrl.metadata
        val state = ctrl.playbackState
        val playing =
            state?.state == PlaybackState.STATE_PLAYING ||
                state?.state == PlaybackState.STATE_BUFFERING ||
                state?.state == PlaybackState.STATE_CONNECTING
        val title =
            meta?.getString(android.media.MediaMetadata.METADATA_KEY_TITLE)
                ?: meta?.getString(android.media.MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
        val artist =
            meta?.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST)
                ?: meta?.getString(android.media.MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
        val duration = meta?.getLong(android.media.MediaMetadata.METADATA_KEY_DURATION) ?: 0L
        val position = state?.position ?: 0L
        val pkg = ctrl.packageName
        return mapOf(
            "available" to true,
            "accessGranted" to true,
            "playing" to playing,
            "title" to title,
            "artist" to artist,
            "durationMs" to if (duration > 0) duration else null,
            "positionMs" to if (position >= 0) position else null,
            "packageName" to pkg,
            "appLabel" to appLabel(pkg),
        )
    }

    private fun pickController(sessions: List<MediaController>): MediaController? {
        if (sessions.isEmpty()) return null
        val playing =
            sessions.firstOrNull {
                val s = it.playbackState?.state
                s == PlaybackState.STATE_PLAYING ||
                    s == PlaybackState.STATE_BUFFERING ||
                    s == PlaybackState.STATE_CONNECTING
            }
        if (playing != null) return playing
        return sessions.firstOrNull {
            val s = it.playbackState?.state
            s == PlaybackState.STATE_PAUSED || s == PlaybackState.STATE_STOPPED
        } ?: sessions.firstOrNull()
    }

    private fun activeControllers(): List<MediaController> {
        if (!isNotificationAccessGranted()) return emptyList()
        return try {
            mediaSessionManager()?.getActiveSessions(notificationListenerComponent())
                ?: emptyList()
        } catch (_: SecurityException) {
            emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun transport(block: (MediaController.TransportControls) -> Unit): Boolean {
        val ctrl = pickController(activeControllers())
        if (ctrl != null) {
            try {
                block(ctrl.transportControls)
                pushNowPlaying(activeControllers())
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }

    private fun playPause(): Boolean {
        val ctrl = pickController(activeControllers())
        if (ctrl != null) {
            try {
                val state = ctrl.playbackState?.state
                val playing =
                    state == PlaybackState.STATE_PLAYING ||
                        state == PlaybackState.STATE_BUFFERING ||
                        state == PlaybackState.STATE_CONNECTING
                if (playing) {
                    ctrl.transportControls.pause()
                    // Часть плееров (Mi Music / VK) игнорирует pause() — дублируем media-key.
                    dispatchMediaKey(android.view.KeyEvent.KEYCODE_MEDIA_PAUSE)
                } else {
                    ctrl.transportControls.play()
                }
                pushNowPlaying(activeControllers())
                return true
            } catch (_: Exception) {
            }
        }
        return dispatchMediaKey(android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
    }

    private fun dispatchMediaKey(keyCode: Int): Boolean {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return false
        return try {
            val down =
                android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, keyCode)
            val up =
                android.view.KeyEvent(android.view.KeyEvent.ACTION_UP, keyCode)
            am.dispatchMediaKeyEvent(down)
            am.dispatchMediaKeyEvent(up)
            pushNowPlaying(activeControllers())
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun adjustVolume(direction: Int): Boolean {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return false
        val dir = when {
            direction > 0 -> AudioManager.ADJUST_RAISE
            direction < 0 -> AudioManager.ADJUST_LOWER
            else -> return false
        }
        return try {
            am.adjustStreamVolume(AudioManager.STREAM_MUSIC, dir, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun listMusicApps(): List<Map<String, String>> {
        val pm = context.packageManager
        val intent = Intent(Intent.ACTION_VIEW).apply {
            addCategory(Intent.CATEGORY_DEFAULT)
            type = "audio/*"
        }
        val audio =
            if (Build.VERSION.SDK_INT >= 33) {
                pm.queryIntentActivities(
                    intent,
                    PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()),
                )
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            }
        val musicIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MUSIC)
        val music =
            if (Build.VERSION.SDK_INT >= 33) {
                pm.queryIntentActivities(
                    musicIntent,
                    PackageManager.ResolveInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(musicIntent, 0)
            }
        val out = LinkedHashMap<String, Map<String, String>>()
        for (info in (music + audio)) {
            val pkg = info.activityInfo?.packageName ?: continue
            if (pkg == context.packageName) continue
            if (out.containsKey(pkg)) continue
            val label = info.loadLabel(pm)?.toString()?.trim().orEmpty()
            if (label.isEmpty()) continue
            out[pkg] = mapOf("package" to pkg, "label" to label)
        }
        // Известные плееры, если не попали в resolve.
        for (pkg in KNOWN_MUSIC_PACKAGES) {
            if (out.containsKey(pkg)) continue
            try {
                val ai = pm.getApplicationInfo(pkg, 0)
                val label = pm.getApplicationLabel(ai)?.toString()?.trim().orEmpty()
                if (label.isNotEmpty()) {
                    out[pkg] = mapOf("package" to pkg, "label" to label)
                }
            } catch (_: Exception) {
            }
        }
        return out.values.toList()
    }

    private fun launchApp(packageName: String?): Boolean {
        val pkg = packageName?.trim().orEmpty()
        if (pkg.isEmpty()) return false
        return try {
            val launch = context.packageManager.getLaunchIntentForPackage(pkg) ?: return false
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(launch)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun appLabel(packageName: String?): String? {
        val pkg = packageName?.trim().orEmpty()
        if (pkg.isEmpty()) return null
        return try {
            val ai = context.packageManager.getApplicationInfo(pkg, 0)
            context.packageManager.getApplicationLabel(ai)?.toString()
        } catch (_: Exception) {
            null
        }
    }

    private fun isNotificationAccessGranted(): Boolean {
        val cn = notificationListenerComponent().flattenToString()
        val flat =
            Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners",
            ) ?: return false
        return flat.split(':').any { it.equals(cn, ignoreCase = true) }
    }

    private fun openNotificationAccessSettings() {
        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    /** Карточка приложения — там «Разрешить ограниченный доступ» для APK. */
    private fun openAppDetailsSettings() {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = android.net.Uri.fromParts("package", context.packageName, null)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    private fun mediaSessionManager(): MediaSessionManager? =
        context.getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager

    private fun notificationListenerComponent(): ComponentName =
        ComponentName(context, CarsoulNotificationListener::class.java)

    companion object {
        const val METHOD_CHANNEL = "carsoul/media_session"
        const val EVENT_CHANNEL = "carsoul/media_session_events"

        private val KNOWN_MUSIC_PACKAGES =
            listOf(
                "com.spotify.music",
                "com.google.android.apps.youtube.music",
                // Реальные Play Store id + старые алиасы.
                "ru.yandex.music",
                "com.yandex.music",
                "com.uma.musicvk",
                "com.vk.music",
                "com.apple.android.music",
                "com.aspiro.tidal",
                "deezer.android.app",
                "com.soundcloud.android",
                "com.maxmpz.audioplayer",
                "com.sec.android.app.music",
                "com.miui.player",
            )
    }
}
