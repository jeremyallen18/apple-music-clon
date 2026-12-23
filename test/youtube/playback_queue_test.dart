import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/music_track.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/playback/playback_queue.dart';
import 'package:musicplayer/services/playback/youtube_music_handoff.dart';
import 'package:musicplayer/widgets/player/youtube_embedded_player.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'fakes.dart';

void main() {
  late PlaybackQueue queue;
  final tracks = [
    track(vid(1)),
    track(vid(2), availability: TrackAvailability.unavailable),
    track(vid(3)),
    track(vid(4), availability: TrackAvailability.notEmbeddable),
  ];

  setUp(() => queue = PlaybackQueue(random: Random(1)));

  test('empieza en la canción elegida con su contexto', () {
    queue.playTracks(tracks, 2, contextTitle: 'Para correr');
    expect(queue.current!.videoId, vid(3));
    expect(queue.contextTitle, 'Para correr');
    expect(queue.error, isNull);
  });

  test('recuerda la lista de origen para seguir en YouTube Music', () {
    queue.playTracks(tracks, 0, contextTitle: 'Para correr', contextPlaylistId: 'PL1');
    expect(queue.contextPlaylistId, 'PL1');
    queue.playTracks(tracks, 0, contextTitle: 'Búsqueda: rock');
    expect(queue.contextPlaylistId, isNull);
  });

  test('enlace de YouTube Music con y sin lista', () {
    expect(youtubeMusicUri(track(vid(1))).toString(), 'https://music.youtube.com/watch?v=${vid(1)}');
    expect(
      youtubeMusicUri(track(vid(1)), playlistId: 'PL1').toString(),
      'https://music.youtube.com/watch?v=${vid(1)}&list=PL1',
    );
    expect(youtubeMusicUri(track(vid(1)), playlistId: '').queryParameters.containsKey('list'), isFalse);
  });

  test('siguiente y anterior saltan las que no se pueden reproducir', () {
    queue.playTracks(tracks, 0);
    expect(queue.hasPrevious, isFalse);
    expect(queue.next(), isTrue);
    expect(queue.current!.videoId, vid(3), reason: 'Salta la no disponible');
    expect(queue.hasNext, isFalse, reason: 'La última no permite reproducirse fuera de YouTube');
    expect(queue.next(), isFalse);
    expect(queue.previous(), isTrue);
    expect(queue.current!.videoId, vid(1));
  });

  test('elegir una no disponible deja el motivo en español', () {
    queue.playTracks(tracks, 1);
    expect(queue.error!.message, 'Esta canción no está disponible para reproducirse.');
    queue.jumpTo(3);
    expect(queue.error!.kind, AppErrorKind.embeddingDisabled);
  });

  test('un id de video inválido no se intenta cargar', () {
    var paused = 0;
    queue.onWillPlay = () => paused++;
    queue.playTracks([const MusicTrack(videoId: 'no-valido', title: 'Rota')], 0);
    expect(queue.error!.kind, AppErrorKind.invalidVideo);
    expect(paused, 0, reason: 'No se pausa la música del teléfono para nada');
  });

  test('cada elección sube la generación y reinicia el punto de retomar', () {
    queue.playTracks(tracks, 0);
    final g = queue.generation;
    queue.savePosition(const Duration(seconds: 42));
    expect(queue.resumeAt, const Duration(seconds: 42));
    queue.jumpTo(0);
    expect(queue.generation, g + 1);
    expect(queue.resumeAt, Duration.zero);
  });

  test('al elegir una canción se pausa la música del dispositivo', () {
    var paused = 0;
    queue.onWillPlay = () => paused++;
    queue.playTracks(tracks, 0);
    queue.next();
    expect(paused, 2);
  });

  test('aleatorio empieza por una que se puede reproducir', () {
    for (var seed = 0; seed < 20; seed++) {
      final q = PlaybackQueue(random: Random(seed))..playTracks(tracks, 0, shuffle: true);
      expect(q.current!.isPlayable, isTrue);
      expect(q.tracks, hasLength(tracks.length));
    }
  });

  test('avisa cuando empieza a sonar', () {
    MusicTrack? started;
    queue.onStarted = (t) => started = t;
    queue.playTracks(tracks, 2);
    queue.reportStarted();
    expect(started!.videoId, vid(3));
  });

  test('upcoming y clear', () {
    queue.playTracks(tracks, 1);
    expect(queue.upcoming.map((t) => t.videoId), [vid(3), vid(4)]);
    queue.clear();
    expect(queue.current, isNull);
    expect(queue.upcoming, isEmpty);
  });

  test('una lista vacía no cambia nada', () {
    queue.playTracks(const [], 0);
    expect(queue.current, isNull);
  });

  group('errores del reproductor de YouTube', () {
    test('se traducen a mensajes en español', () {
      expect(playerErrorFor(YoutubeError.invalidParam).kind, AppErrorKind.invalidVideo);
      expect(playerErrorFor(YoutubeError.videoNotFound).kind, AppErrorKind.videoUnavailable);
      expect(playerErrorFor(YoutubeError.cannotFindVideo).kind, AppErrorKind.videoUnavailable);
      expect(playerErrorFor(YoutubeError.notEmbeddable).kind, AppErrorKind.embeddingDisabled);
      expect(playerErrorFor(YoutubeError.sameAsNotEmbeddable).kind, AppErrorKind.embeddingDisabled);
      expect(playerErrorFor(YoutubeError.sameAsNotEmbeddable2).kind, AppErrorKind.embeddingDisabled);
      expect(playerErrorFor(YoutubeError.html5Error).kind, AppErrorKind.playerFailed);
      expect(playerErrorFor(YoutubeError.unknown).message, 'No se pudo iniciar el reproductor de YouTube.');
    });

    test('el error informado queda en la cola para mostrarlo', () {
      queue.playTracks(tracks, 0);
      queue.reportError(playerErrorFor(YoutubeError.notEmbeddable));
      expect(queue.error!.message, 'El dueño de este video no permite reproducirlo fuera de YouTube.');
      queue.next();
      expect(queue.error, isNull, reason: 'Al pasar a otra canción el error se limpia');
    });
  });
}
