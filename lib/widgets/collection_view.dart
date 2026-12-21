import 'dart:math';

import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import 'frosted_bar.dart';
import 'mini_player.dart';
import 'pressable.dart';

/// Pantalla de una colección (álbum, artista, lista, carpeta): una cabecera
/// grande que se desplaza con el contenido y una barra superior que se vuelve
/// translúcida al desplazarse y muestra el título al pasar la cabecera.
class CollectionScaffold extends StatefulWidget {
  const CollectionScaffold({
    super.key,
    required this.title,
    required this.slivers,
    this.actions = const [],
    this.revealOffset = 240,
    this.bottomBar = const MiniPlayer(standalone: true),
  });

  final String title;
  final List<Widget> slivers;
  final List<Widget> actions;

  /// Barra al pie: el mini reproductor de la música del dispositivo, o la
  /// barra del reproductor de YouTube en las pantallas de YouTube.
  final Widget bottomBar;

  /// Desplazamiento a partir del cual el título aparece en la barra superior
  /// (cuando el título de la cabecera ya pasó por debajo).
  final double revealOffset;

  @override
  State<CollectionScaffold> createState() => _CollectionScaffoldState();
}

class _CollectionScaffoldState extends State<CollectionScaffold> {
  final _offset = ValueNotifier<double>(0);

  /// Fija: si cambiara en cada reconstrucción, las barras se volverían a armar.
  final _backdropKey = BackdropKey();

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // La barra superior y el mini reproductor comparten el desenfoque (ver FrostedBar).
    return BackdropGroup(backdropKey: _backdropKey, child: _scaffold(context));
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ValueListenableBuilder<double>(
          valueListenable: _offset,
          builder: (context, offset, _) {
            final bar = (offset / 24).clamp(0.0, 1.0);
            final title = ((offset - widget.revealOffset) / 40).clamp(0.0, 1.0);
            return FrostedBar(
              opacity: bar,
              topLine: false,
              bottomLine: true,
              child: AppBar(
                backgroundColor: Colors.transparent,
                title: Opacity(
                  opacity: title,
                  child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                actions: [...widget.actions, const SizedBox(width: 4)],
              ),
            );
          },
        ),
      ),
      body: Builder(builder: (context) {
        // Con la barra superior y el mini reproductor encima, el contenido
        // deja su espacio arriba y abajo.
        final padding = MediaQuery.paddingOf(context);
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          // En horizontal deja libres la cámara y la barra del sistema a los costados.
          child: SafeSides(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: SizedBox(height: padding.top)),
                ...widget.slivers,
                SliverToBoxAdapter(child: SizedBox(height: padding.bottom + 24)),
              ],
            ),
          ),
        );
      }),
      bottomNavigationBar: widget.bottomBar,
    );
  }
}

/// Lado de la portada de una colección. En vertical es una parte del ancho
/// ([widthFactor]); en horizontal depende del alto, para que la cabecera
/// quepa junto con las primeras canciones.
double collectionCoverSize(BuildContext context, {required double widthFactor, required double max}) {
  final size = MediaQuery.sizeOf(context);
  return min(context.isLandscape ? size.height * 0.42 : size.width * widthFactor, max);
}

/// Desplazamiento a partir del cual el título de la cabecera ya pasó bajo la
/// barra superior: debajo de la portada en vertical, a su lado en horizontal.
double collectionRevealOffset(BuildContext context, double cover) => context.isLandscape ? cover * 0.3 : cover + 30;

/// Cabecera de una colección: portada, título, subtítulo (que se puede tocar),
/// detalles y los botones de reproducir.
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    super.key,
    required this.cover,
    required this.title,
    this.subtitle,
    this.onSubtitleTap,
    this.details,
    this.buttons,
    this.below,
  });

  final Widget cover;
  final String title;
  final String? subtitle;
  final VoidCallback? onSubtitleTap;
  final String? details;
  final Widget? buttons;

  /// Algo más bajo los botones (avisos, acciones).
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    // En horizontal la portada va a la izquierda y los datos a su lado:
    // así la lista de canciones se ve sin tener que desplazarse.
    final wide = context.isLandscape;
    final align = wide ? TextAlign.start : TextAlign.center;
    final subtitleText = subtitle == null
        ? null
        : Text(
            subtitle!,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.title3.copyWith(
              fontWeight: FontWeight.w500,
              color: onSubtitleTap == null ? context.textSecondary : context.accent,
            ),
          );
    final info = <Widget>[
      Semantics(
        header: true,
        child: Text(
          title,
          textAlign: align,
          style: AppText.title2.copyWith(fontSize: 22),
        ),
      ),
      if (subtitleText != null) ...[
        const SizedBox(height: 4),
        onSubtitleTap == null ? subtitleText : Pressable(onTap: onSubtitleTap, scale: 0.97, child: subtitleText),
      ],
      if (details != null && details!.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          details!,
          textAlign: align,
          style: AppText.footnote.copyWith(color: context.textMuted, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        ),
      ],
      if (buttons != null) ...[
        const SizedBox(height: 18),
        // En pantallas anchas los botones no se estiran de lado a lado.
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: buttons!),
      ],
      if (below != null) below!,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: wide
          ? Row(
              children: [
                cover,
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: info,
                  ),
                ),
              ],
            )
          : Column(children: [cover, const SizedBox(height: 18), ...info]),
    );
  }
}

/// Portada grande con sombra para la cabecera de una colección.
class CoverShadow extends StatelessWidget {
  const CoverShadow({super.key, required this.child, this.radius = 12, this.circle = false});

  final Widget child;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.5 : 0.18),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      // Recorta a la misma forma de la sombra, aunque la imagen venga cuadrada.
      child: circle ? ClipOval(child: child) : ClipRRect(borderRadius: BorderRadius.circular(radius), child: child),
    );
  }
}

/// Nota al pie de una colección ("12 canciones, 45 minutos").
class CollectionFooter extends StatelessWidget {
  const CollectionFooter(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(text, style: AppText.footnote.copyWith(color: context.textMuted)),
    );
  }
}
