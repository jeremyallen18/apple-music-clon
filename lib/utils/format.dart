/// Formatea una duración como m:ss o h:mm:ss.
String formatDuration(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

const _accents = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ç': 'c'
};

/// [_accents] por unidad de código UTF-16 (todas son de un solo carácter).
final _accentCodes = {
  for (final e in _accents.entries) e.key.codeUnitAt(0): e.value.codeUnitAt(0),
};

/// Clave para ordenar alfabéticamente: minúsculas y sin acentos ("Ánimo" junto a "animo").
/// Se usa dentro de los ordenamientos, así que evita crear objetos si no hay acentos.
String sortKey(String text) {
  final lower = text.toLowerCase();
  List<int>? codes;
  for (var i = 0; i < lower.length; i++) {
    final c = lower.codeUnitAt(i);
    if (c < 0xC0) continue; // Ningún acento está antes de 'À'.
    final plain = _accentCodes[c];
    if (plain == null) continue;
    (codes ??= lower.codeUnits.toList())[i] = plain;
  }
  return codes == null ? lower : String.fromCharCodes(codes);
}

/// Clave para ordenar en español: como [sortKey], pero con la "ñ" entre la "n"
/// y la "o" (por su código iría después de la "z"). Solo sirve para ordenar;
/// para buscar texto se usa [sortKey], que conserva la "ñ".
String orderKey(String text) {
  final key = sortKey(text);
  return key.contains('ñ') ? key.replaceAll('ñ', 'n\uFFFF') : key;
}

/// "1 canción", "12 canciones" (o con otras palabras).
String countLabel(int n, [String one = 'canción', String many = 'canciones']) => '$n ${n == 1 ? one : many}';

/// Duración total legible: "45 minutos", "1 h 12 min".
String totalDurationLabel(Duration d) {
  final minutes = d.inMinutes;
  if (minutes < 60) return countLabel(minutes, 'minuto', 'minutos');
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}
