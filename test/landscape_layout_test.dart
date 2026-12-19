import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/main.dart';
import 'package:musicplayer/screens/home_shell.dart';
import 'package:musicplayer/screens/lyrics_screen.dart';
import 'package:musicplayer/screens/player_screen.dart';
import 'package:musicplayer/screens/queue_screen.dart';

import 'fake_player.dart';

late FakePlayer fake;

Widget app(Widget home) => MaterialApp(theme: kDarkTheme, home: home);

/// Teléfono vertical de 411 × 891.
void portrait(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.625;
  tester.view.padding = const FakeViewPadding(top: 63, bottom: 63);
  tester.view.viewPadding = const FakeViewPadding(top: 63, bottom: 63);
}

/// El mismo teléfono girado: la cámara queda a la izquierda y los botones
/// del sistema a la derecha.
void landscape(WidgetTester tester) {
  tester.view.physicalSize = const Size(2340, 1080);
  tester.view.devicePixelRatio = 2.625;
  tester.view.padding = const FakeViewPadding(left: 84, top: 63, right: 126);
  tester.view.viewPadding = const FakeViewPadding(left: 84, top: 63, right: 126);
}

void main() {
  setUpAll(() {
    fake = installFakePlayer();
    // La biblioteca guarda su copia en la carpeta de la app.
    final dir = Directory.systemTemp.createTempSync('landscape_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
  });

  setUp(() => fake.reset());

  testWidgets('al girar, la navegación pasa al costado y la pestaña abierta se mantiene', (tester) async {
    portrait(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const HomeShell()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Biblioteca')));
    await tester.pump(const Duration(milliseconds: 500));

    landscape(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 1);
    // El mini reproductor sigue abajo, fuera de la cámara y de los botones del sistema.
    final mini = tester.getRect(find.text('Uno'));
    expect(mini.left, greaterThan(tester.getRect(find.byType(NavigationRail)).right));
    expect(mini.right, lessThan(891 - 48));

    portrait(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en horizontal, el reproductor pone la portada junto a los controles', (tester) async {
    landscape(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const AlwaysDark(child: PlayerScreen())));
    await tester.pump(const Duration(milliseconds: 500));

    final art = tester.getRect(find.byWidgetPredicate((w) => w is Hero && w.tag == 'artwork'));
    expect(art.height, greaterThan(250));
    expect(tester.getRect(find.byTooltip('Pausar')).left, greaterThan(art.right));

    // Con las opciones abiertas todo sigue a la vista, sin desplazar nada.
    // (Primero un cuadro para que empiecen las animaciones, después el tiempo que duran.)
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getRect(find.text('Ajustes')).bottom, lessThanOrEqualTo(411));
    await tester.tap(find.byTooltip('Menos opciones'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Pausar'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.playing, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en horizontal, arrastrar hacia abajo sobre los controles cierra el reproductor', (tester) async {
    landscape(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(PlayerScreen.route()),
            child: const Text('abrir'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlayerScreen), findsOneWidget);

    // La columna de la derecha solo se desplaza si no cabe: aquí cabe, así que el gesto cierra.
    final gesture = await tester.startGesture(tester.getCenter(find.text('Uno')));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PlayerScreen), findsNothing);
  });

  testWidgets('en un teléfono chico con texto grande los controles se achican sin desbordarse', (tester) async {
    tester.view.physicalSize = const Size(1680, 945); // 640 × 360
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(app(const AlwaysDark(child: PlayerScreen())));
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.getRect(find.byTooltip('Repetir: no')).right, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('en horizontal, la cola y la letra quedan a la derecha de los controles', (tester) async {
    landscape(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const QueueScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    final play = tester.getRect(find.byTooltip('Pausar'));
    expect(tester.getRect(find.text('A continuación')).left, greaterThan(play.right));
    expect(tester.getRect(find.text('Dos')).left, greaterThan(play.right));

    await tester.pumpWidget(app(const LyricsScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    // La columna de la izquierda tiene la canción y los controles; la letra va al lado.
    expect(find.text('Uno'), findsOneWidget);
    expect(find.byTooltip('Pausar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
