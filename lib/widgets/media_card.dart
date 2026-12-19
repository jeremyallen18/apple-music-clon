import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/theme_colors.dart';
import 'pressable.dart';

/// Portada con título y subtítulo debajo, para las filas horizontales.
/// El que la usa entrega [cover] ya del ancho [width].
class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.cover,
    required this.title,
    required this.width,
    this.subtitle,
    this.onTap,
    this.onLongPress,
    this.centered = false,
  });

  final Widget cover;
  final String title;
  final String? subtitle;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Texto centrado bajo la portada (artistas).
  final bool centered;

  static const _titleStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.3, letterSpacing: -0.1);
  static const _subtitleStyle = TextStyle(fontSize: 13, height: 1.3);

  /// Alto total de una tarjeta de ancho [width], con el tamaño de letra del usuario.
  static double heightFor(BuildContext context, double width, {bool withSubtitle = true}) {
    final scaler = MediaQuery.textScalerOf(context);
    final title = scaler.scale(14) * 1.3;
    final subtitle = withSubtitle ? scaler.scale(13) * 1.3 : 0;
    return width + 8 + title + subtitle + 6;
  }

  @override
  Widget build(BuildContext context) {
    final align = centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centered ? TextAlign.center : TextAlign.start;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: subtitle == null ? title : '$title, $subtitle',
      child: SizedBox(
        width: width,
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: align,
            children: [
              cover,
              const SizedBox(height: 8),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: textAlign, style: _titleStyle),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: textAlign,
                  style: _subtitleStyle.copyWith(color: context.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila horizontal de tarjetas que se desplaza de lado.
class Shelf extends StatelessWidget {
  const Shelf({
    super.key,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.spacing = 14,
  });

  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: itemCount,
        separatorBuilder: (_, __) => SizedBox(width: spacing),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

/// Título de una sección. Si se puede abrir, muestra una flecha y todo el título se puede tocar.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.onTap,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 28, 20, 12),
  });

  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.title2),
        ),
        if (onTap != null) Icon(Icons.chevron_right_rounded, size: 26, color: context.textFaint),
      ],
    );
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                header: true,
                child: onTap == null ? heading : Pressable(onTap: onTap, scale: 0.98, child: heading),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
