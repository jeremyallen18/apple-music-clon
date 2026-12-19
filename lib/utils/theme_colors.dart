import 'package:flutter/material.dart';

/// Tonos de texto, rellenos y fondos que funcionan en modo claro y oscuro.
extension ThemeColors on BuildContext {
  ThemeData get _theme => Theme.of(this);
  Color get _onSurface => _theme.colorScheme.onSurface;

  bool get isDark => _theme.brightness == Brightness.dark;

  /// Color de acento (rojo) con buen contraste sobre el fondo actual.
  Color get accent => _theme.colorScheme.primary;

  /// Texto secundario (artista, duración…).
  Color get textSecondary => _onSurface.withValues(alpha: 0.7);
  Color get textMuted => _onSurface.withValues(alpha: 0.6);
  Color get textSubtle => _onSurface.withValues(alpha: 0.54);

  /// Detalles poco importantes (flechas, notas al pie).
  Color get textFaint => _onSurface.withValues(alpha: 0.38);

  /// Relleno muy suave para resaltar algo sobre el fondo.
  Color get overlay => _onSurface.withValues(alpha: 0.08);

  /// Relleno gris translúcido de botones, campos y pistas de barras.
  Color get fill => isDark ? const Color(0x3d767680) : const Color(0x1f767680);

  /// Línea fina que separa filas.
  Color get separator => _theme.colorScheme.outlineVariant;

  /// Fondo de una portada que falta.
  Color get placeholder => isDark ? const Color(0xff2c2c2e) : const Color(0xffe5e5ea);

  /// Fondo de las pantallas de ajustes, con grupos de filas en tarjetas.
  Color get groupedBackground => isDark ? Colors.black : const Color(0xfff2f2f7);

  /// Fondo de cada grupo de filas en las pantallas de ajustes.
  Color get groupedCard => isDark ? const Color(0xff1c1c1e) : Colors.white;

  /// Tinte de las barras translúcidas (mini reproductor, navegación).
  Color get barTint => isDark ? const Color(0xcc161618) : const Color(0xd9f7f7f8);
}
