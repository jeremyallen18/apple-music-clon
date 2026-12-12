import 'package:flutter/material.dart';

/// Tonos de texto e íconos que funcionan en modo claro y oscuro:
/// el color del texto principal del tema con distinta opacidad.
extension ThemeColors on BuildContext {
  Color get _onSurface => Theme.of(this).colorScheme.onSurface;

  /// Texto secundario (artista, duración…).
  Color get textSecondary => _onSurface.withValues(alpha: 0.7);
  Color get textMuted => _onSurface.withValues(alpha: 0.6);
  Color get textSubtle => _onSurface.withValues(alpha: 0.54);

  /// Detalles poco importantes (flechas, notas al pie).
  Color get textFaint => _onSurface.withValues(alpha: 0.38);

  /// Relleno suave para tarjetas, campos y pistas de barras.
  Color get overlay => _onSurface.withValues(alpha: 0.08);

  /// Fondo de una portada que falta.
  Color get placeholder => Theme.of(this).colorScheme.surfaceContainerHighest;
}
