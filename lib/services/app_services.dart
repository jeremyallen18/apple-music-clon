import 'dart:async';

import 'authentication/auth_service.dart';
import 'authentication/google_auth_gateway.dart';
import 'playback/external_playback.dart';
import 'playback/playback_queue.dart';
import 'youtube_music/library_sync_service.dart';
import 'youtube_music/youtube_data_client.dart';
import 'youtube_music/youtube_music_service.dart';

/// Servicios de YouTube para toda la app, como las demás instancias únicas
/// (`playlists`, `playStats`). Las pruebas los reemplazan con [installYouTubeServices].
late AuthService auth;
late YouTubeMusicService youtubeMusic;
late LibrarySyncService youtubeLibrary;
late PlaybackQueue playbackQueue;

/// Lo que suena en Brave o YouTube Music, y sus controles. Solo escucha tras
/// [ExternalPlayback.start] (lo llama [installDefaultYouTubeServices]).
ExternalPlayback externalPlayback = ExternalPlayback();

/// Crea y conecta los servicios. [pauseDeviceAudio] pausa la música del
/// teléfono cuando empieza un video, para que no suenen las dos a la vez.
void installYouTubeServices({
  required AuthService authService,
  required YouTubeMusicService music,
  LibrarySyncService? library,
  PlaybackQueue? queue,
  void Function()? pauseDeviceAudio,
}) {
  auth = authService;
  youtubeMusic = music;
  youtubeLibrary = library ?? LibrarySyncService(music);
  playbackQueue = queue ?? PlaybackQueue();

  auth.onAccountRemoved = youtubeLibrary.deleteAccountData;
  playbackQueue
    ..onWillPlay = pauseDeviceAudio
    ..onStarted = youtubeLibrary.recordPlayed;
  auth.addListener(_onAuthChanged);
  _onAuthChanged();
}

/// Servicios reales: Google Sign-In y la YouTube Data API.
void installDefaultYouTubeServices({void Function()? pauseDeviceAudio}) {
  final authService = AuthService(GoogleSignInGateway());
  final client = YouTubeDataClient(authService, onSessionRejected: authService.expireSession);
  installYouTubeServices(
    authService: authService,
    music: YouTubeDataMusicService(client),
    pauseDeviceAudio: () {
      pauseDeviceAudio?.call();
      externalPlayback.pauseIfPlaying();
    },
  );
  externalPlayback.start();
  unawaited(authService.start());
}

/// Al entrar se abre la biblioteca de esa cuenta; al salir se olvida (y la
/// cola, que es de esa cuenta).
void _onAuthChanged() {
  final user = auth.user;
  if (auth.status == AuthStatus.signedIn && user != null) {
    if (youtubeLibrary.accountId != user.id) unawaited(youtubeLibrary.openAccount(user.id));
  } else if (auth.status == AuthStatus.signedOut && youtubeLibrary.accountId != null) {
    youtubeLibrary.closeAccount();
    playbackQueue.clear();
  }
}
