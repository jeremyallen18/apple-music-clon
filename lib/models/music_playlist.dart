import 'thumbnails.dart';

/// De dónde viene una lista.
enum PlaylistKind {
  /// Creada por el usuario en su cuenta.
  owned,

  /// La lista de videos con "Me gusta" del usuario.
  liked,

  /// De otro canal (búsqueda o perfil de un artista).
  external,
}

/// Una lista de reproducción de YouTube. Las canciones se guardan aparte
/// (ver LibraryCacheStore), así la lista de listas carga rápido.
class MusicPlaylist {
  const MusicPlaylist({
    required this.playlistId,
    required this.title,
    this.description,
    this.thumbnails = Thumbnails.empty,
    this.trackCount,
    this.owner,
    this.kind = PlaylistKind.owned,
    this.isPrivate,
  });

  final String playlistId;
  final String title;
  final String? description;
  final Thumbnails thumbnails;

  /// Cantidad de videos según YouTube (incluye los que ya no están disponibles).
  final int? trackCount;

  /// Nombre del canal dueño de la lista.
  final String? owner;
  final PlaylistKind kind;
  final bool? isPrivate;

  Map<String, Object?> toJson() => {
        'id': playlistId,
        't': title,
        if (description != null && description!.isNotEmpty) 'ds': description,
        if (!thumbnails.isEmpty) 'th': thumbnails.toJson(),
        if (trackCount != null) 'n': trackCount,
        if (owner != null) 'o': owner,
        'k': kind.name,
        if (isPrivate != null) 'p': isPrivate,
      };

  factory MusicPlaylist.fromJson(Map<String, dynamic> j) => MusicPlaylist(
        playlistId: j['id'] as String,
        title: j['t'] as String,
        description: j['ds'] as String?,
        thumbnails: Thumbnails.fromJson(j['th']),
        trackCount: j['n'] as int?,
        owner: j['o'] as String?,
        kind: PlaylistKind.values.asNameMap()[j['k']] ?? PlaylistKind.owned,
        isPrivate: j['p'] as bool?,
      );
}
