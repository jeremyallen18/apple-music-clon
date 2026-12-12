import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/lyrics.dart';

/// Cómo se muestra la letra.
enum LyricsLanguage {
  original('Original', 'Original (inglés)', Icons.notes_rounded),
  spanish('Español', 'Español', Icons.translate_rounded),
  both('Ambas', 'Original y español', Icons.subtitles_outlined);

  const LyricsLanguage(this.label, this.longLabel, this.icon);

  final String label;
  final String longLabel;
  final IconData icon;
}

/// El traductor rechazó la solicitud (por ejemplo, pidió verificación): se usa otro.
class _Unavailable implements Exception {
  const _Unavailable();
}

/// Error al traducir, con un mensaje listo para mostrar.
class TranslationException implements Exception {
  const TranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Traduce letras al español con traductores automáticos gratuitos (sin clave
/// ni costo): Google y, si no responde, MyMemory en español de México. Después
/// adapta el resultado al español latino:
/// "vosotros" pasa a "ustedes", "coger" a "tomar", "coche" a "carro", etc.
///
/// Cada traducción se guarda en la carpeta privada de la app, así una canción
/// se traduce una sola vez. Si la letra cambia (por ejemplo, al importar otra),
/// se traduce de nuevo.
class LyricsTranslator extends ChangeNotifier {
  LyricsTranslator({SharedPreferences? prefs, http.Client? client, Future<Directory> Function()? cacheDir})
      : _prefs = prefs,
        _client = client ?? http.Client(),
        _cacheDir = cacheDir ?? _defaultCacheDir;

  static const _languagePref = 'lyrics_language';
  static const _legacyShowPref = 'lyrics_show_translation';
  static const _googleEndpoint = 'https://translate.googleapis.com/translate_a/single';
  static const _timeout = Duration(seconds: 15);

  SharedPreferences? _prefs;
  final http.Client _client;
  final Future<Directory> Function() _cacheDir;

  LyricsLanguage _language = LyricsLanguage.original;
  final _memory = <String, List<String>>{};
  final _running = <String, Future<List<String>>>{};

  static Future<Directory> _defaultCacheDir() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/translations');

  /// En qué idioma se ve la letra: original, en español o ambas.
  LyricsLanguage get language => _language;

  /// Hace falta la traducción (en español o ambas).
  bool get showTranslation => _language != LyricsLanguage.original;

  Future<void> load() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final saved = LyricsLanguage.values.where((l) => l.name == prefs.getString(_languagePref)).firstOrNull;
    // Antes solo existía "mostrar traducción", que equivale a ver ambas.
    _language = saved ?? ((prefs.getBool(_legacyShowPref) ?? false) ? LyricsLanguage.both : LyricsLanguage.original);
    notifyListeners();
  }

  void setLanguage(LyricsLanguage value) {
    _language = value;
    _prefs?.setString(_languagePref, value.name);
    _prefs?.remove(_legacyShowPref);
    notifyListeners();
  }

  /// Traducción ya hecha de [lyrics], si está en memoria. No va a internet.
  List<String>? cached(String path, Lyrics lyrics) => _memory[_cacheKey(path, lyrics)];

  /// Una traducción por línea de [lyrics] (por línea de texto si no está sincronizada),
  /// en el mismo orden. Las líneas vacías quedan vacías.
  Future<List<String>> translate(String path, Lyrics lyrics) {
    final key = _cacheKey(path, lyrics);
    final done = _memory[key];
    if (done != null) return SynchronousFuture(done);
    return _running.putIfAbsent(key, () async {
      try {
        final source = sourceLines(lyrics);
        var result = await _fromDisk(key, source.length);
        if (result == null) {
          result = await _translateLines(source);
          await _toDisk(key, result);
        }
        if (_memory.length > 20) _memory.remove(_memory.keys.first);
        _memory[key] = result;
        notifyListeners();
        return result;
      } finally {
        _running.remove(key);
      }
    });
  }

  /// Las líneas que se traducen: las sincronizadas o las del texto simple.
  static List<String> sourceLines(Lyrics lyrics) =>
      lyrics.isSynced ? [for (final l in lyrics.lines) l.text] : lyrics.plain!.split('\n');

  /// Traduce solo las líneas distintas y con texto (un estribillo que se repite
  /// se traduce una vez y queda igual en todas partes), y las reparte.
  Future<List<String>> _translateLines(List<String> source) async {
    final unique = <String>[];
    final seen = <String, int>{};
    for (final line in source) {
      final t = line.trim();
      if (t.isEmpty || seen.containsKey(t)) continue;
      seen[t] = unique.length;
      unique.add(t);
    }
    if (unique.isEmpty) return [for (final _ in source) ''];

    final translated = <String>[];
    if (!_googleBlocked) {
      try {
        for (final chunk in _chunks(unique, 3500)) {
          translated.addAll(await _inLines(chunk, _google));
        }
      } on _Unavailable {
        // Google a veces rechaza estas solicitudes; se sigue con el respaldo.
        _googleBlocked = true;
        translated.clear();
      }
    }
    if (_googleBlocked) {
      // MyMemory acepta hasta 500 bytes por solicitud.
      for (final chunk in _chunks(unique, 400)) {
        translated.addAll(await _inLines(chunk, _myMemory));
      }
    }
    return [
      for (final line in source) line.trim().isEmpty ? '' : adaptToLatam(translated[seen[line.trim()]!]),
    ];
  }

  /// Si Google ya rechazó una solicitud, el resto de la sesión se usa MyMemory.
  bool _googleBlocked = false;

  /// Agrupa líneas en bloques de a lo sumo [maxChars] caracteres.
  static Iterable<List<String>> _chunks(List<String> lines, int maxChars) sync* {
    var current = <String>[];
    var size = 0;
    for (final l in lines) {
      if (current.isNotEmpty && size + l.length + 1 > maxChars) {
        yield current;
        current = [];
        size = 0;
      }
      current.add(l);
      size += l.length + 1;
    }
    if (current.isNotEmpty) yield current;
  }

  /// Un bloque se manda con una línea por renglón. Si el traductor junta o
  /// parte renglones, se traduce línea por línea para no desalinear la letra.
  static Future<List<String>> _inLines(List<String> lines, Future<String> Function(String) request) async {
    final parts = (await request(lines.join('\n'))).split('\n');
    if (parts.length == lines.length) return [for (final p in parts) p.trim()];
    return [for (final l in lines) (await request(l)).replaceAll('\n', ' ').trim()];
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on TimeoutException {
      throw const TranslationException('La traducción tardó demasiado. Intenta de nuevo.');
    } on SocketException {
      throw const TranslationException('Sin conexión a internet.');
    } on http.ClientException {
      throw const TranslationException('No se pudo conectar con el traductor.');
    }
  }

  /// Traductor de Google, sin clave. Detecta el idioma de origen.
  Future<String> _google(String text) async {
    final res = await _send(() => _client.post(Uri.parse('$_googleEndpoint?client=gtx&sl=auto&tl=es&dt=t'),
        body: {'q': text}));
    if (res.statusCode != 200) throw const _Unavailable();
    try {
      return parseGoogle(utf8.decode(res.bodyBytes));
    } on TranslationException {
      throw const _Unavailable(); // Página de verificación en lugar de la traducción.
    }
  }

  /// MyMemory, sin clave: traduce directo a español de México (latino).
  Future<String> _myMemory(String text) async {
    final uri = Uri.https('api.mymemory.translated.net', '/get', {'q': text, 'langpair': 'autodetect|es-MX'});
    final res = await _send(() => _client.get(uri));
    if (res.statusCode == 429) throw const TranslationException(_quotaMessage);
    if (res.statusCode != 200) throw const TranslationException('No se pudo traducir la letra.');
    return parseMyMemory(utf8.decode(res.bodyBytes));
  }

  static const _quotaMessage = 'Se alcanzó el límite diario del traductor gratuito. Intenta mañana.';

  /// Une los fragmentos traducidos de Google: [[["trad","orig",...],...],...].
  @visibleForTesting
  static String parseGoogle(String body) {
    try {
      final json = jsonDecode(body) as List;
      final segments = json.first as List;
      return segments.map((s) => (s as List).first as String? ?? '').join();
    } catch (_) {
      throw const TranslationException('Respuesta inesperada del traductor.');
    }
  }

  /// Texto traducido de una respuesta de MyMemory.
  @visibleForTesting
  static String parseMyMemory(String body) {
    Map<String, dynamic> json;
    try {
      json = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw const TranslationException('Respuesta inesperada del traductor.');
    }
    final status = json['responseStatus'];
    if (json['quotaFinished'] == true || status == 429 || status == '429') {
      throw const TranslationException(_quotaMessage);
    }
    final text = (json['responseData'] as Map?)?['translatedText'];
    if ((status != 200 && status != '200') || text is! String) {
      throw const TranslationException('No se pudo traducir la letra.');
    }
    return _unescape(text);
  }

  /// MyMemory a veces devuelve entidades HTML (&#39;, &quot;…).
  static String _unescape(String s) => s
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  // ---------- Adaptación al español latino ----------

  /// Palabras de España que en Latinoamérica se dicen distinto.
  static const _latam = {
    'vosotros': 'ustedes',
    'vosotras': 'ustedes',
    'vuestro': 'su',
    'vuestra': 'su',
    'vuestros': 'sus',
    'vuestras': 'sus',
    'coger': 'tomar',
    'cojo': 'tomo',
    'coges': 'tomas',
    'coge': 'toma',
    'cogemos': 'tomamos',
    'cogen': 'toman',
    'cogí': 'tomé',
    'cogiste': 'tomaste',
    'cogió': 'tomó',
    'cogido': 'tomado',
    'cogida': 'tomada',
    'cogiendo': 'tomando',
    'cógeme': 'tómame',
    'cógela': 'tómala',
    'cógelo': 'tómalo',
    'coche': 'carro',
    'coches': 'carros',
    'conducir': 'manejar',
    'conduzco': 'manejo',
    'conduces': 'manejas',
    'conduce': 'maneja',
    'conduciendo': 'manejando',
    'ordenador': 'computadora',
    'móvil': 'celular',
    'zumo': 'jugo',
    'gafas': 'lentes',
    'chaval': 'chavo',
    'chavala': 'chava',
    'guay': 'genial',
    'gilipollas': 'idiota',
    'vale': 'está bien',
    'enfadado': 'enojado',
    'enfadada': 'enojada',
    'enfadarse': 'enojarse',
    'enfado': 'enojo',
    'apetece': 'antoja',
    'aparcar': 'estacionar',
    'billete': 'boleto',
    'billetes': 'boletos',
    'patata': 'papa',
    'patatas': 'papas',
    'piscina': 'alberca',
    'tío': 'amigo',
  };

  static final _wordPattern = RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+');

  /// Cambia las palabras propias de España por las de uso latino,
  /// respetando mayúsculas. Solo palabras completas.
  static String adaptToLatam(String text) {
    var out = text.replaceAllMapped(_wordPattern, (m) {
      final word = m[0]!;
      final lower = word.toLowerCase();
      // "vale" solo se cambia cuando va solo (¡Vale!), no en "vale la pena".
      if (lower == 'vale' && !_isStandalone(text, m.start, m.end)) return word;
      // "tío" solo como apelativo al final o entre comas, no "mi tío".
      if (lower == 'tío' && !_isStandalone(text, m.start, m.end)) return word;
      final rep = _latam[lower];
      if (rep == null) return word;
      if (word == word.toUpperCase() && word.length > 1) return rep.toUpperCase();
      if (word[0] != lower[0]) return rep[0].toUpperCase() + rep.substring(1);
      return rep;
    });
    // Formas verbales de "vosotros" más comunes al final: "estáis" → "están".
    out = out.replaceAllMapped(RegExp(r'\b(est|s|v|d)(áis|ois)\b', caseSensitive: false), (m) {
      const map = {'estáis': 'están', 'sois': 'son', 'vais': 'van', 'dais': 'dan'};
      final rep = map[m[0]!.toLowerCase()];
      if (rep == null) return m[0]!;
      return m[0]![0] == m[0]![0].toUpperCase() ? rep[0].toUpperCase() + rep.substring(1) : rep;
    });
    return out;
  }

  static bool _isStandalone(String text, int start, int end) {
    final before = text.substring(0, start).trimRight();
    final after = text.substring(end).trimLeft();
    final okBefore = before.isEmpty || RegExp(r'[,.;:!?¡¿—-]$').hasMatch(before);
    final okAfter = after.isEmpty || RegExp(r'^[,.;:!?—-]').hasMatch(after);
    return okBefore && okAfter;
  }

  // ---------- Caché en disco ----------

  String _cacheKey(String path, Lyrics lyrics) => '${_hash(path)}-${_hash(sourceLines(lyrics).join('\n'))}';

  Future<File> _file(String key) async => File('${(await _cacheDir()).path}/$key.json');

  Future<List<String>?> _fromDisk(String key, int expected) async {
    try {
      final file = await _file(key);
      if (!await file.exists()) return null;
      final lines = (jsonDecode(await file.readAsString()) as List).cast<String>();
      return lines.length == expected ? lines : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _toDisk(String key, List<String> lines) async {
    try {
      final file = await _file(key);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(lines), flush: true);
    } catch (_) {
      // Sin caché en disco: se traduce de nuevo la próxima vez.
    }
  }

  /// FNV-1a de 64 bits en hexadecimal.
  static String _hash(String s) {
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode(s)) {
      h ^= b;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return h.toUnsigned(64).toRadixString(16);
  }
}

/// Instancia única para toda la app. Se carga en main().
final lyricsTranslator = LyricsTranslator();
