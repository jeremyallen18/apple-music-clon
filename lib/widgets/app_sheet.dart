import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/theme_colors.dart';

/// Hoja inferior de la app: se ajusta a su contenido, no pasa bajo la barra de
/// estado y, si no cabe, se desplaza.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder, Color? backgroundColor}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: backgroundColor,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 8),
        child: builder(sheetContext),
      ),
    ),
  );
}

/// Encabezado de una hoja: título, subtítulo y, opcionalmente, una portada.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle, this.leading});

  final String title;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.title3),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.subhead.copyWith(color: context.textMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Acción de una hoja: ícono y texto en una fila amplia y fácil de tocar.
class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.destructive = false,
    this.highlighted = false,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  /// Muestra el ícono y el texto en el color de acento (opción elegida).
  final bool highlighted;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    final textColor = destructive
        ? error
        : highlighted
            ? context.accent
            : null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 24, color: iconColor ?? textColor ?? context.textSecondary),
              const SizedBox(width: 18),
              Expanded(child: Text(label, style: AppText.body.copyWith(color: textColor))),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// Línea que separa grupos de acciones dentro de una hoja.
class SheetDivider extends StatelessWidget {
  const SheetDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 12, thickness: 0.5, indent: 20, endIndent: 20, color: context.separator);
}
