package com.example.musicplayer

import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.audiofx.AudioEffect
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Comparte el motor de Flutter con el servicio de audio en segundo plano.
class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Efectos de sonido del sistema (SoundAlive en Samsung): es el ecualizador
        // de la app y funciona con cualquier salida, también con Bluetooth.
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musicplayer/audio_effects").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPanel" -> result.success(panelIntent(0).resolveActivity(packageManager) != null)
                    "openSession", "closeSession" -> {
                        val session = call.argument<Int>("session")
                        if (session == null || session == 0) {
                            result.success(false)
                        } else {
                            val action = if (call.method == "openSession") {
                                AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION
                            } else {
                                AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION
                            }
                            sendBroadcast(sessionIntent(action, session))
                            result.success(true)
                        }
                    }
                    "openPanel" -> {
                        val session = call.argument<Int>("session") ?: 0
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(panelIntent(session), 0)
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun sessionIntent(action: String, session: Int) = Intent(action).apply {
        putExtra(AudioEffect.EXTRA_AUDIO_SESSION, session)
        putExtra(AudioEffect.EXTRA_PACKAGE_NAME, packageName)
        putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
    }

    private fun panelIntent(session: Int) =
        sessionIntent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL, session)
}
