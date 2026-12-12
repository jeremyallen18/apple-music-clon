/// Una línea de letra sincronizada.
class LyricLine {
  const LyricLine(this.time, this.text);

  final Duration time;
  final String text;
}

/// Letra de una canción: sincronizada (con tiempos) o texto simple.
class Lyrics {
  const Lyrics.synced(this.lines, {required this.source}) : plain = null;
  const Lyrics.plain(String this.plain, {required this.source}) : lines = const [];

  /// Ordenadas por tiempo. Vacía si la letra no está sincronizada.
  final List<LyricLine> lines;
  final String? plain;

  /// De dónde salió: "archivo .lrc" o "etiquetas del archivo".
  final String source;

  bool get isSynced => lines.isNotEmpty;

  /// Índice de la línea que corresponde a [position], o -1 antes de la primera.
  int indexAt(Duration position) {
    var lo = 0, hi = lines.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (lines[mid].time <= position) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

final _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final _infoTag = RegExp(r'^\[([a-zA-Z#]+):(.*)\]\s*$');

/// Interpreta una letra en formato LRC ("[01:23.45]texto") o texto simple.
/// Devuelve null si está vacía.
Lyrics? parseLyrics(String raw, {required String source}) {
  final text = raw.replaceAll('\uFEFF', '').replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  var offset = Duration.zero;
  final lines = <LyricLine>[];
  final plainLines = <String>[];

  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    final info = _infoTag.firstMatch(trimmed);
    if (info != null && !_timeTag.hasMatch(trimmed)) {
      // Etiquetas como [ar:Artista] u [offset:+250]; solo se usa offset.
      if (info.group(1)!.toLowerCase() == 'offset') {
        offset = Duration(milliseconds: int.tryParse(info.group(2)!.trim()) ?? 0);
      }
      continue;
    }

    // Una línea puede tener varios tiempos: "[00:10.00][01:20.00]Estribillo".
    var rest = trimmed;
    final times = <Duration>[];
    Match? m;
    while ((m = _timeTag.matchAsPrefix(rest)) != null) {
      final frac = m!.group(3) ?? '0';
      final ms = switch (frac.length) {
        1 => int.parse(frac) * 100,
        2 => int.parse(frac) * 10,
        _ => int.parse(frac),
      };
      times.add(Duration(minutes: int.parse(m.group(1)!), seconds: int.parse(m.group(2)!), milliseconds: ms));
      rest = rest.substring(m.end).trimLeft();
    }

    if (times.isEmpty) {
      plainLines.add(trimmed);
    } else {
      for (final t in times) {
        lines.add(LyricLine(t, rest));
      }
    }
  }

  if (lines.isNotEmpty) {
    // Un offset positivo adelanta la letra.
    final shifted = [
      for (final l in lines) LyricLine(l.time - offset < Duration.zero ? Duration.zero : l.time - offset, l.text),
    ]..sort((a, b) => a.time.compareTo(b.time));
    return Lyrics.synced(shifted, source: source);
  }

  final plain = plainLines.join('\n').trim();
  return plain.isEmpty ? null : Lyrics.plain(plain, source: source);
}
