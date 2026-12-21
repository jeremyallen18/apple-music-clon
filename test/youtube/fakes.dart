import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:musicplayer/models/music_artist.dart';
import 'package:musicplayer/models/music_playlist.dart';
import 'package:musicplayer/models/music_track.dart';
import 'package:musicplayer/models/youtube_user.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/authentication/auth_service.dart';
import 'package:musicplayer/services/authentication/google_auth_gateway.dart';
import 'package:musicplayer/services/youtube_music/youtube_music_service.dart';

const testUser = YouTubeUser(id: '111', email: 'ana@example.com', displayName: 'Ana Pérez');
const otherUser = YouTubeUser(id: '222', email: 'luis@example.com', displayName: 'Luis');

MusicTrack track(String id,
        {String? title, TrackAvailability availability = TrackAvailability.available, String? item}) =>
    MusicTrack(
      videoId: id,
      title: title ?? 'Canción $id',
      artists: const ['Artista'],
      duration: const Duration(minutes: 3),
      availability: availability,
      playlistItemId: item,
    );

/// Id de video válido (11 caracteres) a partir de un número.
String vid(int n) => 'video${n.toString().padLeft(6, '0')}';

MusicPlaylist playlist(String id, {String? title, int? count}) =>
    MusicPlaylist(playlistId: id, title: title ?? 'Lista $id', trackCount: count, owner: 'Ana');

MusicArtist artist(String id, {String? name}) => MusicArtist(channelId: id, name: name ?? 'Canal $id');

/// Tokens de mentira: cuenta cuántos se pidieron y cuáles se descartaron.
class FakeTokens implements AccessTokenProvider {
  FakeTokens([this.tokens = const ['t1', 't2', 't3']]);

  final List<String> tokens;
  int issued = 0;
  final invalidated = <String>[];
  AppError? failWith;

  @override
  Future<String> accessToken() async {
    if (failWith != null) throw failWith!;
    return tokens[issued++ % tokens.length];
  }

  @override
  Future<void> invalidate(String token) async => invalidated.add(token);
}

/// Inicio de sesión de Google de mentira, configurable por prueba.
class FakeGateway implements GoogleAuthGateway {
  AppError? initError;
  YouTubeUser? restored;
  Object? restoreError;
  YouTubeUser signInUser = testUser;
  Object? signInError;

  /// Tokens que se entregan, en orden; null significa "haría falta pedir permiso".
  List<String?> silentTokens = ['silencioso'];
  String? interactiveToken = 'interactivo';
  Object? tokenError;
  int silentCalls = 0;
  final invalidated = <String>[];
  bool signedOut = false;
  bool disconnected = false;

  @override
  Future<void> initialize() async {
    if (initError != null) throw initError!;
  }

  @override
  Future<YouTubeUser?> restore() async {
    if (restoreError != null) throw restoreError!;
    return restored;
  }

  @override
  Future<YouTubeUser> signIn() async {
    if (signInError != null) throw signInError!;
    return signInUser;
  }

  @override
  Future<String?> accessToken({required bool interactive}) async {
    if (tokenError != null) throw tokenError!;
    if (interactive) return interactiveToken;
    final i = silentCalls++;
    return i < silentTokens.length ? silentTokens[i] : silentTokens.last;
  }

  @override
  Future<void> invalidateToken(String token) async => invalidated.add(token);

  @override
  Future<void> signOut() async => signedOut = true;

  @override
  Future<void> disconnect() async => disconnected = true;
}

/// YouTube de mentira para la sincronización y la interfaz.
class FakeMusicService implements YouTubeMusicService {
  OwnChannel? ownChannelValue = const OwnChannel(channelId: 'UCana', title: 'Ana', likesPlaylistId: 'LL');
  List<MusicPlaylist> playlists = [playlist('PL1', count: 2), playlist('PL2', count: 1)];
  List<MusicArtist> subs = [artist('UC1'), artist('UC2')];
  Map<String, List<MusicTrack>> tracks = {
    'LL': [track(vid(1)), track(vid(2))],
    'PL1': [track(vid(3), item: 'i1'), track(vid(4), item: 'i2')],
    'PL2': [track(vid(5), item: 'i3')],
  };
  SearchResults results = SearchResults(tracks: [track(vid(9), title: 'Encontrada')]);

  Object? channelError;
  Object? playlistsError;
  Object? subsError;
  Object? tracksError;
  int searches = 0;

  @override
  Future<OwnChannel?> ownChannel() async {
    if (channelError != null) throw channelError!;
    return ownChannelValue;
  }

  @override
  Future<List<MusicPlaylist>> ownPlaylists() async {
    if (playlistsError != null) throw playlistsError!;
    return playlists;
  }

  @override
  Future<List<MusicTrack>> playlistTracks(String playlistId, {int maxItems = 5000}) async {
    if (tracksError != null) throw tracksError!;
    return tracks[playlistId] ?? const [];
  }

  @override
  Future<List<MusicArtist>> subscriptions() async {
    if (subsError != null) throw subsError!;
    return subs;
  }

  @override
  Future<MusicArtist> channel(String channelId) async => artist(channelId).withUploads('UU$channelId');

  @override
  Future<List<MusicPlaylist>> channelPlaylists(String channelId) async => [playlist('PLc$channelId')];

  @override
  Future<SearchResults> search(String query, SearchCategory category) async {
    searches++;
    return results;
  }
}

extension on MusicArtist {
  MusicArtist withUploads(String id) =>
      MusicArtist(channelId: channelId, name: name, thumbnails: thumbnails, uploadsPlaylistId: id);
}

/// Respuesta JSON de la API de mentira.
http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

/// Error de la API con su motivo, como los manda YouTube.
http.Response apiError(int status, String reason) => json({
      'error': {
        'code': status,
        'errors': [
          {'reason': reason}
        ],
      }
    }, status);
