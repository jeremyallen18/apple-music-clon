import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'metadata_search.dart';

/// Una letra encontrada en internet.
class LyricsResult {
  const LyricsResult({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.duration,
    this.synced,
    this.plain,
    this.instrumental = false,
    this.score = 0,
  });

  final int id;
  final String title;
  final String artist;
  final String? album;
  final Duration? duration;

  /// Letra en formato LRC, con tiempos.
  final String? synced;
  final String? plain;
  final bool instrumental;

  /// Parecido con la canción buscada, de 0 a 1.
  final double score;

  bool get isSynced => (synced ?? '').trim().isNotEmpty;
  bool get hasLyrics => isSynced || (plain ?? '').trim().isNotEmpty;

  /// El texto que se guarda: la versión sincronizada si existe.
  String get text => isSynced ? synced! : (plain ?? '');

  /// Primeras líneas con texto, sin tiempos, para mostrar en la lista.
  String get preview => (plain ?? synced ?? '')
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim())
      .where((l) => l.isNotEmpty)
      .take(2)
      .join(' / ');

  LyricsResult withScore(double value) => LyricsResult(
        id: id,
        title: title,
        artist: artist,
        album: album,
        duration: duration,
        synced: synced,
        plain: plain,
        instrumental: instrumental,
        score: value,
      );
}

/// Busca letras en LRCLIB (lrclib.net): gratuito, sin cuenta, con muchas letras sincronizadas.
/// Solo se envían el título y el artista que se buscan.
class OnlineLyrics {
  OnlineLyrics({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const source = 'internet (LRCLIB)';
  static const _userAgent = 'ReproductorLocal/1.0 (reproductor de musica personal)';
  static const _timeout = Duration(seconds: 12);
  static const maxResults = 15;

  Future<List<LyricsResult>> search(SearchQuery q) async {
    final params = q.artist == null ? {'q': q.title} : {'track_name': q.title, 'artist_name': q.artist!};
    var results = await _get(params);
    // El artista escrito distinto puede dejar la búsqueda vacía: se prueba con texto libre.
    if (results.isEmpty && q.artist != null) results = await _get({'q': q.text});
    return rank(results, q);
  }

  Future<List<LyricsResult>> _get(Map<String, String> params) async {
    final uri = Uri.https('lrclib.net', '/api/search', params);
    final res = await _client.get(uri, headers: {'User-Agent': _userAgent}).timeout(_timeout);
    if (res.statusCode != 200) throw http.ClientException('LRCLIB respondió ${res.statusCode}', uri);
    return parse(jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>);
  }

  static List<LyricsResult> parse(List<dynamic> json) => [
        for (final item in json.whereType<Map<String, dynamic>>())
          LyricsResult(
            id: (item['id'] as num?)?.toInt() ?? 0,
            title: (item['trackName'] ?? item['name'] ?? '') as String,
            artist: (item['artistName'] ?? '') as String,
            album: item['albumName'] as String?,
            duration:
                item['duration'] is num ? Duration(milliseconds: ((item['duration'] as num) * 1000).round()) : null,
            synced: item['syncedLyrics'] as String?,
            plain: item['plainLyrics'] as String?,
            instrumental: item['instrumental'] == true,
          ),
      ];

  /// Ordena por parecido, prefiere las sincronizadas y quita las vacías y repetidas.
  static List<LyricsResult> rank(List<LyricsResult> all, SearchQuery q) {
    final seen = <String>{};
    final scored = <LyricsResult>[];
    for (final r in all) {
      if (!r.hasLyrics) continue; // Instrumentales o vacías: nada que mostrar.
      if (!seen.add('${r.title}|${r.artist}|${r.text.hashCode}')) continue;
      scored.add(r.withScore(score(r, q)));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(maxResults).toList();
  }

  static double score(LyricsResult r, SearchQuery q) {
    var total = 0.0, weight = 0.0;
    void add(double w, double value) {
      total += w * value;
      weight += w;
    }

    final title = SearchQuery.cleanTitle(r.title);
    // Sin lo que va entre paréntesis o corchetes ("feat. X", "Remix"...) también cuenta.
    add(0.55,
        math.max(MetadataSearch.similarity(title, q.title), MetadataSearch.similarity(_core(title), _core(q.title))));
    if (q.artist != null) add(0.3, MetadataSearch.similarity(r.artist, q.artist!));
    if (q.duration != null && r.duration != null) {
      final diff = (q.duration!.inMilliseconds - r.duration!.inMilliseconds).abs() / 1000;
      add(0.15, (1 - diff / 15).clamp(0.0, 1.0)); // 15 s o más de diferencia: nada.
    }
    var value = weight == 0 ? 0.0 : total / weight;
    value = value * 0.95 + (r.isSynced ? 0.05 : 0); // A igual parecido, mejor con tiempos.
    return value.clamp(0.0, 1.0);
  }
}

/// Título sin paréntesis, corchetes ni "feat. …".
String _core(String title) => title
    .replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' ')
    .replaceAll(RegExp(r'\s(feat\.?|ft\.?|featuring)\s.*$', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
