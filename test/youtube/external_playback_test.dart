import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/services/app_services.dart';
import 'package:musicplayer/services/playback/external_playback.dart';
import 'package:musicplayer/services/playback/playback_queue.dart';
import 'package:musicplayer/widgets/player/now_playing_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('musicplayer/external_media');
  final calls = <MethodCall>[];
  var now = DateTime(2026, 12, 21, 12);

  Map<String, Object?> braveSession({bool playing = true, int positionMs = 30000}) => {
        'package': 'com.brave.browser',
        'app': 'Brave',
        'title': 'Canción',
        'artist': 'Artista',
        'durationMs': 200000,
        'positionMs': positionMs,
        'speed': 1.0,
        'playing': playing,
        'canNext': true,
        'canPrevious': false,
        'canSeek': true,
      };

  late ExternalPlayback playback;

  setUp(() {
    calls.clear();
    now = DateTime(2026, 12, 21, 12);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    playback = ExternalPlayback(clock: () => now);
  });

  tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  test('lee lo que suena en Brave', () {
    playback.onEventForTest({'access': true, 'session': braveSession()});
    final s = playback.session!;
    expect(playback.hasAccess, isTrue);
    expect(s.appName, 'Brave');
    expect(s.title, 'Canción');
    expect(s.artist, 'Artista');
    expect(s.duration, const Duration(seconds: 200));
    expect(s.canPrevious, isFalse);
    expect(s.playing, isTrue);
  });

  test('sin duración ni textos útiles no inventa datos', () {
    playback.onEventForTest({
      'access': true,
      'session': {'package': 'com.brave.browser', 'title': '  ', 'durationMs': 0},
    });
    expect(playback.session!.title, isNull);
    expect(playback.session!.duration, isNull);
    expect(playback.session!.appName, 'com.brave.browser');
  });

  test('estima el avance mientras suena y no pasa del final', () {
    playback.onEventForTest({'access': true, 'session': braveSession()});
    final s = playback.session!;
    expect(s.positionAt(now.add(const Duration(seconds: 10))), const Duration(seconds: 40));
    expect(s.positionAt(now.add(const Duration(hours: 1))), const Duration(seconds: 200));
    playback.onEventForTest({'access': true, 'session': braveSession(playing: false)});
    expect(playback.session!.positionAt(now.add(const Duration(seconds: 10))), const Duration(seconds: 30));
  });

  test('sin permiso no hay sesión', () {
    playback.onEventForTest({'access': false});
    expect(playback.hasAccess, isFalse);
    expect(playback.session, isNull);
  });

  test('pausar se ve de inmediato y se envía a Brave', () async {
    playback.onEventForTest({'access': true, 'session': braveSession()});
    now = now.add(const Duration(seconds: 5));
    await playback.togglePlay();
    expect(calls.single.method, 'pause');
    expect(playback.session!.playing, isFalse);
    expect(playback.session!.position, const Duration(seconds: 35));
    await playback.togglePlay();
    expect(calls.last.method, 'play');
  });

  test('siguiente, anterior y adelantar', () async {
    playback.onEventForTest({'access': true, 'session': braveSession()});
    await playback.next();
    await playback.previous();
    await playback.seekTo(const Duration(seconds: 90));
    expect(calls.map((c) => c.method), ['next', 'previous', 'seekTo']);
    expect((calls.last.arguments as Map)['ms'], 90000);
    expect(playback.session!.position, const Duration(seconds: 90));
  });

  test('al empezar un video en la app se pausa Brave solo si suena', () async {
    playback.onEventForTest({'access': true, 'session': braveSession(playing: false)});
    playback.pauseIfPlaying();
    expect(calls, isEmpty);
    playback.onEventForTest({'access': true, 'session': braveSession()});
    playback.pauseIfPlaying();
    await Future<void>.delayed(Duration.zero);
    expect(calls.single.method, 'pause');
  });

  test('sin sesión los controles no hacen nada', () async {
    await playback.togglePlay();
    await playback.next();
    await playback.seekTo(Duration.zero);
    expect(calls, isEmpty);
  });

  test('pasar una canción sin permiso lo ofrece; al aparecer la sesión, se quita', () {
    playback.handedOff('Brave');
    expect(playback.handedOffTo, 'Brave');
    playback.onEventForTest({'access': true, 'session': braveSession()});
    expect(playback.handedOffTo, isNull);
  });

  group('barra inferior', () {
    setUp(() {
      playbackQueue = PlaybackQueue();
      externalPlayback = playback;
    });

    Future<void> pump(WidgetTester tester) =>
        tester.pumpWidget(const MaterialApp(home: Scaffold(bottomNavigationBar: NowPlayingBar(standalone: true))));

    testWidgets('sin nada sonando no se muestra', (tester) async {
      await pump(tester);
      expect(find.byType(InkWell), findsNothing);
    });

    testWidgets('ofrece el permiso tras pasar la canción a Brave', (tester) async {
      playback.handedOff('Brave');
      await pump(tester);
      expect(find.text('Sonando en Brave'), findsOneWidget);
      expect(find.text('Toca para controlarlo desde aquí'), findsOneWidget);
      await tester.tap(find.text('Sonando en Brave'));
      await tester.pumpAndSettle();
      expect(find.text('Controlar la reproducción desde aquí'), findsOneWidget);
      expect(find.textContaining('no lee tus notificaciones'), findsOneWidget);
      await tester.tap(find.text('Abrir ajustes'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'openAccessSettings');
    });

    testWidgets('muestra lo que suena en Brave y lo pausa', (tester) async {
      playback.onEventForTest({'access': true, 'session': braveSession()});
      await pump(tester);
      expect(find.text('Canción'), findsOneWidget);
      expect(find.text('Artista · En Brave'), findsOneWidget);
      await tester.tap(find.byTooltip('Pausar'));
      await tester.pump();
      expect(calls.single.method, 'pause');
      expect(find.byTooltip('Reproducir'), findsOneWidget);
    });

    testWidgets('al tocarla abre los controles completos', (tester) async {
      // Pantalla de teléfono vertical: el panel completo cabe.
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      playback.onEventForTest({'access': true, 'session': braveSession()});
      await pump(tester);
      await tester.tap(find.text('Canción'));
      await tester.pumpAndSettle();
      expect(find.text('Sonando en Brave'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('Abrir Brave'), findsOneWidget);
      // Anterior desactivado: Brave no lo ofrece para esta canción.
      final previous = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.skip_previous_rounded));
      expect(previous.onPressed, isNull);
      await tester.tap(find.text('Abrir Brave'));
      await tester.pump();
      expect(calls.last.method, 'openApp');
      // Cierra el panel para que no quede el temporizador activo.
      Navigator.of(tester.element(find.byType(Slider))).pop();
      await tester.pumpAndSettle();
    });
  });
}
