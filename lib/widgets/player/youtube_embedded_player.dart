import 'dart:async';

import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../services/app_error.dart';
import '../../services/playback/playback_queue.dart';

/// El reproductor oficial de YouTube (IFrame Player API dentro de un WebView)
/// para la canción actual de [queue].
///
/// Reglas que cumple:
/// - Se ve completo, con los controles, el logotipo y los enlaces de YouTube;
///   nada de la app se dibuja encima.
/// - Mide al menos 200 × 200 puntos (quien lo coloca da el ancho; ver [minWidth]).
/// - No reproduce en segundo plano: se pausa al salir de la app o de la pantalla.
/// - No separa el audio ni toca los anuncios.
class YouTubeEmbeddedPlayer extends StatefulWidget {
  const YouTubeEmbeddedPlayer({super.key, required this.queue, this.autoPlay = true});

  final PlaybackQueue queue;

  /// Empezar a reproducir apenas cargue. Si es false (al volver a abrir el
  /// reproductor), el video queda listo en el punto donde se dejó.
  final bool autoPlay;

  /// Ancho mínimo para que el reproductor 16:9 mida 200 de alto.
  static const minWidth = 356.0;

  static const aspectRatio = 16 / 9;

  @override
  State<YouTubeEmbeddedPlayer> createState() => _YouTubeEmbeddedPlayerState();
}

class _YouTubeEmbeddedPlayerState extends State<YouTubeEmbeddedPlayer> {
  late final YoutubePlayerController _controller;
  late final AppLifecycleListener _lifecycle;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Canción cargada en el reproductor (por [PlaybackQueue.generation]).
  int _loadedGeneration = -1;

  /// Ya se avisó que empezó a sonar la canción cargada.
  bool _startReported = false;

  /// Ya se informó un error de la canción cargada. El reproductor repite el
  /// último error en cada aviso hasta que cambia de estado: se informa una vez.
  bool _errorReported = false;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController(
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        interfaceLanguage: 'es',
        captionLanguage: 'es',
        strictRelatedVideos: true,
      ),
      onWebResourceError: _onWebError,
    );
    _subscriptions
      ..add(_controller.stream.listen(_onValue))
      ..add(_controller.videoStateStream.listen((s) => widget.queue.savePosition(s.position)));
    widget.queue.addListener(_onQueue);
    // Sin reproducción en segundo plano: al ocultarse la app, se pausa.
    _lifecycle = AppLifecycleListener(onHide: _pause, onPause: _pause);
    _load(autoPlay: widget.autoPlay);
  }

  @override
  void dispose() {
    widget.queue.removeListener(_onQueue);
    _lifecycle.dispose();
    for (final s in _subscriptions) {
      s.cancel();
    }
    // close() detiene el video y libera el WebView.
    unawaited(_controller.close());
    super.dispose();
  }

  void _pause() => unawaited(_controller.pauseVideo());

  void _onQueue() {
    if (widget.queue.generation != _loadedGeneration) _load(autoPlay: true);
  }

  /// Carga la canción actual de la cola. Si no se puede reproducir, no carga
  /// nada: la pantalla muestra el motivo que dejó la cola.
  void _load({required bool autoPlay}) {
    final queue = widget.queue;
    _loadedGeneration = queue.generation;
    _startReported = false;
    _errorReported = false;
    final track = queue.current;
    if (track == null || !track.isPlayable) {
      unawaited(_controller.stopVideo());
      return;
    }
    final start = queue.resumeAt.inMilliseconds / 1000;
    if (autoPlay) {
      unawaited(_controller.loadVideoById(videoId: track.videoId, startSeconds: start));
    } else {
      unawaited(_controller.cueVideoById(videoId: track.videoId, startSeconds: start));
    }
  }

  void _onValue(YoutubePlayerValue value) {
    final queue = widget.queue;
    if (value.error != YoutubeError.none) {
      if (!_errorReported) {
        _errorReported = true;
        queue.reportError(playerErrorFor(value.error));
      }
      return;
    }
    switch (value.playerState) {
      case PlayerState.playing when !_startReported:
        _startReported = true;
        queue.reportStarted();
      case PlayerState.ended:
        // Al terminar pasa a la siguiente de la cola (si no hay más, se queda).
        queue.next();
      default:
    }
  }

  void _onWebError(YoutubeWebResourceError error) {
    // Solo importa si no cargó la página del reproductor, no un recurso suelto.
    if (error.isForMainFrame ?? false) widget.queue.reportError(const AppError(AppErrorKind.network));
  }

  @override
  Widget build(BuildContext context) {
    return YoutubePlayer(
      controller: _controller,
      aspectRatio: YouTubeEmbeddedPlayer.aspectRatio,
      backgroundColor: Colors.black,
      enableFullScreenOnVerticalDrag: false,
    );
  }
}

/// Traduce los códigos de error del reproductor de YouTube.
AppError playerErrorFor(YoutubeError error) => switch (error) {
      YoutubeError.invalidParam => const AppError(AppErrorKind.invalidVideo, detail: 'código 2'),
      YoutubeError.videoNotFound ||
      YoutubeError.cannotFindVideo =>
        AppError(AppErrorKind.videoUnavailable, detail: 'código ${error.code}'),
      YoutubeError.notEmbeddable ||
      YoutubeError.sameAsNotEmbeddable ||
      YoutubeError.sameAsNotEmbeddable2 =>
        AppError(AppErrorKind.embeddingDisabled, detail: 'código ${error.code}'),
      _ => AppError(AppErrorKind.playerFailed, detail: 'código ${error.code}'),
    };
