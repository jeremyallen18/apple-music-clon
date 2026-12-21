import 'thumbnails.dart';

/// Un canal de YouTube: un artista o cualquier canal al que el usuario está suscrito.
/// La YouTube Data API no distingue los artistas de YouTube Music de otros canales.
class MusicArtist {
  const MusicArtist({
    required this.channelId,
    required this.name,
    this.thumbnails = Thumbnails.empty,
    this.description,
    this.subscriberCount,
    this.uploadsPlaylistId,
  });

  final String channelId;
  final String name;
  final Thumbnails thumbnails;
  final String? description;

  /// Null si el canal oculta la cifra.
  final int? subscriberCount;

  /// Lista con todos los videos que subió el canal.
  final String? uploadsPlaylistId;

  Map<String, Object?> toJson() => {
        'id': channelId,
        'n': name,
        if (!thumbnails.isEmpty) 'th': thumbnails.toJson(),
        if (description != null && description!.isNotEmpty) 'ds': description,
        if (subscriberCount != null) 's': subscriberCount,
        if (uploadsPlaylistId != null) 'u': uploadsPlaylistId,
      };

  factory MusicArtist.fromJson(Map<String, dynamic> j) => MusicArtist(
        channelId: j['id'] as String,
        name: j['n'] as String,
        thumbnails: Thumbnails.fromJson(j['th']),
        description: j['ds'] as String?,
        subscriberCount: j['s'] as int?,
        uploadsPlaylistId: j['u'] as String?,
      );
}
