import 'thumbnails.dart';

/// Si un video de YouTube se puede reproducir dentro de la app.
enum TrackAvailability {
  available,

  /// El dueño no permite reproducirlo fuera de YouTube.
  notEmbeddable,

  /// Privado, eliminado o bloqueado.
  unavailable,
}

/// Una canción de YouTube. Solo guarda datos que entrega la API: lo que falta
/// queda en null (por ejemplo, la API no informa el álbum).
///
/// Nunca guarda direcciones de audio: [videoId] es lo único que necesita el
/// reproductor oficial para cargarla.
class MusicTrack {
  const MusicTrack({
    required this.videoId,
    required this.title,
    this.artists = const [],
    this.artistChannelId,
    this.album,
    this.duration,
    this.thumbnails = Thumbnails.empty,
    this.isExplicit,
    this.availability = TrackAvailability.available,
    this.source = kYouTubeSource,
    this.addedAt,
    this.playlistItemId,
  });

  final String videoId;
  final String title;

  /// Nombres del artista o canal que publicó el video.
  final List<String> artists;
  final String? artistChannelId;

  /// La YouTube Data API no informa el álbum: queda en null.
  final String? album;
  final Duration? duration;
  final Thumbnails thumbnails;

  /// La YouTube Data API no informa si es explícita: queda en null.
  final bool? isExplicit;
  final TrackAvailability availability;
  final String source;

  /// Cuándo se agregó a la lista (si viene de una lista).
  final DateTime? addedAt;

  /// Identificador de la entrada dentro de su lista. Una lista puede tener el
  /// mismo video dos veces; cada entrada tiene su propio identificador.
  final String? playlistItemId;

  bool get isPlayable => availability == TrackAvailability.available && isValidVideoId(videoId);

  /// Clave única dentro de una lista.
  String get key => playlistItemId ?? videoId;

  /// "Artista 1, Artista 2", o null si no se conoce.
  String? get artistLabel => artists.isEmpty ? null : artists.join(', ');

  MusicTrack copyWith({Duration? duration, TrackAvailability? availability, Thumbnails? thumbnails}) => MusicTrack(
        videoId: videoId,
        title: title,
        artists: artists,
        artistChannelId: artistChannelId,
        album: album,
        duration: duration ?? this.duration,
        thumbnails: thumbnails ?? this.thumbnails,
        isExplicit: isExplicit,
        availability: availability ?? this.availability,
        source: source,
        addedAt: addedAt,
        playlistItemId: playlistItemId,
      );

  Map<String, Object?> toJson() => {
        'v': videoId,
        't': title,
        if (artists.isNotEmpty) 'a': artists,
        if (artistChannelId != null) 'ac': artistChannelId,
        if (album != null) 'al': album,
        if (duration != null) 'd': duration!.inSeconds,
        if (!thumbnails.isEmpty) 'th': thumbnails.toJson(),
        if (isExplicit != null) 'e': isExplicit,
        if (availability != TrackAvailability.available) 'av': availability.name,
        if (source != kYouTubeSource) 'src': source,
        if (addedAt != null) 'ad': addedAt!.millisecondsSinceEpoch,
        if (playlistItemId != null) 'pi': playlistItemId,
      };

  factory MusicTrack.fromJson(Map<String, dynamic> j) => MusicTrack(
        videoId: j['v'] as String,
        title: j['t'] as String,
        artists: [for (final a in j['a'] as List? ?? const []) a as String],
        artistChannelId: j['ac'] as String?,
        album: j['al'] as String?,
        duration: j['d'] == null ? null : Duration(seconds: j['d'] as int),
        thumbnails: Thumbnails.fromJson(j['th']),
        isExplicit: j['e'] as bool?,
        availability: TrackAvailability.values.asNameMap()[j['av']] ?? TrackAvailability.available,
        source: j['src'] as String? ?? kYouTubeSource,
        addedAt: j['ad'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['ad'] as int),
        playlistItemId: j['pi'] as String?,
      );
}

const kYouTubeSource = 'youtube';

final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// Los identificadores de video de YouTube tienen 11 caracteres.
bool isValidVideoId(String id) => _videoId.hasMatch(id);
