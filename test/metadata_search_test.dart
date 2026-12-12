import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/cover_image.dart';
import 'package:musicplayer/services/metadata_search.dart';

final itunesJson = {
  'results': [
    {
      'trackName': 'Clocks',
      'artistName': 'Coldplay',
      'collectionName': 'A Rush of Blood to the Head',
      'releaseDate': '2002-08-26T07:00:00Z',
      'trackNumber': 5,
      'primaryGenreName': 'Alternativa',
      'trackTimeMillis': 307879,
      'artworkUrl100': 'https://is1.example/abc/100x100bb.jpg',
    },
    {
      'trackName': 'Clocks (Live)',
      'artistName': 'Tribute Band',
      'collectionName': 'Covers',
      'trackTimeMillis': 250000,
    },
  ],
};

final mbJson = {
  'recordings': [
    {
      'title': 'Clocks',
      'length': 308000,
      'artist-credit': [
        {'name': 'Coldplay', 'joinphrase': ''},
      ],
      'tags': [
        {'name': 'pop', 'count': 1},
        {'name': 'alternative rock', 'count': 5},
      ],
      'releases': [
        {
          'title': 'Clocks (single)',
          'status': 'Official',
          'date': '2003-03-24',
          'release-group': {'id': 'rg-single', 'primary-type': 'Single'},
        },
        {
          'title': 'A Rush of Blood to the Head',
          'status': 'Official',
          'date': '2002-08-26',
          'release-group': {'id': 'rg-album', 'primary-type': 'Album'},
          'media': [
            {
              'track': [
                {'number': '5'},
              ],
            },
          ],
        },
      ],
    },
  ],
};

Song song(String title, {String artist = kUnknownArtist, Duration? duration}) =>
    Song(path: '/m/x.mp3', title: title, artist: artist, album: kUnknownAlbum, duration: duration);

Uint8List png(int w, int h) => img.encodePng(img.Image(width: w, height: h)..clear(img.ColorRgb8(200, 30, 30)));

void main() {
  group('búsqueda armada desde la canción', () {
    test('limpia el nombre de archivo y separa artista y título', () {
      final q = SearchQuery.fromSong(song('03 - Coldplay - Clocks (Official Video)'));
      expect(q.artist, 'Coldplay');
      expect(q.title, 'Clocks');
      expect(q.text, 'Coldplay Clocks');
    });

    test('no confunde números que son parte del título', () {
      expect(SearchQuery.cleanTitle('99 Luftballons'), '99 Luftballons');
      expect(SearchQuery.cleanTitle('01 Intro'), 'Intro');
      expect(SearchQuery.cleanTitle('mi_cancion [Letra]'), 'mi cancion');
      expect(SearchQuery.cleanTitle('Shadow (Childhood remix)'), 'Shadow (Childhood remix)');
    });

    test('con etiquetas usa artista y título tal cual', () {
      final q = SearchQuery.fromSong(song('Clocks', artist: 'Coldplay'));
      expect((q.artist, q.title, q.album), ('Coldplay', 'Clocks', null));
    });
  });

  group('lectura de respuestas', () {
    test('iTunes: pide la portada a 1200 px', () {
      final r = MetadataSearch.parseItunes(itunesJson);
      expect(r.first.coverUrl, 'https://is1.example/abc/1200x1200bb.jpg');
      expect(r.first.thumbUrl, 'https://is1.example/abc/200x200bb.jpg');
      expect((r.first.year, r.first.trackNumber, r.first.genre), (2002, 5, 'Alternativa'));
      expect(r[1].coverUrl, isNull);
    });

    test('MusicBrainz: prefiere el álbum oficial y la etiqueta más votada', () {
      final r = MetadataSearch.parseMusicBrainz(mbJson).single;
      expect(r.album, 'A Rush of Blood to the Head');
      expect(r.year, 2002);
      expect(r.trackNumber, 5);
      expect(r.genre, 'Alternative rock');
      expect(r.coverUrl, 'https://coverartarchive.org/release-group/rg-album/front-1200');
    });
  });

  group('puntuación', () {
    test('la versión correcta queda primero y las repetidas se juntan', () {
      final q = SearchQuery.fromSong(song('Coldplay - Clocks', duration: const Duration(seconds: 308)));
      final all = [...MetadataSearch.parseItunes(itunesJson), ...MetadataSearch.parseMusicBrainz(mbJson)];
      final ranked = MetadataSearch.rank(all, q);
      expect(ranked.length, 2); // iTunes y MusicBrainz dan la misma canción.
      expect(ranked.first.artist, 'Coldplay');
      expect(ranked.first.score, greaterThan(0.9));
      expect(ranked.last.score, lessThan(ranked.first.score));
    });

    test('similitud sin acentos ni mayúsculas', () {
      expect(MetadataSearch.similarity('Canción', 'cancion'), 1);
      expect(MetadataSearch.similarity('abc', ''), 0);
      expect(MetadataSearch.similarity('Night', 'Nacht'), lessThan(0.5));
    });
  });

  group('red', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('covers_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    MetadataSearch withServer(Future<http.Response> Function(http.Request r) handler) =>
        MetadataSearch(client: MockClient(handler), coverDir: () async => dir);

    test('si una fuente falla se usan los resultados de la otra', () async {
      final search = withServer((r) async => r.url.host == 'itunes.apple.com'
          ? http.Response(jsonEncode(itunesJson), 200)
          : http.Response('error', 503));
      final r = await search.search(SearchQuery.fromSong(song('Clocks', artist: 'Coldplay')));
      expect(r.first.source, 'iTunes');
    });

    test('MusicBrainz recibe un User-Agent sin datos personales', () async {
      String? agent;
      final search = withServer((r) async {
        if (r.url.host == 'musicbrainz.org') agent = r.headers['User-Agent'];
        return http.Response('{}', 200);
      });
      await search.search(const SearchQuery(title: 'x'));
      expect(agent, startsWith('ReproductorLocal/'));
    });

    test('si fallan las dos, lanza el error', () async {
      final search = withServer((_) async => throw const SocketException('sin red'));
      expect(search.search(const SearchQuery(title: 'x')), throwsA(isA<SocketException>()));
    });

    test('la portada se reduce, se guarda en caché privada con .nomedia y se reutiliza', () async {
      var downloads = 0;
      final search = withServer((_) async {
        downloads++;
        return http.Response.bytes(png(1600, 1200), 200);
      });
      final cover = await search.downloadCover('https://x/cover.png');
      final decoded = img.decodeJpg(cover!)!;
      expect((decoded.width, decoded.height), (kCoverSize, kCoverSize));
      expect(File('${dir.path}/.nomedia').existsSync(), isTrue);
      expect(await search.downloadCover('https://x/cover.png'), cover);
      expect(downloads, 1);
    });

    test('sin portada (404) devuelve null', () async {
      final search = withServer((_) async => http.Response('', 404));
      expect(await search.downloadCover('https://x/none'), isNull);
    });
  });

  group('preparar portada', () {
    test('recorta al centro y no agranda las pequeñas', () {
      final out = img.decodeJpg(prepareCover(png(600, 400)))!;
      expect((out.width, out.height), (400, 400));
    });

    test('un JPEG cuadrado del tamaño correcto queda igual', () {
      final jpg = img.encodeJpg(img.Image(width: 500, height: 500), quality: 80);
      expect(prepareCover(jpg), same(jpg));
    });

    test('rechaza datos que no son imagen', () {
      expect(() => prepareCover(Uint8List.fromList([1, 2, 3])), throwsFormatException);
    });
  });
}
