/// Miniaturas que entrega YouTube en varios tamaños. Cualquiera puede faltar.
class Thumbnails {
  const Thumbnails({this.small, this.medium, this.large});

  /// Unos 120 px de ancho (default).
  final String? small;

  /// Unos 320 px de ancho (medium).
  final String? medium;

  /// 480 px o más (high, standard o maxres).
  final String? large;

  static const empty = Thumbnails();

  bool get isEmpty => small == null && medium == null && large == null;

  /// La URL más adecuada para mostrar a [logicalWidth] puntos con [pixelRatio].
  String? best(double logicalWidth, {double pixelRatio = 3}) {
    final px = logicalWidth * pixelRatio;
    if (px <= 120) return small ?? medium ?? large;
    if (px <= 320) return medium ?? large ?? small;
    return large ?? medium ?? small;
  }

  /// Lee el objeto `snippet.thumbnails` de la YouTube Data API.
  factory Thumbnails.fromApi(Object? json) {
    if (json is! Map) return empty;
    String? url(String key) {
      final t = json[key];
      return t is Map ? t['url'] as String? : null;
    }

    return Thumbnails(
      small: url('default'),
      medium: url('medium'),
      large: url('maxres') ?? url('standard') ?? url('high'),
    );
  }

  Map<String, Object?> toJson() => {
        if (small != null) 's': small,
        if (medium != null) 'm': medium,
        if (large != null) 'l': large,
      };

  factory Thumbnails.fromJson(Object? json) {
    if (json is! Map) return empty;
    return Thumbnails(small: json['s'] as String?, medium: json['m'] as String?, large: json['l'] as String?);
  }
}
