package com.example.musicplayer

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

// Lo que suena en Brave (music.youtube.com) o en la app de YouTube Music, y sus
// controles, a través de la sesión multimedia que esas apps publican (la misma
// de la notificación y la pantalla de bloqueo). Solo mira esas dos apps.
class ExternalMediaBridge(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "musicplayer/external_media")
    private val events = EventChannel(messenger, "musicplayer/external_media/events")
    private val manager = context.getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
    private val listener = ComponentName(context, MediaListenerService::class.java)
    private val main = Handler(Looper.getMainLooper())

    private var sink: EventChannel.EventSink? = null
    private var controller: MediaController? = null
    private var listening = false
    private var artFor: MediaMetadata? = null
    private var art: ByteArray? = null

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    fun dispose() {
        onCancel(null)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAccess" -> result.success(hasAccess())
            "openAccessSettings" -> result.success(openAccessSettings())
            "openApp" -> {
                val pkg = controller?.packageName ?: call.argument<String>("package")
                val intent = pkg?.let { context.packageManager.getLaunchIntentForPackage(it) }
                if (intent == null) {
                    result.success(false)
                } else {
                    context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
            }
            "play", "pause", "next", "previous", "seekTo" -> {
                val controls = controller?.transportControls
                if (controls == null) {
                    result.success(false)
                    return
                }
                when (call.method) {
                    "play" -> controls.play()
                    "pause" -> controls.pause()
                    "next" -> controls.skipToNext()
                    "previous" -> controls.skipToPrevious()
                    "seekTo" -> controls.seekTo((call.argument<Number>("ms") ?: 0).toLong())
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        attach()
    }

    override fun onCancel(arguments: Any?) {
        detach()
        sink = null
    }

    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { select(it) }

    private val callback = object : MediaController.Callback() {
        override fun onPlaybackStateChanged(state: PlaybackState?) = emit()
        override fun onMetadataChanged(metadata: MediaMetadata?) = emit()
        override fun onSessionDestroyed() = select(activeSessions())
    }

    private fun hasAccess(): Boolean {
        val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == listener }
    }

    private fun openAccessSettings(): Boolean {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, listener.flattenToString())
        } else {
            Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
        }
        return try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            try {
                context.startActivity(
                    Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                true
            } catch (e: Exception) {
                false
            }
        }
    }

    private fun attach() {
        detach()
        if (!hasAccess()) {
            sink?.success(mapOf("access" to false))
            return
        }
        try {
            manager.addOnActiveSessionsChangedListener(sessionsChanged, listener, main)
            listening = true
            select(manager.getActiveSessions(listener))
        } catch (e: SecurityException) {
            sink?.success(mapOf("access" to false))
        }
    }

    private fun detach() {
        if (listening) manager.removeOnActiveSessionsChangedListener(sessionsChanged)
        listening = false
        controller?.unregisterCallback(callback)
        controller = null
    }

    private fun activeSessions(): List<MediaController> = try {
        manager.getActiveSessions(listener)
    } catch (e: SecurityException) {
        emptyList()
    }

    private fun select(sessions: List<MediaController>?) {
        val candidates = sessions.orEmpty().filter { it.packageName in APPS }
        val next = candidates.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING } ?: candidates.firstOrNull()
        if (next?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(callback)
            controller = next
            next?.registerCallback(callback, main)
        }
        emit()
    }

    private fun emit() {
        sink?.success(mapOf("access" to true, "session" to controller?.let { snapshot(it) }))
    }

    private fun snapshot(c: MediaController): Map<String, Any?> {
        val m = c.metadata
        val s = c.playbackState
        val playing = s?.state == PlaybackState.STATE_PLAYING || s?.state == PlaybackState.STATE_BUFFERING
        var position = s?.position ?: 0L
        if (playing && s != null && s.lastPositionUpdateTime > 0) {
            position += ((SystemClock.elapsedRealtime() - s.lastPositionUpdateTime) * s.playbackSpeed).toLong()
        }
        val actions = s?.actions ?: 0L
        // Sin acciones declaradas no se sabe qué admite: se ofrecen todos los controles.
        fun can(action: Long) = actions == 0L || actions and action != 0L
        return mapOf(
            "package" to c.packageName,
            "app" to APPS[c.packageName],
            "title" to (m?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: m?.description?.title?.toString()),
            "artist" to (m?.getString(MediaMetadata.METADATA_KEY_ARTIST) ?: m?.description?.subtitle?.toString()),
            "album" to m?.getString(MediaMetadata.METADATA_KEY_ALBUM),
            "durationMs" to (m?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L),
            "positionMs" to position.coerceAtLeast(0L),
            "speed" to (s?.playbackSpeed ?: 1f).toDouble(),
            "playing" to playing,
            "canNext" to can(PlaybackState.ACTION_SKIP_TO_NEXT),
            "canPrevious" to can(PlaybackState.ACTION_SKIP_TO_PREVIOUS),
            "canSeek" to can(PlaybackState.ACTION_SEEK_TO),
            "artwork" to artwork(m),
        )
    }

    // La portada se convierte una vez por canción, a un tamaño pequeño.
    private fun artwork(m: MediaMetadata?): ByteArray? {
        if (m == null) return null
        if (m == artFor) return art
        val bitmap = m.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: m.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: m.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
        art = bitmap?.let {
            val scale = minOf(1f, 400f / maxOf(it.width, it.height))
            val small = if (scale < 1f) {
                Bitmap.createScaledBitmap(it, (it.width * scale).toInt(), (it.height * scale).toInt(), true)
            } else {
                it
            }
            ByteArrayOutputStream().use { out ->
                small.compress(Bitmap.CompressFormat.JPEG, 85, out)
                out.toByteArray()
            }
        }
        artFor = m
        return art
    }

    private companion object {
        val APPS = mapOf(
            "com.brave.browser" to "Brave",
            "com.google.android.apps.youtube.music" to "YouTube Music",
        )
    }
}
