import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/theme_colors.dart';

/// Línea fina bajo el texto de una fila (empieza donde empieza el texto).
BoxDecoration rowSeparator(BuildContext context, {bool show = true}) => BoxDecoration(
      border: show ? Border(bottom: BorderSide(color: context.separator, width: 0.5)) : null,
    );

/// Fila que abre algo: portada o ícono, título, subtítulo y una flecha.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.showChevron = true,
    this.separator = true,
    this.leadingSize = 56,
    this.titleStyle,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool showChevron;
  final bool separator;

  /// Alto de [leading]: la fila mide al menos esto más un margen.
  final double leadingSize;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 20),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: DecoratedBox(
                decoration: rowSeparator(context, show: separator),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: leadingSize + 16),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12, top: 8, bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle ?? AppText.body),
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
                        if (trailing != null) trailing!,
                        if (showChevron)
                          Icon(Icons.chevron_right_rounded, size: 22, color: context.textFaint),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ícono blanco sobre un cuadrado de color, como en los ajustes de iOS.
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, required this.color, this.size = 30});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.24)),
      child: Icon(icon, color: Colors.white, size: size * 0.62),
    );
  }
}

/// Cuadrado gris con un ícono, en lugar de una portada (carpetas, "Nueva lista").
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 56, this.color, this.background});

  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background ?? context.fill, borderRadius: BorderRadius.circular(8)),
      child: Icon(icon, size: size * 0.46, color: color ?? context.accent),
    );
  }
}
