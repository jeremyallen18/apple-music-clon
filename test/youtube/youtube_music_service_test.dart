import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicplayer/models/music_playlist.dart';
import 'package:musicplayer/models/music_track.dart';
import 'package:musicplayer/services/youtube_music/youtube_data_client.dart';
import 'package:musicplayer/services/youtube_music/youtube_music_service.dart';

import 'fakes.dart';

Map<String, Object?> thumbs(String base) => {
      'default': {'url': '$base/default.jpg'},
      'medium': {'url': '$base/mq.jpg'},
      'high': {'url': '$base/hq.jpg'},
    };

/// Servicio sobre un servidor de mentira que responde según el recurso.
YouTubeDataMusicService service(Map<String, http.Response Function(Uri)> routes, {List<Uri>? log}) {
  final client = YouTubeDataClient(FakeTokens(), httpClient: MockClient((req) async {
    log?.add(req.url);
    final resource = req.url.pathSegments.last;
    final route = routes[resource];
    if (route == null) return json({}, 404);
    return route(req.url);
  }));
  return YouTubeDataMusicService(client);
}

void main() {
  test('parseIsoDuration', () {
    expect(parseIsoDuration('PT3M25S'), const Duration(minutes: 3, seconds: 25));
    expect(parseIsoDuration('PT1H2M'), const Duration(hours: 1, minutes: 2));
    expect(parseIsoDuration('P1DT2H'), const Duration(days: 1, hours: 2));
    expect(parseIsoDuration('PT45S'), const Duration(seconds: 45));
    expect(parseIsoDuration('P0D'), isNull);
    expect(parseIsoDuration('3:25'), isNull);
    expect(parseIsoDuration(null), isNull);
  });

  test('artistName quita " - Topic"', () {
    expect(YouTubeDataMusicService.artistName('Bad Bunny - Topic'), 'Bad Bunny');
    expect(YouTubeDataMusicService.artistName('Rosalía'), 'Rosalía');
  });

  test('canal propio con su lista de "Me gusta"', () async {
    final s = service({
      'channels': (_) => json({
            'items': [
              {
                'id': 'UCana',
                'snippet': {'title': 'Ana', 'thumbnails': thumbs('https://i/ana')},
                'contentDetails': {
                  'relatedPlaylists': {'likes': 'LL', 'uploads': 'UUana'}
                },
              }
            ]
          }),
    });
    final channel = await s.ownChannel();
    expect(channel!.channelId, 'UCana');
    expect(channel.likesPlaylistId, 'LL');
    expect(channel.thumbnails.large, 'https://i/ana/hq.jpg');
  });

  test('una cuenta sin canal no tiene canal ni listas', () async {
    final s = service({
      'channels': (_) => json({'items': []}),
      'playlists': (_) => apiError(404, 'channelNotFound'),
    });
    expect(await s.ownChannel(), isNull);
    expect(await s.ownPlaylists(), isEmpty);
  });

  test('listas propias con cantidad, dueño y privacidad', () async {
    final s = service({
      'playlists': (_) => json({
            'items': [
              {
                'id': 'PL1',
                'snippet': {'title': 'Para correr', 'channelTitle': 'Ana', 'thumbnails': thumbs('https://i/pl1')},
                'contentDetails': {'itemCount': 12},
                'status': {'privacyStatus': 'private'},
              },
              {
                'id': 'PL2',
                'snippet': {'title': 'Fiesta'},
                'contentDetails': {'itemCount': 3},
                'status': {'privacyStatus': 'public'},
              },
            ]
          }),
    });
    final lists = await s.ownPlaylists();
    expect(lists.map((p) => p.title), ['Para correr', 'Fiesta']);
    expect(lists.first.trackCount, 12);
    expect(lists.first.owner, 'Ana');
    expect(lists.first.isPrivate, isTrue);
    expect(lists.last.isPrivate, isFalse);
    expect(lists.first.kind, PlaylistKind.owned);
  });

  test('canciones de una lista con duración y disponibilidad', () async {
    final log = <Uri>[];
    final s = service({
      'playlistItems': (_) => json({
            'items': [
              {
                'id': 'item1',
                'snippet': {
                  'title': 'Tití Me Preguntó',
                  'videoOwnerChannelTitle': 'Bad Bunny - Topic',
                  'videoOwnerChannelId': 'UCbb',
                  'publishedAt': '2026-03-01T10:00:00Z',
                  'thumbnails': thumbs('https://i/v1'),
                },
                'contentDetails': {'videoId': 'aaaaaaaaaaa'},
                'status': {'privacyStatus': 'public'},
              },
              {
                'id': 'item2',
                'snippet': {'title': 'Deleted video'},
                'contentDetails': {'videoId': 'bbbbbbbbbbb'},
                'status': {'privacyStatus': 'privacyStatusUnspecified'},
              },
              {
                'id': 'item3',
                'snippet': {'title': 'Sin permiso', 'videoOwnerChannelTitle': 'Sello'},
                'contentDetails': {'videoId': 'ccccccccccc'},
                'status': {'privacyStatus': 'public'},
              },
            ]
          }),
      'videos': (uri) {
        // Solo se consultan los videos que pueden existir.
        expect(uri.queryParameters['id'], 'aaaaaaaaaaa,ccccccccccc');
        return json({
          'items': [
            {
              'id': 'aaaaaaaaaaa',
              'contentDetails': {'duration': 'PT4M3S'},
              'status': {'privacyStatus': 'public', 'uploadStatus': 'processed', 'embeddable': true},
            },
            {
              'id': 'ccccccccccc',
              'contentDetails': {'duration': 'PT2M'},
              'status': {'privacyStatus': 'public', 'uploadStatus': 'processed', 'embeddable': false},
            },
          ]
        });
      },
    }, log: log);
    final tracks = await s.playlistTracks('PL1');
    expect(tracks, hasLength(3));
    final first = tracks[0];
    expect(first.videoId, 'aaaaaaaaaaa');
    expect(first.artists, ['Bad Bunny']);
    expect(first.duration, const Duration(minutes: 4, seconds: 3));
    expect(first.album, isNull, reason: 'La API no da el álbum: no se inventa');
    expect(first.addedAt, DateTime.utc(2026, 3, 1, 10));
    expect(first.playlistItemId, 'item1');
    expect(first.isPlayable, isTrue);
    expect(tracks[1].availability, TrackAvailability.unavailable);
    expect(tracks[2].availability, TrackAvailability.notEmbeddable);
    expect(log.where((u) => u.path.endsWith('/videos')), hasLength(1));
  });

  test('un video que ya no devuelve la API queda no disponible', () async {
    final s = service({
      'playlistItems': (_) => json({
            'items': [
              {
                'id': 'i',
                'snippet': {'title': 'X', 'videoOwnerChannelTitle': 'Y'},
                'contentDetails': {'videoId': 'aaaaaaaaaaa'},
                'status': {'privacyStatus': 'public'},
              }
            ]
          }),
      'videos': (_) => json({'items': []}),
    });
    final tracks = await s.playlistTracks('PL');
    expect(tracks.single.availability, TrackAvailability.unavailable);
  });

  test('si falla la consulta de duraciones, se devuelven las canciones sin ese dato', () async {
    final s = service({
      'playlistItems': (_) => json({
            'items': [
              {
                'id': 'i',
                'snippet': {'title': 'X', 'videoOwnerChannelTitle': 'Y'},
                'contentDetails': {'videoId': 'aaaaaaaaaaa'},
                'status': {'privacyStatus': 'public'},
              }
            ]
          }),
      'videos': (_) => json({}, 500),
    });
    final tracks = await s.playlistTracks('PL');
    expect(tracks.single.duration, isNull);
    expect(tracks.single.isPlayable, isTrue);
  });

  test('suscripciones', () async {
    final s = service({
      'subscriptions': (uri) {
        expect(uri.queryParameters['mine'], 'true');
        return json({
          'items': [
            {
              'snippet': {
                'title': 'Rosalía',
                'resourceId': {'channelId': 'UCr'},
                'thumbnails': thumbs('https://i/r'),
              }
            },
            {
              'snippet': {'title': 'Roto'}
            },
          ]
        });
      },
    });
    final subs = await s.subscriptions();
    expect(subs.single.channelId, 'UCr');
    expect(subs.single.name, 'Rosalía');
  });

  test('búsqueda de canciones solo en la categoría Música, con títulos sin entidades HTML', () async {
    final s = service({
      'search': (uri) {
        expect(uri.queryParameters['type'], 'video');
        expect(uri.queryParameters['videoCategoryId'], '10');
        expect(uri.queryParameters['q'], 'rosalía');
        return json({
          'items': [
            {
              'id': {'videoId': 'aaaaaaaaaaa'},
              'snippet': {'title': 'Despechá &amp; m&#39;ás', 'channelTitle': 'Rosalía - Topic'},
            }
          ]
        });
      },
      'videos': (_) => json({
            'items': [
              {
                'id': 'aaaaaaaaaaa',
                'contentDetails': {'duration': 'PT2M37S'},
                'status': {'privacyStatus': 'public', 'embeddable': true},
              }
            ]
          }),
    });
    final results = await s.search('  rosalía ', SearchCategory.songs);
    expect(results.tracks.single.title, "Despechá & m'ás");
    expect(results.tracks.single.artists, ['Rosalía']);
    expect(results.tracks.single.duration, const Duration(minutes: 2, seconds: 37));
  });

  test('búsqueda de listas y artistas', () async {
    final s = service({
      'search': (uri) => json({
            'items': [
              if (uri.queryParameters['type'] == 'playlist')
                {
                  'id': {'playlistId': 'PLx'},
                  'snippet': {'title': 'Éxitos', 'channelTitle': 'Sello'},
                },
              if (uri.queryParameters['type'] == 'channel')
                {
                  'id': {'channelId': 'UCx'},
                  'snippet': {'title': 'Canal X'},
                },
            ]
          }),
    });
    final lists = await s.search('x', SearchCategory.playlists);
    expect(lists.playlists.single.playlistId, 'PLx');
    expect(lists.playlists.single.kind, PlaylistKind.external);
    final artists = await s.search('x', SearchCategory.artists);
    expect(artists.artists.single.channelId, 'UCx');
  });

  test('una búsqueda vacía no consulta a YouTube', () async {
    final log = <Uri>[];
    final s = service({}, log: log);
    expect((await s.search('   ', SearchCategory.songs)).isEmpty, isTrue);
    expect(log, isEmpty);
  });

  test('perfil de un canal con suscriptores y lista de subidas', () async {
    final s = service({
      'channels': (_) => json({
            'items': [
              {
                'id': 'UCx',
                'snippet': {'title': 'Canal X - Topic'},
                'statistics': {'subscriberCount': '1200000', 'hiddenSubscriberCount': false},
                'contentDetails': {
                  'relatedPlaylists': {'uploads': 'UUx'}
                },
              }
            ]
          }),
    });
    final channel = await s.channel('UCx');
    expect(channel.name, 'Canal X');
    expect(channel.subscriberCount, 1200000);
    expect(channel.uploadsPlaylistId, 'UUx');
  });

  test('isValidVideoId', () {
    expect(isValidVideoId('dQw4w9WgXcQ'), isTrue);
    expect(isValidVideoId('corto'), isFalse);
    expect(isValidVideoId('con espacio1'), isFalse);
    expect(isValidVideoId('https://youtu.be/x'), isFalse);
  });
}
