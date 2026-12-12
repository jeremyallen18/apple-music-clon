/// Lista de reproducción creada por el usuario. Guarda rutas de archivo,
/// así sobrevive a reescaneos y a archivos que faltan por un tiempo.
class Playlist {
  Playlist({required this.id, required this.name, List<String>? paths, DateTime? created})
      : paths = paths ?? [],
        created = created ?? DateTime.now();

  final String id;
  String name;
  final List<String> paths;
  final DateTime created;

  /// La lista fija de canciones favoritas: no se renombra ni se elimina.
  bool get isFavorites => id == kFavoritesId;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'paths': paths,
        'created': created.millisecondsSinceEpoch,
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: j['name'] as String,
        paths: [for (final p in j['paths'] as List) p as String],
        created: DateTime.fromMillisecondsSinceEpoch(j['created'] as int? ?? 0),
      );
}

const kFavoritesId = 'favorites';
