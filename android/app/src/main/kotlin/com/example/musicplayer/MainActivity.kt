package com.example.musicplayer

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.media.audiofx.AudioEffect
import android.net.Uri
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Comparte el motor de Flutter con el servicio de audio en segundo plano.
class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null
    private var browserChannel: MethodChannel? = null
    private var externalMedia: ExternalMediaBridge? = null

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
        externalMedia = ExternalMediaBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        // Abrir un enlace en un navegador aunque haya una app que lo reclame
        // (music.youtube.com lo abre la app de YouTube Music si está instalada).
        browserChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musicplayer/browser").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasBrave" -> result.success(isInstalled(BRAVE))
                    "open" -> {
                        val url = call.argument<String>("url")
                        result.success(if (url == null) null else openInBrowser(url))
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Abre [url] en Brave, o en el navegador predeterminado. Devuelve el paquete usado, o null. */
    private fun openInBrowser(url: String): String? {
        val pkg = if (isInstalled(BRAVE)) BRAVE else defaultBrowser() ?: return null
        return try {
            startActivity(
                Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                    .setPackage(pkg)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            pkg
        } catch (e: ActivityNotFoundException) {
            null
        }
    }

    // Un dominio que ninguna app reclama: lo abre el navegador predeterminado.
    // Si no hay uno elegido, responde el selector del sistema ("android").
    private fun defaultBrowser(): String? =
        packageManager.resolveActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse("https://www.example.com")).addCategory(Intent.CATEGORY_BROWSABLE),
            PackageManager.MATCH_DEFAULT_ONLY
        )?.activityInfo?.packageName?.takeIf { it != "android" }

    private fun isInstalled(pkg: String): Boolean = try {
        packageManager.getPackageInfo(pkg, 0)
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        browserChannel?.setMethodCallHandler(null)
        browserChannel = null
        externalMedia?.dispose()
        externalMedia = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun sessionIntent(action: String, session: Int) = Intent(action).apply {
        putExtra(AudioEffect.EXTRA_AUDIO_SESSION, session)
        putExtra(AudioEffect.EXTRA_PACKAGE_NAME, packageName)
        putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC)
    }

    private fun panelIntent(session: Int) =
        sessionIntent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL, session)

    private companion object {
        const val BRAVE = "com.brave.browser"
    }
}
