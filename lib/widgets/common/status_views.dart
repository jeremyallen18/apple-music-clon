import 'package:flutter/material.dart';

import '../../services/app_error.dart';
import '../../utils/app_theme.dart';
import '../../utils/theme_colors.dart';
import '../empty_state.dart';

/// Indicador de carga con un texto debajo.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Cargando…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: AppText.callout.copyWith(color: context.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// Un error con su mensaje en español y, si se puede, "Reintentar".
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.title});

  final AppError error;
  final VoidCallback? onRetry;

  /// Título propio; por defecto, el mensaje del error.
  final String? title;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: switch (error.kind) {
        AppErrorKind.network => Icons.wifi_off_rounded,
        AppErrorKind.sessionExpired || AppErrorKind.missingPermissions => Icons.lock_outline_rounded,
        _ => Icons.error_outline_rounded,
      },
      title: title ?? error.message,
      message: title == null ? null : error.message,
      actions: [
        if (onRetry != null) FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
      ],
    );
  }
}

/// Aviso de una línea (por ejemplo, "Sin conexión: se muestran los datos guardados").
class InlineNotice extends StatelessWidget {
  const InlineNotice({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: context.fill, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.textMuted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppText.footnote.copyWith(color: context.textSecondary))),
          if (action != null) action!,
        ],
      ),
    );
  }
}
