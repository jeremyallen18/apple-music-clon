import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/main.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/screens/home_screen.dart';
import 'package:musicplayer/services/home_picks.dart';
import 'package:musicplayer/services/ui_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Song song(String title, {String artist = 'A', String album = 'Uno', int added = 0}) =>
    Song(path: '/m/$title.mp3', title: title, artist: artist, album: album, addedMs: added);

void main() {
  test('saluda según la hora', () {
    expect(greetingFor(DateTime(2026, 1, 1, 4, 59)), 'Buenas noches');
    expect(greetingFor(DateTime(2026, 1, 1, 5)), 'Buenos días');
    expect(greetingFor(DateTime(2026, 1, 1, 11, 59)), 'Buenos días');
    expect(greetingFor(DateTime(2026, 1, 1, 12)), 'Buenas tardes');
    expect(greetingFor(DateTime(2026, 1, 1, 19, 59)), 'Buenas tardes');
    expect(greetingFor(DateTime(2026, 1, 1, 20)), 'Buenas noches');
  });

  group('HomePicks', () {
    final library = [
      song('a1', artist: 'Ana', album: 'Sol', added: 1),
      song('a2', artist: 'Ana', album: 'Sol', added: 2),
      song('b1', artist: 'Beto', album: 'Luna', added: 5),
      song('c1', artist: 'Caro', album: 'Mar', added: 9),
      song('sin', artist: kUnknownArtist, album: kUnknownAlbum, added: 10),
    ];

    test('con historial: ordena por reproducciones y la más reciente primero', () {
      final plays = {'/m/a1.mp3': 2, '/m/a2.mp3': 1, '/m/b1.mp3': 5};
      final last = {
        '/m/a1.mp3': DateTime(2026, 1, 3),
        '/m/a2.mp3': DateTime(2026, 1, 1),
        '/m/b1.mp3': DateTime(2026, 1, 2),
      };
      final picks = HomePicks.build(library, plays: (p) => plays[p] ?? 0, lastPlayed: (p) => last[p]);

      expect(picks.hasHistory, isTrue);
      expect(picks.recent.map((s) => s.title), ['a1', 'b1', 'a2']);
      expect(picks.topSongs.map((s) => s.title), ['b1', 'a1', 'a2']);
      expect(picks.topAlbums.map((a) => a.title), ['Luna', 'Sol']); // Mar sin reproducciones.
      expect(picks.topArtists.map((a) => a.name), ['Beto', 'Ana']);
    });

    test('sin historial: novedades y artistas con más canciones, sin desconocidos', () {
      final picks = HomePicks.build(library, plays: (_) => 0, lastPlayed: (_) => null);

      expect(picks.hasHistory, isFalse);
      expect(picks.recent, isEmpty);
      expect(picks.topSongs.first.title, 'sin');
      expect(picks.topAlbums.map((a) => a.title), ['Mar', 'Luna', 'Sol']);
      expect(picks.topArtists.first.name, 'Ana');
      expect(picks.topArtists.map((a) => a.name), isNot(contains(kUnknownArtist)));
    });
  });

  test('el tema y el nombre se guardan', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = UiSettings(prefs: prefs);
    await settings.load();
    expect(settings.themeMode, ThemeMode.system);
    settings.setThemeMode(ThemeMode.light);
    settings.setName('  Ana  ');

    final reloaded = UiSettings(prefs: prefs);
    await reloaded.load();
    expect(reloaded.themeMode, ThemeMode.light);
    expect(reloaded.name, 'Ana');
  });

  for (final theme in [kLightTheme, kDarkTheme]) {
    testWidgets('Inicio sin música se dibuja en tema ${theme.brightness.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: theme, home: HomeScreen(onOpenLibrary: () {})));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(RegExp(r'^Buen')), findsOneWidget);
      expect(find.text('Ir a la biblioteca'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
