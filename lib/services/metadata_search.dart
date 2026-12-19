import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import '../utils/format.dart';
import 'cover_image.dart';

/// Datos de una canción encontrados en internet.
class TagSuggestion {
  const TagSuggestion({
    required this.title,
    required this.artist,
    required this.album,
    required this.source,
    this.year,
    this.trackNumber,
    this.genre,
    this.duration,
    this.thumbUrl,
    this.coverUrl,
    this.score = 0,
  });

  final String title;
  final String artist;
  final String album;
  final int? year;
  final int? trackNumber;
  final String? genre;
  final Duration? duration;

  /// Portada pequeña para la lista y portada grande para guardar.
  final String? thumbUrl;
  final String? coverUrl;

  /// 'iTunes' o 'MusicBrainz'.
  final String source;

  /// Qué tanto coincide con los datos actuales (0 a 1).
  final double score;

  TagSuggestion withScore(double value) => TagSuggestion(
        title: title,
        artist: artist,
        album: album,
        source: source,
        year: year,
        trackNumber: trackNumber,
        genre: genre,
        duration: duration,
        thumbUrl: thumbUrl,
        coverUrl: coverUrl,
        score: value,
      );
}

/// Lo que se busca: título y, si se conocen, artista, álbum y duración.
class SearchQuery {
  const SearchQuery({required this.title, this.artist, this.album, this.duration});

  final String title;
  final String? artist;
  final String? album;
  final Duration? duration;

  /// Texto libre para los buscadores.
  String get text => [if (artist != null) artist!, title].join(' ');

  /// Arma la búsqueda a partir de la canción. Si no tiene etiquetas, usa el
  /// nombre del archivo: quita el número de pista, guiones bajos y añadidos
  /// como "(Official Video)", y separa "Artista - Título".
  factory SearchQuery.fromSong(Song song) => SearchQuery.fromFields(
        title: song.title,
        artist: song.artist == kUnknownArtist ? '' : song.artist,
        album: song.album == kUnknownAlbum ? '' : song.album,
        duration: song.duration,
      );

  /// Igual que [SearchQuery.fromSong], con lo escrito en el formulario de edición.
  /// Un campo vacío cuenta como desconocido.
  factory SearchQuery.fromFields({
    required String title,
    String artist = '',
    String album = '',
    Duration? duration,
  }) {
    var cleaned = cleanTitle(title);
    String? who = artist.trim().isEmpty ? null : artist.trim();
    if (who == null) {
      final dash = RegExp(r'\s+[-–—]\s+').firstMatch(cleaned);
      if (dash != null) {
        who = cleaned.substring(0, dash.start).trim();
        cleaned = cleaned.substring(dash.end).trim();
      }
    }
    return SearchQuery(
      title: cleaned,
      artist: who == null || who.isEmpty ? null : who,
      album: album.trim().isEmpty ? null : album.trim(),
      duration: duration,
    );
  }

  /// Identifica la búsqueda para saber si los datos cambiaron desde la última.
  String get key => '$title|${artist ?? ''}|${album ?? ''}';

  /// También sirve para lo que el usuario escribe a mano en el buscador.
  factory SearchQuery.fromText(String text, {Duration? duration}) =>
      SearchQuery(title: cleanTitle(text), duration: duration);

  static final _noise = RegExp(
    r'[\(\[][^\)\]]*\b(official|oficial|video|v[ií]deo|audio|lyrics?|letra|hd|hq|4k|visualizer|mv)\b[^\)\]]*[\)\]]',
    caseSensitive: false,
  );

  static String cleanTitle(String raw) => raw
      .replaceAll('_', ' ')
      .replaceAll(_noise, ' ')
      .replaceFirst(RegExp(r'^\s*(?:\d{1,3}\s*[.\-–)]\s+|0\d\s+)'), '') // "1 - ", "01. ", "01 " (no "99 Luftballons")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Busca datos de canciones en iTunes y MusicBrainz (gratuitos, sin cuenta)
/// y ordena las sugerencias por parecido con lo que ya tiene el archivo.
class MetadataSearch {
  MetadataSearch({http.Client? client, Future<Directory> Function()? coverDir})
      : _client = client ?? http.Client(),
        _coverDir = coverDir ?? _defaultCoverDir;

  final http.Client _client;
  final Future<Directory> Function() _coverDir;

  /// Identifica la app ante MusicBrainz, que lo pide; sin datos personales.
  static const _userAgent = 'ReproductorLocal/1.0 (reproductor de musica personal)';
  static const _timeout = Duration(seconds: 12);
  static const maxResults = 12;

  void close() => _client.close();

  /// Sugerencias de mejor a peor. Lanza [SocketException] o
  /// [TimeoutException] solo si fallan las dos fuentes.
  Future<List<TagSuggestion>> search(SearchQuery query) async {
    if (query.title.isEmpty && query.artist == null) return const [];
    final results = await Future.wait([
      _try(() => _itunes(query)),
      _try(() => _musicBrainz(query)),
    ]);
    final errors = results.whereType<Object>().where((r) => r is! List<TagSuggestion>).toList();
    final found = results.whereType<List<TagSuggestion>>().expand((l) => l).toList();
    if (found.isEmpty && errors.length == results.length) throw errors.first;
    return rank(found, query);
  }

  Future<Object> _try(Future<List<TagSuggestion>> Function() f) async {
    try {
      return await f();
    } catch (e) {
      return e;
    }
  }

  /// Puntúa, quita repetidas (se queda con la de mejor portada o puntuación) y ordena.
  static List<TagSuggestion> rank(List<TagSuggestion> all, SearchQuery query) {
    final best = <String, TagSuggestion>{};
    for (final s in all.map((s) => s.withScore(score(s, query)))) {
      final key = '${_norm(s.title)}|${_norm(s.artist)}|${_norm(s.album)}';
      final prev = best[key];
      if (prev == null ||
          (prev.coverUrl == null && s.coverUrl != null) ||
          (s.score > prev.score && (s.coverUrl != null || prev.coverUrl == null))) {
        best[key] = s;
      }
    }
    return (best.values.toList()..sort((a, b) => b.score.compareTo(a.score))).take(maxResults).toList();
  }

  /// Parecido entre la sugerencia y lo buscado. Pesa más el título, luego el
  /// artista; álbum y duración solo cuentan si se conocen.
  static double score(TagSuggestion s, SearchQuery q) {
    var total = 0.0;
    var weight = 0.0;
    void add(double w, double value) {
      total += w * value;
      weight += w;
    }

    add(0.5, similarity(s.title, q.title));
    if (q.artist != null) {
      add(0.3, similarity(s.artist, q.artist!));
    } else {
      // Sin artista conocido, el texto buscado puede contenerlo.
      add(0.15, similarity('${s.artist} ${s.title}', q.title));
    }
    if (q.album != null) add(0.1, similarity(s.album, q.album!));
    if (q.duration != null && s.duration != null) {
      final diff = (q.duration! - s.duration!).inMilliseconds.abs() / 1000;
      add(0.1, (1 - diff / 20).clamp(0.0, 1.0)); // 20 s o más de diferencia: nada.
    }
    return weight == 0 ? 0 : total / weight;
  }

  /// Coeficiente de Dice sobre pares de letras, sin acentos ni signos (0 a 1).
  static double similarity(String a, String b) {
    final x = _norm(a);
    final y = _norm(b);
    if (x.isEmpty || y.isEmpty) return 0;
    if (x == y) return 1;
    final pairs = <String, int>{};
    for (var i = 0; i < x.length - 1; i++) {
      final p = x.substring(i, i + 2);
      pairs[p] = (pairs[p] ?? 0) + 1;
    }
    var common = 0;
    for (var i = 0; i < y.length - 1; i++) {
      final p = y.substring(i, i + 2);
      final n = pairs[p] ?? 0;
      if (n > 0) {
        common++;
        pairs[p] = n - 1;
      }
    }
    final total = x.length - 1 + y.length - 1;
    return total <= 0 ? 0 : 2 * common / total;
  }

  static String _norm(String s) =>
      sortKey(s).replaceAll(RegExp(r'[^a-z0-9ñ ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  // ---------- iTunes ----------

  Future<List<TagSuggestion>> _itunes(SearchQuery q) async {
    final country = PlatformDispatcher.instance.locale.countryCode ?? 'US';
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': q.text,
      'media': 'music',
      'entity': 'song',
      'limit': '15',
      'country': country.length == 2 ? country : 'US',
    });
    final res = await _client.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw HttpException('iTunes respondió ${res.statusCode}');
    return parseItunes(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  static List<TagSuggestion> parseItunes(Map<String, dynamic> json) {
    final out = <TagSuggestion>[];
    for (final r in (json['results'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final title = r['trackName'] as String?;
      final artist = r['artistName'] as String?;
      if (title == null || artist == null) continue;
      final art = r['artworkUrl100'] as String?;
      final ms = r['trackTimeMillis'] as num?;
      out.add(TagSuggestion(
        title: title,
        artist: artist,
        album: r['collectionName'] as String? ?? '',
        year: _year(r['releaseDate'] as String?),
        trackNumber: (r['trackNumber'] as num?)?.toInt(),
        genre: r['primaryGenreName'] as String?,
        duration: ms == null ? null : Duration(milliseconds: ms.toInt()),
        // La misma imagen se puede pedir a otro tamaño cambiando la URL.
        thumbUrl: art?.replaceFirst('100x100bb', '200x200bb'),
        coverUrl: art?.replaceFirst('100x100bb', '1200x1200bb'),
        source: 'iTunes',
      ));
    }
    return out;
  }

  // ---------- MusicBrainz ----------

  Future<List<TagSuggestion>> _musicBrainz(SearchQuery q) async {
    String quote(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
    final lucene = [
      'recording:${quote(q.title)}',
      if (q.artist != null) 'artist:${quote(q.artist!)}',
    ].join(' AND ');
    final uri = Uri.https('musicbrainz.org', '/ws/2/recording', {'query': lucene, 'fmt': 'json', 'limit': '15'});
    final res = await _client.get(uri, headers: {'User-Agent': _userAgent}).timeout(_timeout);
    if (res.statusCode != 200) throw HttpException('MusicBrainz respondió ${res.statusCode}');
    return parseMusicBrainz(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  static List<TagSuggestion> parseMusicBrainz(Map<String, dynamic> json) {
    final out = <TagSuggestion>[];
    for (final r in (json['recordings'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final title = r['title'] as String?;
      final credits = (r['artist-credit'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (title == null || credits.isEmpty) continue;
      final artist = credits.map((c) => '${c['name'] ?? ''}${c['joinphrase'] ?? ''}').join().trim();
      final release = _bestRelease((r['releases'] as List? ?? const []).cast<Map<String, dynamic>>());
      final groupId = (release?['release-group'] as Map<String, dynamic>?)?['id'] as String?;
      final tags = (r['tags'] as List? ?? const []).cast<Map<String, dynamic>>().toList()
        ..sort((a, b) => ((b['count'] as num?) ?? 0).compareTo((a['count'] as num?) ?? 0));
      final length = r['length'] as num?;
      final media = (release?['media'] as List? ?? const []).cast<Map<String, dynamic>>();
      final track = media.isEmpty ? null : (media.first['track'] as List? ?? const []).firstOrNull;
      out.add(TagSuggestion(
        title: title,
        artist: artist,
        album: release?['title'] as String? ?? '',
        year: _year(release?['date'] as String?),
        trackNumber: int.tryParse('${(track as Map<String, dynamic>?)?['number'] ?? ''}'),
        genre: tags.isEmpty ? null : _capitalize(tags.first['name'] as String? ?? ''),
        duration: length == null ? null : Duration(milliseconds: length.toInt()),
        // Cover Art Archive: portada del álbum (grupo de ediciones), si alguien la subió.
        thumbUrl: groupId == null ? null : 'https://coverartarchive.org/release-group/$groupId/front-250',
        coverUrl: groupId == null ? null : 'https://coverartarchive.org/release-group/$groupId/front-1200',
        source: 'MusicBrainz',
      ));
    }
    return out;
  }

  /// Prefiere ediciones oficiales de álbum y, entre ellas, la más antigua.
  static Map<String, dynamic>? _bestRelease(List<Map<String, dynamic>> releases) {
    if (releases.isEmpty) return null;
    int rank(Map<String, dynamic> r) {
      final type = (r['release-group'] as Map<String, dynamic>?)?['primary-type'];
      return (r['status'] == 'Official' ? 0 : 2) + (type == 'Album' ? 0 : 1);
    }

    return (List.of(releases)
          ..sort((a, b) {
            final byRank = rank(a).compareTo(rank(b));
            if (byRank != 0) return byRank;
            return ((a['date'] as String?) ?? '9999').compareTo((b['date'] as String?) ?? '9999');
          }))
        .first;
  }

  static int? _year(String? date) => date == null || date.length < 4 ? null : int.tryParse(date.substring(0, 4));

  static String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ---------- Portadas ----------

  static Future<Directory> _defaultCoverDir() async => Directory('${(await getTemporaryDirectory()).path}/covers');

  /// Descarga la portada grande y la deja cuadrada, de hasta [kCoverSize] px,
  /// en JPEG de buena calidad. Se guarda en la caché privada de la app (que la
  /// galería no ve) y se reutiliza si se vuelve a pedir. Null si no hay portada.
  Future<Uint8List?> downloadCover(String url) async {
    final dir = await _coverDir();
    await dir.create(recursive: true);
    // Por si acaso: un .nomedia hace que ningún escáner de fotos entre a la carpeta.
    final nomedia = File('${dir.path}/.nomedia');
    if (!await nomedia.exists()) await nomedia.writeAsBytes(const []);
    final file = File('${dir.path}/${_hash(url)}.jpg');
    if (await file.exists()) return file.readAsBytes();

    final res = await _client.get(Uri.parse(url), headers: {'User-Agent': _userAgent}).timeout(_timeout * 2);
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw HttpException('La portada respondió ${res.statusCode}');
    final raw = res.bodyBytes;
    final cover = await prepareCoverInBackground(raw);
    // Se escribe aparte y se renombra: una escritura cortada no deja en la
    // caché una portada a medias que luego se reutilice.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(cover, flush: true);
    await tmp.rename(file.path);
    _cleanOld(dir);
    return cover;
  }

  /// Borra portadas descargadas hace más de una semana.
  static Future<void> _cleanOld(Directory dir) async {
    final limit = DateTime.now().subtract(const Duration(days: 7));
    try {
      await for (final f in dir.list()) {
        if (f is File && f.path.endsWith('.jpg') && (await f.stat()).modified.isBefore(limit)) {
          await f.delete();
        }
      }
    } catch (_) {}
  }

  /// Hash FNV-1a de 32 bits: nombre de archivo estable para cada URL.
  static String _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in utf8.encode(s)) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}
