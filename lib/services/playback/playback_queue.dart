import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../models/music_track.dart';
import '../app_error.dart';

/// Qué suena y qué sigue en el reproductor de YouTube. No reproduce nada: el
/// video lo reproduce el reproductor oficial incrustado, que escucha esta cola.
///
/// La reproducción solo ocurre con el reproductor visible (pantalla
/// "Reproduciendo"); al salir se pausa y [resumeAt] recuerda el punto.
class PlaybackQueue extends ChangeNotifier {
  PlaybackQueue({Random? random}) : _random = random ?? Random();

  final Random _random;

  List<MusicTrack> _tracks = const [];
  int _index = -1;

  /// "Reproduciendo desde": nombre de la lista, búsqueda o canal.
  String? get contextTitle => _contextTitle;
  String? _contextTitle;

  /// Lista de YouTube de la que viene la cola, si viene de una (para seguir en YouTube Music).
  String? get contextPlaylistId => _contextPlaylistId;
  String? _contextPlaylistId;

  /// Sube cada vez que se elige una canción (aunque sea la misma otra vez):
  /// el reproductor la usa para saber que tiene que cargar el video.
  int get generation => _generation;
  int _generation = 0;

  /// Dónde retomar la canción actual al volver a abrir el reproductor.
  Duration get resumeAt => _resumeAt;
  Duration _resumeAt = Duration.zero;

  /// Por qué no se puede reproducir la canción actual, si es el caso.
  AppError? get error => _error;
  AppError? _error;

  /// Antes de empezar un video: pausa la música del dispositivo (lo asigna main).
  VoidCallback? onWillPlay;

  /// Cuando un video empieza a sonar (para "Reproducido recientemente").
  void Function(MusicTrack track)? onStarted;

  List<MusicTrack> get tracks => List.unmodifiable(_tracks);
  int get index => _index;
  MusicTrack? get current => _index >= 0 && _index < _tracks.length ? _tracks[_index] : null;

  /// Lo que sigue después de la actual.
  List<MusicTrack> get upcoming => _index < 0 ? const [] : _tracks.sublist(min(_index + 1, _tracks.length));

  bool get hasNext => _nextPlayable(_index, 1) != null;
  bool get hasPrevious => _nextPlayable(_index, -1) != null;

  /// Empieza [tracks] desde [startIndex]. Con [shuffle], las mezcla y empieza
  /// por la primera que se pueda reproducir.
  void playTracks(
    List<MusicTrack> tracks,
    int startIndex, {
    String? contextTitle,
    String? contextPlaylistId,
    bool shuffle = false,
  }) {
    if (tracks.isEmpty) return;
    var list = List.of(tracks);
    var start = startIndex.clamp(0, list.length - 1);
    if (shuffle) {
      list.shuffle(_random);
      start = _firstPlayable(list) ?? 0;
    }
    _tracks = list;
    _contextTitle = contextTitle;
    _contextPlaylistId = contextPlaylistId;
    _select(start);
  }

  /// Salta a la entrada [i] de la cola.
  void jumpTo(int i) {
    if (i < 0 || i >= _tracks.length) return;
    _select(i);
  }

  /// Pasa a la siguiente que se pueda reproducir. False si no hay más.
  bool next() {
    final i = _nextPlayable(_index, 1);
    if (i == null) return false;
    _select(i);
    return true;
  }

  bool previous() {
    final i = _nextPlayable(_index, -1);
    if (i == null) return false;
    _select(i);
    return true;
  }

  /// El reproductor no pudo con la canción actual.
  void reportError(AppError error) {
    _error = error;
    notifyListeners();
  }

  /// El video empezó a sonar.
  void reportStarted() {
    final track = current;
    if (track != null) onStarted?.call(track);
  }

  /// Guarda el punto actual para retomarlo (sin avisar a la interfaz).
  void savePosition(Duration position) => _resumeAt = position;

  void clear() {
    _tracks = const [];
    _index = -1;
    _contextTitle = null;
    _contextPlaylistId = null;
    _error = null;
    _resumeAt = Duration.zero;
    notifyListeners();
  }

  void _select(int i) {
    _index = i;
    _resumeAt = Duration.zero;
    _generation++;
    final track = _tracks[i];
    _error = track.isPlayable ? null : _errorFor(track);
    if (_error == null) onWillPlay?.call();
    notifyListeners();
  }

  static AppError _errorFor(MusicTrack track) {
    if (!isValidVideoId(track.videoId)) return const AppError(AppErrorKind.invalidVideo);
    return switch (track.availability) {
      TrackAvailability.notEmbeddable => const AppError(AppErrorKind.embeddingDisabled),
      _ => const AppError(AppErrorKind.videoUnavailable),
    };
  }

  int? _nextPlayable(int from, int step) {
    for (var i = from + step; i >= 0 && i < _tracks.length; i += step) {
      if (_tracks[i].isPlayable) return i;
    }
    return null;
  }

  static int? _firstPlayable(List<MusicTrack> list) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].isPlayable) return i;
    }
    return null;
  }
}
