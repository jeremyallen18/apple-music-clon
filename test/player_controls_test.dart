import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/main.dart';
import 'package:musicplayer/screens/player_screen.dart';
import 'package:musicplayer/screens/queue_screen.dart';

import 'fake_player.dart';

late FakePlayer fake;

Widget app(Widget home) => MaterialApp(theme: kDarkTheme, home: home);

void main() {
  setUpAll(() => fake = installFakePlayer());

  setUp(() => fake.reset());

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
  }

  testWidgets('los botones del reproductor responden y muestran el estado nuevo', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(const AlwaysDark(child: PlayerScreen())));
    await tester.pump(const Duration(milliseconds: 500));

    Future<void> tap(String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tap('Pausar');
    expect(fake.playing, isFalse);
    expect(find.byTooltip('Reproducir'), findsOneWidget);
    await tap('Reproducir');
    expect(fake.playing, isTrue);
    expect(find.byTooltip('Pausar'), findsOneWidget);

    await tap('Aleatorio: no');
    expect(find.byTooltip('Aleatorio: sí'), findsOneWidget);
    await tap('Aleatorio: sí');
    expect(find.byTooltip('Aleatorio: no'), findsOneWidget);

    await tap('Repetir: no');
    expect(find.byTooltip('Repetir: todas'), findsOneWidget);
    await tap('Repetir: todas');
    expect(find.byTooltip('Repetir: una'), findsOneWidget);
    await tap('Repetir: una');
    expect(find.byTooltip('Repetir: no'), findsOneWidget);

    await tap('Siguiente');
    expect(find.text('Dos'), findsOneWidget);
    await tap('Anterior');
    expect(find.text('Uno'), findsOneWidget);

    // En la última canción, "Siguiente" se desactiva.
    await tap('Siguiente');
    await tap('Siguiente');
    expect(find.text('Tres'), findsOneWidget);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.fast_forward_rounded)).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('arrastrar hacia abajo cierra el reproductor', (tester) async {
    phone(tester);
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

    // Con un cuadro entre cada movimiento, como un dedo real: así se nota si el
    // gesto se pierde cuando la pantalla empieza a moverse.
    final gesture = await tester.startGesture(tester.getCenter(find.text('Uno')));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PlayerScreen), findsNothing);
  });

  testWidgets('la cola se actualiza al cambiar aleatorio y al quitar una canción', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(const QueueScreen()));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byTooltip('Aleatorio: no'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Aleatorio: sí'), findsOneWidget);

    await tester.tap(find.byTooltip('Repetir: no'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Repetir: todas'), findsOneWidget);

    // Deslizar una canción la quita, y la lista se reconstruye sin ella.
    expect(find.text('Dos'), findsOneWidget);
    await tester.drag(find.text('Dos'), const Offset(-600, 0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('Dos'), findsNothing);
    expect(find.text('Tres'), findsOneWidget);
  });
}
