import 'package:flutter/material.dart';

import '../services/animation_settings.dart';
import '../utils/theme_colors.dart';

/// Encoge un poco lo que contiene mientras se mantiene presionado.
/// No consume los toques: el botón que contiene funciona igual.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.88});

  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!animations.allows(AnimationKind.controls)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: Duration(milliseconds: _pressed ? 90 : 220),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Zona que se puede tocar (y mantener presionada) y que se encoge al tocarla:
/// portadas de álbumes, artistas y listas.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final animate = animations.allows(AnimationKind.controls);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                _set(false);
                Feedback.forLongPress(context);
                widget.onLongPress!();
              },
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        child: AnimatedScale(
          scale: _pressed && animate ? widget.scale : 1,
          duration: Duration(milliseconds: _pressed ? 100 : 240),
          curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
          child: AnimatedOpacity(
            opacity: _pressed ? 0.8 : 1,
            duration: Duration(milliseconds: _pressed ? 60 : 200),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Botón ancho con relleno gris y el ícono y el texto en el color de acento,
/// como "Reproducir" y "Aleatorio".
class ActionButton extends StatelessWidget {
  const ActionButton({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      scale: 0.96,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: context.fill,
          foregroundColor: context.accent,
          disabledBackgroundColor: context.fill,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: Icon(icon, size: 22),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Botón redondo pequeño con relleno gris (buscar, más opciones…).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 36,
    this.color,
    this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: size * 0.56,
      style: IconButton.styleFrom(
        backgroundColor: background ?? context.fill,
        foregroundColor: color ?? context.accent,
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon),
    );
  }
}
