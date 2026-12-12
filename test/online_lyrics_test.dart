import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/animation_settings.dart';
import 'package:musicplayer/services/artwork_colors.dart';
import 'package:musicplayer/services/lyrics_service.dart';
import 'package:musicplayer/services/metadata_search.dart';
import 'package:musicplayer/services/online_lyrics.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> item(int id, String track, String artist,
        {double duration = 200, String? synced, String? plain, bool instrumental = false}) =>
    {
      'id': id,
      'trackName': track,
      'artistName': artist,
      'albumName': 'Álbum',
      'duration': duration,
      'instrumental': instrumental,
      'syncedLyrics': synced,
      'plainLyrics': plain,
    };

void main() {
  group('OnlineLyrics', () {
    test('busca por título y artista, ordena por parecido y prefiere las sincronizadas', () async {
      final requests = <Uri>[];
      final client = MockClient((req) async {
        requests.add(req.url);
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            item(1, 'Otra canción', 'Otro', plain: 'nada que ver'),
            item(2, 'Numb', 'Linkin Park', plain: 'I\'m tired of being'),
            item(3, 'Numb', 'Linkin Park', synced: '[00:22.00]I\'m tired of being', plain: 'I\'m tired of being'),
            item(4, 'Numb', 'Linkin Park', instrumental: true),
            item(5, 'Numb (Live)', 'Linkin Park', duration: 260, plain: 'otra versión'),
          ])),
          200,
        );
      });
      final results = await OnlineLyrics(client: client).search(
        const SearchQuery(title: 'Numb', artist: 'Linkin Park', duration: Duration(seconds: 200)),
      );

      expect(requests.single.host, 'lrclib.net');
      expect(requests.single.queryParameters, {'track_name': 'Numb', 'artist_name': 'Linkin Park'});
      expect(results.map((r) => r.id), [3, 2, 5, 1]); // Sin la instrumental vacía.
      expect(results.first.isSynced, isTrue);
      expect(results.first.text, startsWith('[00:22.00]'));
      expect(results.first.preview, 'I\'m tired of being');
    });

    test('sin resultados con el artista, prueba con texto libre', () async {
      final requests = <Map<String, String>>[];
      final client = MockClient((req) async {
        requests.add(req.url.queryParameters);
        final body = req.url.queryParameters.containsKey('q') ? [item(1, 'Canción', 'Banda', plain: 'hola')] : [];
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      });
      final results =
          await OnlineLyrics(client: client).search(const SearchQuery(title: 'Canción', artist: 'La Banda'));
      expect(requests.length, 2);
      expect(requests.last, {'q': 'La Banda Canción'});
      expect(results.single.title, 'Canción');
    });

    test('un error del servidor se informa', () async {
      final client = MockClient((_) async => http.Response('caído', 503));
      expect(OnlineLyrics(client: client).search(const SearchQuery(title: 'x')), throwsA(isA<http.ClientException>()));
    });
  });

  group('letras importadas', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('lyrics_test');
      LyricsService.importDir = () async => Directory('${dir.path}/imported');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('la importada tiene prioridad, se puede quitar y no toca la carpeta de la canción', () async {
      final song = File('${dir.path}/music/cancion.mp3')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0, 1, 2]);
      File('${dir.path}/music/cancion.lrc').writeAsStringSync('[00:01.00]Del archivo');

      expect((await LyricsService.load(song.path))!.lines.single.text, 'Del archivo');

      await LyricsService.saveImported(song.path, '[00:02.00]De internet');
      final imported = (await LyricsService.load(song.path))!;
      expect(imported.lines.single.text, 'De internet');
      expect(imported.source, OnlineLyrics.source);
      expect(Directory('${dir.path}/music').listSync().length, 2); // Solo la canción y su .lrc.

      await LyricsService.removeImported(song.path);
      expect((await LyricsService.load(song.path))!.lines.single.text, 'Del archivo');
    });
  });

  group('AnimationSettings', () {
    test('se guardan y el general apaga todas sin olvidar la elección', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = AnimationSettings(prefs: prefs);
      await settings.load();
      expect(settings.allows(AnimationKind.background), isTrue);

      settings.setKind(AnimationKind.background, false);
      expect(settings.allows(AnimationKind.background), isFalse);
      expect(settings.duration(AnimationKind.background, const Duration(seconds: 1)), Duration.zero);
      expect(settings.allows(AnimationKind.lyrics), isTrue);

      settings.setEnabled(false);
      expect(AnimationKind.values.any(settings.allows), isFalse);
      expect(settings.chosen(AnimationKind.lyrics), isTrue);

      final reloaded = AnimationSettings(prefs: prefs);
      await reloaded.load();
      expect(reloaded.enabled, isFalse);
      expect(reloaded.chosen(AnimationKind.background), isFalse);
      expect(reloaded.chosen(AnimationKind.lyrics), isTrue);
    });
  });

  group('paleta del fondo animado', () {
    Uint8List pixels(Map<Color, int> counts) => Uint8List.fromList([
          for (final e in counts.entries)
            for (var i = 0; i < e.value; i++) ...[
              (e.key.r * 255).round(),
              (e.key.g * 255).round(),
              (e.key.b * 255).round(),
              255,
            ],
        ]);

    test('toma varios colores, el dominante primero', () {
      final p = pickPalette(pixels({const Color(0xff1e5bd8): 60, const Color(0xffd8341e): 30, Colors.grey: 10}));
      expect(p.length, greaterThanOrEqualTo(2));
      expect(HSLColor.fromColor(p.first).hue, inInclusiveRange(200, 240));
      expect(HSLColor.fromColor(p[1]).hue, anyOf(lessThan(20), greaterThan(340)));
    });

    test('una portada de un solo color se completa con variaciones', () {
      final p = pickPalette(pixels({const Color(0xff22aa44): 100}));
      expect(p.length, 3);
      expect(p.toSet().length, 3);
    });

    test('imagen vacía: sin colores', () => expect(pickPalette(Uint8List(0)), isEmpty));
  });

  test('la búsqueda de letras usa los datos limpios de la canción', () {
    const song = Song(
      path: '/m/01 - Linkin Park - Numb (Official Video).mp3',
      title: '01 - Linkin Park - Numb (Official Video)',
      artist: kUnknownArtist,
      album: kUnknownAlbum,
    );
    final q = SearchQuery.fromSong(song);
    expect(q.title, 'Numb');
    expect(q.artist, 'Linkin Park');
  });
}
