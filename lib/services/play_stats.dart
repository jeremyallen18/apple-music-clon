import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';

/// Contador de reproducciones por ruta de archivo, guardado en un JSON de la app.
class PlayStats extends ChangeNotifier {
  PlayStats({Future<File> Function()? file, this.saveDelay = const Duration(seconds: 2)})
      : _file = file ?? _defaultFile;

  static Future<File> _defaultFile() async => File('${(await getApplicationSupportDirectory()).path}/play_stats.json');

  final Future<File> Function() _file;
  final Duration saveDelay;
  final Map<String, ({int count, int lastMs})> _stats = {};
  Timer? _saveTimer;
  Future<void> _pendingSave = Future.value();

  /// Sube con cada cambio de los datos: sirve para saber si hay que recalcular
  /// lo que depende de las reproducciones.
  int get revision => _revision;
  int _revision = 0;

  int count(String path) => _stats[path]?.count ?? 0;

  /// Cuándo sonó por última vez, o null si nunca.
  DateTime? lastPlayed(String path) {
    final ms = _stats[path]?.lastMs;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> load() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        for (final e in (data['plays'] as Map<String, dynamic>).entries) {
          final v = e.value as List;
          _stats[e.key] = (count: v[0] as int, lastMs: v[1] as int);
        }
      }
    } catch (e) {
      debugPrint('No se pudieron leer las reproducciones: $e');
    }
    _revision++;
    notifyListeners();
  }

  /// Suma una reproducción. El guardado se agrupa para no escribir a cada rato.
  void record(String path, {DateTime? at}) {
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    _stats[path] = (count: count(path) + 1, lastMs: now);
    _revision++;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, () => _pendingSave = _pendingSave.then((_) => _save()));
  }

  /// Las [limit] más escuchadas de [library] (al menos una reproducción).
  List<Song> mostPlayed(Iterable<Song> library, {int limit = 50}) {
    final played = library.where((s) => count(s.path) > 0).toList()
      ..sort((a, b) {
        final byCount = count(b.path).compareTo(count(a.path));
        return byCount != 0 ? byCount : _stats[b.path]!.lastMs.compareTo(_stats[a.path]!.lastMs);
      });
    return played.take(limit).toList();
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
          jsonEncode({
            'plays': {
              for (final e in _stats.entries) e.key: [e.value.count, e.value.lastMs]
            },
          }),
          flush: true);
      await tmp.rename(file.path); // Reemplazo atómico: nunca queda a medias.
    } catch (e) {
      debugPrint('No se pudieron guardar las reproducciones: $e');
    }
  }

  /// Guarda ya lo pendiente (al pasar a segundo plano y en pruebas).
  Future<void> flush() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _pendingSave = _pendingSave.then((_) => _save());
    }
    return _pendingSave;
  }
}

/// Instancia única para toda la app.
final playStats = PlayStats();
