import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/main.dart';
import 'package:musicplayer/models/music_track.dart';
import 'package:musicplayer/screens/authentication/login_screen.dart';
import 'package:musicplayer/screens/youtube/now_playing_screen.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/app_services.dart';
import 'package:musicplayer/services/authentication/auth_service.dart';
import 'package:musicplayer/services/playback/playback_queue.dart';
import 'package:musicplayer/services/storage/library_cache_store.dart';
import 'package:musicplayer/services/youtube_music/library_sync_service.dart';
import 'package:musicplayer/services/youtube_music/youtube_music_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Palabras en inglés que no deben aparecer en la interfaz.
final _english = RegExp(
  r'\b(Home|Library|Search|Playlists?|Albums?|Artists?|Songs?|Favorites|Recently|Now Playing|Sign in|'
  r'Connect|Sync|Loading|Retry|Settings|Error|Cancel|Next|Previous|Close|Play|Shuffle|No results)\b',
);

/// Todos los textos visibles de la pantalla.
List<String> visibleTexts(WidgetTester tester) => [
      for (final w in tester.widgetList<Text>(find.byType(Text)))
        if (w.data != null) w.data! else if (w.textSpan != null) w.textSpan!.toPlainText(),
    ];

void expectSpanish(WidgetTester tester) {
  for (final text in visibleTexts(tester)) {
    expect(_english.hasMatch(text), isFalse, reason: 'Texto en inglés: "$text"');
  }
}

void main() {
  late Directory root;
  late FakeGateway gateway;
  late FakeMusicService music;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('yt_ui_test');
    gateway = FakeGateway();
    music = FakeMusicService();
    installYouTubeServices(
      authService: AuthService(gateway),
      music: music,
      library: LibrarySyncService(music, storeFor: (id) => LibraryCacheStore(id, root: () async => root)),
      queue: PlaybackQueue(),
    );
    NowPlayingScreen.debugPlayerBuilder = (_) => const AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(color: Colors.black, child: Center(child: Text('Reproductor de YouTube'))),
        );
  });

  tearDown(() {
    NowPlayingScreen.debugPlayerBuilder = null;
    root.deleteSync(recursive: true);
  });

  Widget app() => MaterialApp(theme: kLightTheme, home: const AppRoot());

  /// Teléfono vertical de 411 × 891 (como en las demás pruebas de pantallas).
  void portrait(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(top: 63, bottom: 63);
    tester.view.viewPadding = const FakeViewPadding(top: 63, bottom: 63);
    addTearDown(tester.view.reset);
  }

  /// Deja correr las tareas reales (archivos) y unos cuadros.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Espera a que termine la sincronización en curso (lee y escribe archivos de verdad).
  Future<void> waitForSync(WidgetTester tester) async {
    for (var i = 0; i < 100 && (youtubeLibrary.syncing || !youtubeLibrary.loaded); i++) {
      await settle(tester);
    }
    expect(youtubeLibrary.syncing, isFalse);
    await settle(tester);
  }

  Future<void> signIn(WidgetTester tester) async {
    portrait(tester);
    await tester.runAsync(auth.start);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Continuar con Google'));
    await settle(tester);
    // Al abrir la cuenta sin caché, se sincroniza sola.
    await waitForSync(tester);
  }

  testWidgets('la pantalla de inicio de sesión está en español', (tester) async {
    await tester.runAsync(auth.start);
    await tester.pumpWidget(app());
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Tu música, a tu manera.'), findsOneWidget);
    expect(
      find.text('Conecta tu cuenta de Google para acceder a tu biblioteca de YouTube Music.'),
      findsOneWidget,
    );
    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.text('Al continuar, autorizas el acceso a los datos que la integración necesita.'), findsOneWidget);
    expect(find.text('Usar la música del dispositivo'), findsOneWidget);
    expectSpanish(tester);
  });

  testWidgets('un inicio de sesión cancelado muestra el aviso y deja reintentar', (tester) async {
    gateway.signInError = const AppError(AppErrorKind.signInCancelled);
    await tester.runAsync(auth.start);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Continuar con Google'));
    await settle(tester);
    expect(find.text('Cancelaste el inicio de sesión.'), findsOneWidget);
    expect(find.text('Continuar con Google'), findsOneWidget);
  });

  testWidgets('al iniciar sesión se ve Inicio con la biblioteca de la cuenta', (tester) async {
    await signIn(tester);
    expect(find.text('Inicio'), findsWidgets);
    expect(find.text('Biblioteca'), findsWidgets);
    expect(find.text('Buscar'), findsWidgets);
    expect(find.textContaining('Ana'), findsWidgets, reason: 'Saludo con el nombre de la cuenta');
    expect(find.text('Tus listas'), findsOneWidget);
    expect(find.text('Lista PL1'), findsOneWidget);
    expect(find.text('Me gusta'), findsOneWidget);
    expect(find.textContaining('Última sincronización: hoy'), findsOneWidget);
    expectSpanish(tester);
  });

  testWidgets('Biblioteca → Listas → una lista con sus canciones → Reproduciendo', (tester) async {
    await signIn(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Biblioteca')));
    await settle(tester);
    expect(find.text('Listas de reproducción'), findsOneWidget);
    expect(find.text('Suscripciones'), findsOneWidget);
    expect(find.text('En este dispositivo'), findsOneWidget);
    expectSpanish(tester);

    await tester.tap(find.text('Listas de reproducción'));
    await settle(tester);
    await tester.tap(find.text('Lista PL1').last);
    await settle(tester);
    expect(find.text('Canción ${vid(3)}'), findsOneWidget);
    expect(find.text('Canción ${vid(4)}'), findsOneWidget);
    expect(find.text('Reproducir'), findsOneWidget);
    expect(find.text('Aleatorio'), findsOneWidget);
    expect(find.textContaining('2 canciones'), findsOneWidget);
    expectSpanish(tester);

    await tester.tap(find.text('Canción ${vid(4)}'));
    await settle(tester);
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(find.text('Reproductor de YouTube'), findsOneWidget);
    expect(find.text('Reproduciendo'), findsOneWidget);
    expect(find.text('Reproduciendo desde: Lista PL1'), findsOneWidget);
    expect(find.text('Seguir en el navegador'), findsOneWidget);
    expect(find.text('YouTube Music'), findsOneWidget);
    expect(playbackQueue.contextPlaylistId, 'PL1');
    expect(playbackQueue.current!.videoId, vid(4));
    expectSpanish(tester);

    await tester.tap(find.byTooltip('Cerrar el reproductor'));
    await settle(tester);
    expect(find.textContaining('Toca para abrir el reproductor'), findsOneWidget,
        reason: 'Al cerrar queda la barra para volver; no sigue sonando de fondo');
  });

  testWidgets('el reproductor no queda tapado y muestra el motivo si una canción no se puede reproducir',
      (tester) async {
    await signIn(tester);
    playbackQueue.playTracks([track(vid(1), availability: TrackAvailability.notEmbeddable), track(vid(2))], 0);
    await tester.pumpWidget(MaterialApp(
      theme: kDarkTheme,
      home: NowPlayingScreen(queue: playbackQueue, playerBuilder: NowPlayingScreen.debugPlayerBuilder),
    ));
    await tester.pump();
    expect(find.text('El dueño de este video no permite reproducirlo fuera de YouTube.'), findsOneWidget);

    // Nada de la app se dibuja sobre el reproductor, y mide al menos 200 de alto.
    expect(find.text('Reproductor de YouTube').hitTestable(), findsOneWidget);
    final player = find.ancestor(of: find.text('Reproductor de YouTube'), matching: find.byType(AspectRatio));
    expect(tester.getSize(player).height, greaterThanOrEqualTo(200));

    await tester.tap(find.text('Siguiente').first);
    await tester.pump();
    expect(playbackQueue.current!.videoId, vid(2));
    expect(find.text('El dueño de este video no permite reproducirlo fuera de YouTube.'), findsNothing);
  });

  testWidgets('Buscar muestra resultados por categoría', (tester) async {
    await signIn(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Buscar')));
    await settle(tester);
    expect(find.text('Busca en YouTube'), findsOneWidget);
    expect(find.text('Canciones'), findsOneWidget);
    expect(find.text('Listas de reproducción'), findsOneWidget);
    expect(find.text('Artistas'), findsOneWidget);
    expectSpanish(tester);

    await tester.enterText(find.byType(TextField), 'rosalía');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(find.text('Encontrada'), findsOneWidget);
    expect(music.searches, 1);

    music.results = const SearchResults();
    await tester.tap(find.text('Artistas'));
    await settle(tester);
    expect(find.text('No se encontraron resultados'), findsOneWidget);
  });

  testWidgets('un error de sincronización se muestra en español con Reintentar', (tester) async {
    music
      ..ownChannelValue = null
      ..playlists = []
      ..subs = [];
    await signIn(tester);
    music.channelError = const AppError(AppErrorKind.network);
    music.playlistsError = const AppError(AppErrorKind.network);
    music.subsError = const AppError(AppErrorKind.network);
    youtubeLibrary.sync();
    await waitForSync(tester);
    expect(find.text('No se pudo conectar con YouTube. Revisa tu conexión a internet.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('la sesión expirada vuelve a la pantalla de inicio con el aviso', (tester) async {
    await signIn(tester);
    await tester.runAsync(auth.expireSession);
    await settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Tu sesión ha expirado. Inicia sesión nuevamente.'), findsOneWidget);
  });
}
