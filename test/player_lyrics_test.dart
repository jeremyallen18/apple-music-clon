import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/lyrics.dart';
import 'package:musicplayer/services/lyrics_translator.dart';
import 'package:musicplayer/services/ui_settings.dart';
import 'package:musicplayer/widgets/karaoke_text.dart';
import 'package:musicplayer/widgets/player_lyrics.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Una línea de letra, ya sea texto normal o la línea en karaoke.
Finder lyric(String text) => find.byWidgetPredicate(
    (w) => (w is Text && w.data == text) || (w is KaraokeText && w.text == text),
    description: 'línea "$text"');

void main() {
  final lyrics = parseLyrics('[00:05.00]Primera línea\n[00:10.00]\n[00:15.00]Tercera línea', source: 'prueba')!;

  testWidgets('muestra la línea que suena y la siguiente, y avanza con la posición', (tester) async {
    final position = ValueNotifier(Duration.zero);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SyncedLyricsStrip(lyrics: lyrics, position: position)),
    ));

    // Antes de la primera línea: una nota y lo que viene.
    expect(lyric('♪'), findsOneWidget);
    expect(lyric('Primera línea'), findsOneWidget);

    position.value = const Duration(seconds: 6);
    await tester.pumpAndSettle();
    expect(lyric('Primera línea'), findsOneWidget);
    expect(lyric('♪'), findsOneWidget); // La siguiente es un interludio sin texto.

    position.value = const Duration(seconds: 16);
    await tester.pumpAndSettle();
    expect(lyric('Tercera línea'), findsOneWidget);
    expect(lyric('Primera línea'), findsNothing);
    expect(tester.getSize(find.byType(SyncedLyricsStrip)).height, SyncedLyricsStrip.height);
  });

  testWidgets('un verso largo se ve completo y la franja crece', (tester) async {
    const long = 'Esta es una línea muy larga que no cabría en dos renglones de la franja del reproductor, '
        'así que antes se cortaba con puntos suspensivos al final';
    final lyrics = parseLyrics('[00:01.00]$long\n[00:20.00]Siguiente', source: 'prueba')!;
    final position = ValueNotifier(const Duration(seconds: 2));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: SizedBox(width: 360, child: SyncedLyricsStrip(lyrics: lyrics, position: position))),
      ),
    ));
    await tester.pumpAndSettle();
    final line = tester.widget<KaraokeText>(lyric(long));
    expect(line.maxLines, isNull);
    expect(line.style.fontSize, 15.5);
    expect(tester.getSize(find.byType(SyncedLyricsStrip)).height, greaterThan(SyncedLyricsStrip.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('muestra la letra en el idioma elegido', (tester) async {
    final position = ValueNotifier(const Duration(seconds: 6));
    const translation = ['First line ES', '', 'Third line ES'];
    Future<void> show(LyricsLanguage language) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SyncedLyricsStrip(
            lyrics: lyrics,
            position: position,
            translation: translation,
            language: language,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await show(LyricsLanguage.original);
    expect(lyric('Primera línea'), findsOneWidget);
    expect(lyric('First line ES'), findsNothing);

    await show(LyricsLanguage.spanish);
    expect(tester.widget<KaraokeText>(find.byType(KaraokeText)).text, 'First line ES');
    expect(lyric('Primera línea'), findsNothing);

    await show(LyricsLanguage.both);
    expect(tester.widget<KaraokeText>(find.byType(KaraokeText)).text, 'Primera línea');
    expect(lyric('First line ES'), findsOneWidget);
  });

  test('la opción de letra en el reproductor se guarda', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = UiSettings(prefs: prefs);
    await settings.load();
    expect(settings.playerLyrics, isTrue);
    settings.setPlayerLyrics(false);
    final reloaded = UiSettings(prefs: prefs);
    await reloaded.load();
    expect(reloaded.playerLyrics, isFalse);
  });
}
