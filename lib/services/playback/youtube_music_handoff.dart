import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/music_track.dart';

/// Enlace de YouTube Music para [track], dentro de [playlistId] si se indica.
/// La app oficial de YouTube Music abre estos enlaces; sin ella, se abre la web.
Uri youtubeMusicUri(MusicTrack track, {String? playlistId}) => Uri.https('music.youtube.com', '/watch', {
      'v': track.videoId,
      if (playlistId != null && playlistId.isNotEmpty) 'list': playlistId,
    });

/// Abre [track] en la app oficial de YouTube Music, que sí permite escuchar en
/// segundo plano (con YouTube Premium). Si no está instalada, usa lo que el
/// teléfono tenga para el enlace (la app de YouTube o el navegador).
/// False si no se pudo abrir con nada.
Future<bool> openInYouTubeMusic(MusicTrack track, {String? playlistId}) async {
  final uri = youtubeMusicUri(track, playlistId: playlistId);
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication)) return true;
  } catch (_) {
    // Ninguna app (que no sea el navegador) abre el enlace: se intenta con el navegador.
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

const _browser = MethodChannel('musicplayer/browser');

/// Si Brave está instalado. Brave sigue reproduciendo con la app cerrada o la
/// pantalla apagada (función del navegador, no de esta app).
Future<bool> isBraveInstalled() async {
  try {
    return await _browser.invokeMethod<bool>('hasBrave') ?? false;
  } catch (_) {
    return false;
  }
}

/// Abre [track] (y su lista) en music.youtube.com con Brave, aunque esté instalada
/// la app de YouTube Music. Sin Brave, usa el navegador predeterminado.
/// False si no se pudo abrir.
Future<bool> openInBrowser(MusicTrack track, {String? playlistId}) async {
  final uri = youtubeMusicUri(track, playlistId: playlistId);
  try {
    if (await _browser.invokeMethod<String>('open', {'url': uri.toString()}) != null) return true;
  } catch (_) {
    // Sin el canal nativo (otra plataforma): se deja el enlace al sistema.
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
