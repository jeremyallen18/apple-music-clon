import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/play_stats.dart';
import 'package:musicplayer/services/player_controller.dart';

import 'fake_android.dart';

const uno = '/m/uno.mp3', dos = '/m/dos.mp3', tres = '/m/tres.mp3';
const songs = [
  Song(path: uno, title: 'Uno', artist: 'Ana', album: 'Sol'),
  Song(path: dos, title: 'Dos', artist: 'Ana', album: 'Sol'),
  Song(path: tres, title: 'Tres', artist: 'Ana', album: 'Sol'),
];

/// Lo que manda Android cuando otra app pide el audio un momento, lo devuelve,
/// o se queda con él.
final takesAudio = AudioInterruptionEvent(true, AudioInterruptionType.pause);
final givesBack = AudioInterruptionEvent(false, AudioInterruptionType.pause);
final keepsAudio = AudioInterruptionEvent(true, AudioInterruptionType.unknown);

/// Espera a que se cumpla [condition].
Future<void> until(bool Function() condition, String what) async {
  final limit = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(limit)) fail('No pasó a tiempo: $what');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Deja pasar más de lo que dura una canción.
Future<void> aWhile() => Future<void>.delayed(const Duration(milliseconds: 500));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late FakeAndroid android;
  late PlayerController controller;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('background_test');
    android = FakeAndroid(dir);
    controller = PlayerController();
    android.attach(controller);
    // Los ajustes guardados se cargan al crear el controlador.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  tearDown(() async {
    await android.dispose();
    await controller.stop();
    await playStats.flush();
    dir.deleteSync(recursive: true);
  });

  Future<void> hear(String path) => until(() => android.audible.contains(path), 'se oye $path');

  /// Empieza la cola con la app en pantalla y luego apaga la pantalla.
  Future<void> playThenScreenOff({List<Song> queue = songs}) async {
    await controller.playQueue(queue, 0);
    await hear(queue.first.path);
    expect(android.foreground, isTrue);
    android.visible = false;
  }

  void expectNeverLeftForeground() =>
      expect((android.exits, android.denied), (0, 0), reason: 'el servicio no debe salir de primer plano');

  void expectPaused() {
    expect(controller.isPlaying, isFalse);
    expect(controller.playbackState.value.playing, isFalse);
    expect(android.playing, isEmpty);
    expect(android.foreground, isFalse, reason: 'en pausa, el servicio debe soltar el teléfono');
  }

  group('con la pantalla apagada', () {
    test('la siguiente canción se oye', () async {
      await playThenScreenOff();
      await hear(dos);
      await hear(tres);
      expectNeverLeftForeground();
    });

    test('la siguiente canción se oye con transición suave', () async {
      await controller.setCrossfade(const Duration(milliseconds: 100));
      await playThenScreenOff();
      await until(() => android.playing.contains(dos), 'empieza la segunda');
      expect(android.playing, contains(uno), reason: 'la transición mezcla las dos');
      await hear(dos);
      await hear(tres);
      expectNeverLeftForeground();
    });

    test('se salta un archivo dañado, con y sin transición suave', () async {
      for (final fade in [Duration.zero, const Duration(milliseconds: 100)]) {
        android
          ..visible = true
          ..broken.add(dos);
        await controller.setCrossfade(fade);
        await playThenScreenOff();
        await hear(tres);
        expectNeverLeftForeground();
      }
    });

    test('la canción se repite', () async {
      await controller.setRepeatMode(AudioServiceRepeatMode.one);
      await playThenScreenOff();
      await aWhile();
      expect(android.audible, [uno]);
      expectNeverLeftForeground();
    });

    test('al terminar la cola queda en pausa', () async {
      await playThenScreenOff(queue: [songs.first]);
      await until(() => !controller.isPlaying, 'termina la cola');
      await aWhile();
      expectPaused();
    });

    test('el temporizador "al terminar la canción" la deja en pausa en la siguiente', () async {
      await playThenScreenOff();
      controller.setStopAfterCurrent();
      await until(() => !controller.isPlaying, 'termina la canción');
      await aWhile();
      expectPaused();
      expect(controller.current?.path, dos);
    });
  });

  group('otra app usa el audio un momento', () {
    test('la música espera, sigue sola y la siguiente canción se oye', () async {
      await playThenScreenOff();
      controller.onInterruption(takesAudio);
      await aWhile();
      expect(android.playing, isEmpty);
      expect(controller.isPlaying, isFalse, reason: 'la app muestra que no está sonando');

      controller.onInterruption(givesBack);
      await hear(uno);
      await hear(dos);
      expectNeverLeftForeground();
    });

    test('también a mitad de una transición suave', () async {
      await controller.setCrossfade(const Duration(milliseconds: 100));
      await playThenScreenOff();
      await until(() => controller.current?.path == dos, 'empieza la transición');
      controller.onInterruption(takesAudio); // La segunda todavía está cargando.
      await aWhile();
      expect(android.playing, isEmpty);

      controller.onInterruption(givesBack);
      await hear(dos);
      expectNeverLeftForeground();
    });

    test('si se pausa mientras tanto, no se reanuda sola', () async {
      await playThenScreenOff();
      controller.onInterruption(takesAudio);
      await controller.pause();
      controller.onInterruption(givesBack);
      await aWhile();
      expectPaused();
    });

    test('si se le da play mientras tanto, suena', () async {
      await playThenScreenOff();
      controller.onInterruption(takesAudio);
      await controller.play();
      await hear(uno);
      controller.onInterruption(givesBack);
      expect(controller.isPlaying, isTrue);
      expectNeverLeftForeground();
    });

    test('si estaba en pausa, no la hace sonar', () async {
      await playThenScreenOff();
      await controller.pause();
      controller
        ..onInterruption(takesAudio)
        ..onInterruption(givesBack);
      await aWhile();
      expectPaused();
    });

    test('si se queda con el audio, la música queda en pausa', () async {
      await playThenScreenOff();
      controller
        ..onInterruption(takesAudio)
        ..onInterruption(keepsAudio);
      await aWhile();
      expectPaused();
    });

    testWidgets('si tarda más de media hora, queda en pausa y no vuelve sola', (tester) async {
      await tester.runAsync(playThenScreenOff);
      controller.onInterruption(takesAudio);
      await tester.pump(const Duration(minutes: 29));
      expect(android.foreground, isTrue);
      await tester.pump(const Duration(minutes: 2));
      controller.onInterruption(givesBack);
      await tester.runAsync(aWhile);
      expectPaused();
    });
  });

  group('mientras la siguiente canción carga', () {
    setUp(() => android.loadTime = const Duration(milliseconds: 150));

    Future<void> startLoadingSecond() async {
      await playThenScreenOff();
      await until(() => controller.current?.path == dos, 'empieza a cargar la segunda');
    }

    for (final fade in [Duration.zero, const Duration(milliseconds: 100)]) {
      final how = fade == Duration.zero ? 'sin transición' : 'con transición suave';

      test('la pausa se respeta, $how', () async {
        await controller.setCrossfade(fade);
        await startLoadingSecond();
        await controller.pause();
        await aWhile();
        expectPaused();
        expect(controller.current?.path, dos);
      });

      test('la pausa se respeta aunque el archivo esté dañado, $how', () async {
        android.broken.add(dos);
        await controller.setCrossfade(fade);
        await startLoadingSecond();
        await controller.pause();
        await aWhile();
        expectPaused();
      });

      test('una llamada la hace esperar aunque el archivo esté dañado, $how', () async {
        android.broken.add(dos);
        await controller.setCrossfade(fade);
        await startLoadingSecond();
        controller.onInterruption(takesAudio);
        await aWhile();
        expect(android.playing, isEmpty);

        controller.onInterruption(givesBack);
        await hear(tres);
        expectNeverLeftForeground();
      });

      test('adelantarla no la deja callada, $how', () async {
        await controller.setCrossfade(fade);
        await startLoadingSecond();
        await controller.seek(const Duration(milliseconds: 100));
        await hear(dos);
        expectNeverLeftForeground();
      });
    }
  });

  test('si no se puede abrir ninguna, queda en pausa', () async {
    android.broken.addAll([uno, dos, tres]);
    await controller.playQueue(songs, 0);
    await aWhile();
    expectPaused();
  });
}
