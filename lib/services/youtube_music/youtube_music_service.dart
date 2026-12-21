import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../models/thumbnails.dart';
import '../app_error.dart';
import 'youtube_data_client.dart';

/// Canal del usuario con sesión iniciada.
class OwnChannel {
  const OwnChannel(
      {required this.channelId, required this.title, this.thumbnails = Thumbnails.empty, this.likesPlaylistId});

  final String channelId;
  final String title;
  final Thumbnails thumbnails;

  /// Lista de videos con "Me gusta". Null si la cuenta no la expone.
  final String? likesPlaylistId;

  Map<String, Object?> toJson() => {
        'id': channelId,
        't': title,
        if (!thumbnails.isEmpty) 'th': thumbnails.toJson(),
        if (likesPlaylistId != null) 'likes': likesPlaylistId,
      };

  factory OwnChannel.fromJson(Map<String, dynamic> j) => OwnChannel(
        channelId: j['id'] as String,
        title: j['t'] as String,
        thumbnails: Thumbnails.fromJson(j['th']),
        likesPlaylistId: j['likes'] as String?,
      );
}

/// Categorías de búsqueda que la API oficial permite separar.
/// (No hay álbumes: la YouTube Data API no los ofrece.)
enum SearchCategory { songs, playlists, artists }

/// Resultados de una búsqueda: solo se llena la lista de la categoría pedida.
class SearchResults {
  const SearchResults({this.tracks = const [], this.playlists = const [], this.artists = const []});

  final List<MusicTrack> tracks;
  final List<MusicPlaylist> playlists;
  final List<MusicArtist> artists;

  bool get isEmpty => tracks.isEmpty && playlists.isEmpty && artists.isEmpty;
}

/// Lo que la app pide a YouTube, ya convertido a los modelos de la app.
abstract class YouTubeMusicService {
  /// Canal propio. Null si la cuenta no tiene canal de YouTube.
  Future<OwnChannel?> ownChannel();
  Future<List<MusicPlaylist>> ownPlaylists();
  Future<List<MusicTrack>> playlistTracks(String playlistId, {int maxItems});
  Future<List<MusicArtist>> subscriptions();
  Future<MusicArtist> channel(String channelId);
  Future<List<MusicPlaylist>> channelPlaylists(String channelId);
  Future<SearchResults> search(String query, SearchCategory category);
}

/// [YouTubeMusicService] sobre la YouTube Data API v3.
///
/// Costo de cuota (10 000 unidades diarias por proyecto): cada página de
/// listas, canciones o suscripciones cuesta 1 unidad; cada búsqueda, 100.
class YouTubeDataMusicService implements YouTubeMusicService {
  YouTubeDataMusicService(this._client);

  final YouTubeDataClient _client;

  /// Categoría "Música" de YouTube: la búsqueda de canciones se limita a ella.
  static const musicCategoryId = '10';

  @override
  Future<OwnChannel?> ownChannel() async {
    final json = await _client.get('channels', {'part': 'snippet,contentDetails', 'mine': 'true'});
    final items = json['items'] as List? ?? const [];
    if (items.isEmpty) return null;
    final item = items.first as Map<String, dynamic>;
    final snippet = item['snippet'] as Map? ?? const {};
    final related = (item['contentDetails'] as Map?)?['relatedPlaylists'] as Map?;
    final likes = related?['likes'] as String?;
    return OwnChannel(
      channelId: item['id'] as String,
      title: snippet['title'] as String? ?? '',
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      likesPlaylistId: (likes == null || likes.isEmpty) ? null : likes,
    );
  }

  @override
  Future<List<MusicPlaylist>> ownPlaylists() async {
    try {
      final items = await _client.getAll('playlists', {'part': 'snippet,contentDetails,status', 'mine': 'true'});
      return [for (final item in items) parsePlaylist(item, PlaylistKind.owned)];
    } on AppError catch (e) {
      // Una cuenta sin canal de YouTube no tiene listas propias.
      if (e.kind == AppErrorKind.notFound) return const [];
      rethrow;
    }
  }

  @override
  Future<List<MusicTrack>> playlistTracks(String playlistId, {int maxItems = 5000}) async {
    final items = await _client.getAll(
      'playlistItems',
      {'part': 'snippet,contentDetails,status', 'playlistId': playlistId},
      maxItems: maxItems,
    );
    final tracks = items.map(parsePlaylistItem).nonNulls.toList();
    return _withVideoDetails(tracks);
  }

  @override
  Future<List<MusicArtist>> subscriptions() async {
    try {
      final items = await _client.getAll('subscriptions', {'part': 'snippet', 'mine': 'true', 'order': 'alphabetical'});
      return items.map(parseSubscription).nonNulls.toList();
    } on AppError catch (e) {
      if (e.kind == AppErrorKind.notFound) return const [];
      rethrow;
    }
  }

  @override
  Future<MusicArtist> channel(String channelId) async {
    final json = await _client.get('channels', {'part': 'snippet,contentDetails,statistics', 'id': channelId});
    final items = json['items'] as List? ?? const [];
    if (items.isEmpty) throw const AppError(AppErrorKind.notFound, detail: 'canal');
    return parseChannel(items.first as Map<String, dynamic>);
  }

  @override
  Future<List<MusicPlaylist>> channelPlaylists(String channelId) async {
    final json = await _client.get('playlists', {
      'part': 'snippet,contentDetails',
      'channelId': channelId,
      'maxResults': '25',
    });
    return [
      for (final item in json['items'] as List? ?? const [])
        parsePlaylist(item as Map<String, dynamic>, PlaylistKind.external),
    ];
  }

  @override
  Future<SearchResults> search(String query, SearchCategory category) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchResults();
    final json = await _client.get('search', {
      'part': 'snippet',
      'q': q,
      'maxResults': '25',
      'safeSearch': 'none',
      ...switch (category) {
        SearchCategory.songs => {'type': 'video', 'videoCategoryId': musicCategoryId, 'videoEmbeddable': 'true'},
        SearchCategory.playlists => {'type': 'playlist'},
        SearchCategory.artists => {'type': 'channel'},
      },
    });
    final items = [for (final i in json['items'] as List? ?? const []) i as Map<String, dynamic>];
    return switch (category) {
      SearchCategory.songs =>
        SearchResults(tracks: await _withVideoDetails(items.map(parseSearchVideo).nonNulls.toList())),
      SearchCategory.playlists => SearchResults(playlists: items.map(parseSearchPlaylist).nonNulls.toList()),
      SearchCategory.artists => SearchResults(artists: items.map(parseSearchChannel).nonNulls.toList()),
    };
  }

  /// Completa duración y disponibilidad con `videos.list` (50 videos por consulta).
  /// Si esta consulta falla, se devuelven las canciones sin esos datos.
  Future<List<MusicTrack>> _withVideoDetails(List<MusicTrack> tracks) async {
    final ids = {
      for (final t in tracks)
        if (t.availability != TrackAvailability.unavailable && isValidVideoId(t.videoId)) t.videoId,
    }.toList();
    if (ids.isEmpty) return tracks;
    final details = <String, Map<String, dynamic>>{};
    try {
      for (var i = 0; i < ids.length; i += YouTubeDataClient.maxPageSize) {
        final chunk = ids.sublist(i, (i + YouTubeDataClient.maxPageSize).clamp(0, ids.length));
        final json = await _client.get('videos', {'part': 'contentDetails,status', 'id': chunk.join(',')});
        for (final item in json['items'] as List? ?? const []) {
          final map = item as Map<String, dynamic>;
          details[map['id'] as String] = map;
        }
      }
    } on AppError catch (e) {
      if (e.requiresSignIn) rethrow;
      return tracks;
    }
    return [
      for (final t in tracks)
        if (t.availability == TrackAvailability.unavailable) t else _applyDetails(t, details[t.videoId]),
    ];
  }

  static MusicTrack _applyDetails(MusicTrack track, Map<String, dynamic>? video) {
    // Sin datos del video: YouTube ya no lo entrega (eliminado o privado).
    if (video == null) return track.copyWith(availability: TrackAvailability.unavailable);
    final status = video['status'] as Map? ?? const {};
    final content = video['contentDetails'] as Map? ?? const {};
    final privacy = status['privacyStatus'] as String?;
    final upload = status['uploadStatus'] as String?;
    final availability = switch ((privacy, upload, status['embeddable'])) {
      ('private', _, _) => TrackAvailability.unavailable,
      (_, 'rejected' || 'deleted' || 'failed', _) => TrackAvailability.unavailable,
      (_, _, false) => TrackAvailability.notEmbeddable,
      _ => TrackAvailability.available,
    };
    return track.copyWith(duration: parseIsoDuration(content['duration'] as String?), availability: availability);
  }

  // ---------- Conversión de respuestas ----------

  static MusicPlaylist parsePlaylist(Map<String, dynamic> item, PlaylistKind kind) {
    final snippet = item['snippet'] as Map? ?? const {};
    final localized = snippet['localized'] as Map?;
    return MusicPlaylist(
      playlistId: item['id'] as String,
      title: (localized?['title'] ?? snippet['title']) as String? ?? '',
      description: (localized?['description'] ?? snippet['description']) as String?,
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      trackCount: (item['contentDetails'] as Map?)?['itemCount'] as int?,
      owner: snippet['channelTitle'] as String?,
      kind: kind,
      isPrivate: switch ((item['status'] as Map?)?['privacyStatus']) {
        'private' => true,
        'public' || 'unlisted' => false,
        _ => null,
      },
    );
  }

  /// Una entrada de `playlistItems`. Null si no trae video.
  static MusicTrack? parsePlaylistItem(Map<String, dynamic> item) {
    final snippet = item['snippet'] as Map? ?? const {};
    final videoId =
        ((item['contentDetails'] as Map?)?['videoId'] ?? (snippet['resourceId'] as Map?)?['videoId']) as String?;
    if (videoId == null) return null;
    final privacy = (item['status'] as Map?)?['privacyStatus'] as String?;
    final owner = snippet['videoOwnerChannelTitle'] as String?;
    // Los videos eliminados o privados llegan sin dueño ("Deleted video", "Private video").
    final gone = owner == null || privacy == 'private' || privacy == 'privacyStatusUnspecified';
    return MusicTrack(
      videoId: videoId,
      title: snippet['title'] as String? ?? '',
      artists: owner == null ? const [] : [artistName(owner)],
      artistChannelId: snippet['videoOwnerChannelId'] as String?,
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      availability: gone ? TrackAvailability.unavailable : TrackAvailability.available,
      addedAt: DateTime.tryParse(snippet['publishedAt'] as String? ?? ''),
      playlistItemId: item['id'] as String?,
    );
  }

  static MusicArtist? parseSubscription(Map<String, dynamic> item) {
    final snippet = item['snippet'] as Map? ?? const {};
    final channelId = (snippet['resourceId'] as Map?)?['channelId'] as String?;
    if (channelId == null) return null;
    return MusicArtist(
      channelId: channelId,
      name: artistName(snippet['title'] as String? ?? ''),
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      description: snippet['description'] as String?,
    );
  }

  static MusicArtist parseChannel(Map<String, dynamic> item) {
    final snippet = item['snippet'] as Map? ?? const {};
    final stats = item['statistics'] as Map? ?? const {};
    final related = (item['contentDetails'] as Map?)?['relatedPlaylists'] as Map?;
    final hidden = stats['hiddenSubscriberCount'] == true;
    return MusicArtist(
      channelId: item['id'] as String,
      name: artistName(snippet['title'] as String? ?? ''),
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      description: snippet['description'] as String?,
      subscriberCount: hidden ? null : int.tryParse('${stats['subscriberCount'] ?? ''}'),
      uploadsPlaylistId: related?['uploads'] as String?,
    );
  }

  static MusicTrack? parseSearchVideo(Map<String, dynamic> item) {
    final videoId = (item['id'] as Map?)?['videoId'] as String?;
    if (videoId == null) return null;
    final snippet = item['snippet'] as Map? ?? const {};
    final channel = snippet['channelTitle'] as String?;
    return MusicTrack(
      videoId: videoId,
      title: _unescape(snippet['title'] as String? ?? ''),
      artists: channel == null ? const [] : [artistName(channel)],
      artistChannelId: snippet['channelId'] as String?,
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
    );
  }

  static MusicPlaylist? parseSearchPlaylist(Map<String, dynamic> item) {
    final id = (item['id'] as Map?)?['playlistId'] as String?;
    if (id == null) return null;
    final snippet = item['snippet'] as Map? ?? const {};
    return MusicPlaylist(
      playlistId: id,
      title: _unescape(snippet['title'] as String? ?? ''),
      description: snippet['description'] as String?,
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      owner: snippet['channelTitle'] as String?,
      kind: PlaylistKind.external,
    );
  }

  static MusicArtist? parseSearchChannel(Map<String, dynamic> item) {
    final id = (item['id'] as Map?)?['channelId'] as String?;
    if (id == null) return null;
    final snippet = item['snippet'] as Map? ?? const {};
    return MusicArtist(
      channelId: id,
      name: artistName(_unescape(snippet['title'] as String? ?? '')),
      thumbnails: Thumbnails.fromApi(snippet['thumbnails']),
      description: snippet['description'] as String?,
    );
  }

  /// Los canales que YouTube genera para cada artista se llaman "Artista - Topic".
  static String artistName(String channelTitle) {
    const suffix = ' - Topic';
    return channelTitle.endsWith(suffix)
        ? channelTitle.substring(0, channelTitle.length - suffix.length)
        : channelTitle;
  }

  /// La búsqueda devuelve los títulos con entidades HTML (`&amp;`, `&#39;`).
  static String _unescape(String text) => text
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}

final _isoDuration = RegExp(r'^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$');

/// Convierte una duración ISO 8601 de YouTube ("PT3M25S", "P1DT2H") en [Duration].
/// Null si falta o no se entiende. "P0D" (transmisiones en vivo) también es null.
Duration? parseIsoDuration(String? text) {
  if (text == null) return null;
  final m = _isoDuration.firstMatch(text);
  if (m == null) return null;
  int part(int i) => int.parse(m.group(i) ?? '0');
  final d = Duration(days: part(1), hours: part(2), minutes: part(3), seconds: part(4));
  return d == Duration.zero ? null : d;
}
