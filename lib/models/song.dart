/// Una pista de audio encontrada en el almacenamiento del dispositivo.
class Song {
  const Song({
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    this.albumArtist,
    this.duration,
    this.trackNumber,
    this.discNumber,
    this.year,
    this.modifiedMs = 0,
    this.size = 0,
    this.genres = const [],
    int? addedMs,
  }) : addedMs = addedMs ?? modifiedMs;

  final String path;
  final String title;
  final String artist;
  final String album;

  /// Artista del álbum según las etiquetas (útil en recopilatorios).
  final String? albumArtist;
  final Duration? duration;
  final int? trackNumber;
  final int? discNumber;
  final int? year;

  /// Fecha de modificación y tamaño del archivo: si no cambian, no se vuelve
  /// a leer el archivo en el siguiente escaneo.
  final int modifiedMs;
  final int size;

  /// Géneros según las etiquetas (puede haber varios o ninguno).
  final List<String> genres;

  /// Cuándo apareció en la biblioteca: la fecha del archivo la primera vez que
  /// se escaneó; después se conserva aunque el archivo cambie.
  final int addedMs;

  /// Carpeta que contiene el archivo.
  String get folder {
    // Sin RegExp: se llama una vez por canción al agrupar por carpetas.
    final a = path.lastIndexOf('/'), b = path.lastIndexOf(r'\');
    final i = a > b ? a : b;
    return i <= 0 ? path : path.substring(0, i);
  }

  Song copyWith({int? addedMs}) => Song(
        path: path,
        title: title,
        artist: artist,
        album: album,
        albumArtist: albumArtist,
        duration: duration,
        trackNumber: trackNumber,
        discNumber: discNumber,
        year: year,
        modifiedMs: modifiedMs,
        size: size,
        genres: genres,
        addedMs: addedMs ?? this.addedMs,
      );

  Map<String, Object?> toJson() => {
        'p': path,
        't': title,
        'a': artist,
        'al': album,
        if (albumArtist != null) 'aa': albumArtist,
        if (duration != null) 'd': duration!.inMilliseconds,
        if (trackNumber != null) 'tn': trackNumber,
        if (discNumber != null) 'dn': discNumber,
        if (year != null) 'y': year,
        'm': modifiedMs,
        's': size,
        if (genres.isNotEmpty) 'g': genres,
        'ad': addedMs,
      };

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        path: j['p'] as String,
        title: j['t'] as String,
        artist: j['a'] as String,
        album: j['al'] as String,
        albumArtist: j['aa'] as String?,
        duration: j['d'] == null ? null : Duration(milliseconds: j['d'] as int),
        trackNumber: j['tn'] as int?,
        discNumber: j['dn'] as int?,
        // Las cachés guardadas antes de corregir el lector traen el año 0 de los MP3 sin año.
        year: switch (j['y']) { final int y when y > 0 => y, _ => null },
        modifiedMs: j['m'] as int? ?? 0,
        size: j['s'] as int? ?? 0,
        genres: [for (final g in j['g'] as List? ?? const []) g as String],
        addedMs: j['ad'] as int?,
      );
}

const kUnknownArtist = 'Artista desconocido';
const kUnknownAlbum = 'Álbum desconocido';
const kNoGenre = 'Sin género';
