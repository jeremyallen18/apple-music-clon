import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/youtube_music/youtube_data_client.dart';

import 'fakes.dart';

void main() {
  group('YouTubeDataClient', () {
    test('envía el token como Bearer y lee el JSON', () async {
      late http.Request seen;
      final client = YouTubeDataClient(FakeTokens(), httpClient: MockClient((req) async {
        seen = req;
        return json({'items': []});
      }));
      final body = await client.get('channels', {'mine': 'true'});
      expect(body['items'], isEmpty);
      expect(seen.headers['Authorization'], 'Bearer t1');
      expect(seen.url.host, 'www.googleapis.com');
      expect(seen.url.path, '/youtube/v3/channels');
      expect(seen.url.queryParameters['mine'], 'true');
    });

    test('recorre todas las páginas', () async {
      final tokens = <String?>[];
      final client = YouTubeDataClient(FakeTokens(), httpClient: MockClient((req) async {
        final page = req.url.queryParameters['pageToken'];
        tokens.add(page);
        expect(req.url.queryParameters['maxResults'], '50');
        return switch (page) {
          null => json({
              'items': [
                {'id': 'a'},
                {'id': 'b'}
              ],
              'nextPageToken': 'p2'
            }),
          'p2' => json({
              'items': [
                {'id': 'c'}
              ]
            }),
          _ => json({}, 500),
        };
      }));
      final items = await client.getAll('playlists', {'mine': 'true'});
      expect(items.map((i) => i['id']), ['a', 'b', 'c']);
      expect(tokens, [null, 'p2']);
    });

    test('si falla una página, falla todo (no devuelve una lista a medias)', () async {
      final client = YouTubeDataClient(FakeTokens(), httpClient: MockClient((req) async {
        return req.url.queryParameters['pageToken'] == null
            ? json({
                'items': [
                  {'id': 'a'}
                ],
                'nextPageToken': 'p2'
              })
            : json({}, 503);
      }));
      expect(
        client.getAll('playlists', {}),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.server)),
      );
    });

    test('con 401 descarta el token y reintenta con uno nuevo', () async {
      final tokens = FakeTokens();
      var calls = 0;
      final client = YouTubeDataClient(tokens, httpClient: MockClient((req) async {
        calls++;
        return req.headers['Authorization'] == 'Bearer t1' ? json({}, 401) : json({'ok': true});
      }));
      final body = await client.get('channels', {});
      expect(body['ok'], true);
      expect(calls, 2);
      expect(tokens.invalidated, ['t1']);
    });

    test('si el token nuevo también es rechazado, la sesión expira', () async {
      var expired = false;
      final client = YouTubeDataClient(
        FakeTokens(),
        httpClient: MockClient((_) async => json({}, 401)),
        onSessionRejected: () async => expired = true,
      );
      await expectLater(
        client.get('channels', {}),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.sessionExpired)),
      );
      expect(expired, isTrue);
    });

    test('traduce los errores de la API', () async {
      Future<AppErrorKind> kindFor(http.Response r) async {
        final client = YouTubeDataClient(FakeTokens(), httpClient: MockClient((_) async => r));
        try {
          await client.get('search', {});
        } on AppError catch (e) {
          return e.kind;
        }
        fail('Debía fallar');
      }

      expect(await kindFor(apiError(403, 'quotaExceeded')), AppErrorKind.quotaExceeded);
      expect(await kindFor(apiError(403, 'insufficientPermissions')), AppErrorKind.missingPermissions);
      expect(await kindFor(apiError(404, 'playlistNotFound')), AppErrorKind.notFound);
      expect(await kindFor(json({}, 500)), AppErrorKind.server);
    });

    test('sin conexión da un error de red', () async {
      final client = YouTubeDataClient(
        FakeTokens(),
        httpClient: MockClient((_) async => throw const SocketException('sin red')),
      );
      expect(
        client.get('channels', {}),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.network)),
      );
    });

    test('si no hay sesión no se hace la consulta', () async {
      var calls = 0;
      final tokens = FakeTokens()..failWith = const AppError(AppErrorKind.sessionExpired);
      final client = YouTubeDataClient(tokens, httpClient: MockClient((_) async {
        calls++;
        return json({});
      }));
      await expectLater(client.get('channels', {}), throwsA(isA<AppError>()));
      expect(calls, 0);
    });
  });

  group('AppError', () {
    test('los mensajes están en español y no exponen detalles', () {
      for (final kind in AppErrorKind.values) {
        final error = AppError(kind, detail: 'token secreto 123');
        expect(error.message, isNotEmpty);
        expect(error.message, isNot(contains('secreto')));
        expect(error.message, isNot(contains('Error')));
      }
      expect(const AppError(AppErrorKind.sessionExpired).message, 'Tu sesión ha expirado. Inicia sesión nuevamente.');
      expect(const AppError(AppErrorKind.libraryUnavailable).message, 'No se pudo cargar tu biblioteca.');
      expect(
        const AppError(AppErrorKind.videoUnavailable).message,
        'Esta canción no está disponible para reproducirse.',
      );
    });

    test('convierte las excepciones de red', () {
      expect(AppError.from(const SocketException('x')).kind, AppErrorKind.network);
      expect(AppError.from(http.ClientException('x')).kind, AppErrorKind.network);
      expect(AppError.from(StateError('x')).kind, AppErrorKind.unknown);
    });
  });
}
