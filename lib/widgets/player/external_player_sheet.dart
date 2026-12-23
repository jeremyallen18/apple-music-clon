import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/app_services.dart';
import '../../services/playback/external_playback.dart';
import '../../utils/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/theme_colors.dart';
import '../app_sheet.dart';

/// Portada de lo que suena en otra app, o un ícono si no la informa.
class ExternalArtwork extends StatelessWidget {
  const ExternalArtwork({super.key, required this.session, required this.size, this.radius = 8});

  final ExternalSession session;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bytes = session.artwork;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: bytes == null
            ? ColoredBox(
                color: context.textFaint.withValues(alpha: 0.2),
                child: Icon(Icons.music_note_rounded, size: size * 0.45, color: context.textMuted),
              )
            : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

/// Panel con lo que suena en Brave o YouTube Music y sus controles.
Future<void> showExternalPlayerSheet(BuildContext context) =>
    showAppSheet<void>(context, builder: (_) => const _ExternalPlayer());

class _ExternalPlayer extends StatefulWidget {
  const _ExternalPlayer();

  @override
  State<_ExternalPlayer> createState() => _ExternalPlayerState();
}

class _ExternalPlayerState extends State<_ExternalPlayer> {
  Timer? _tick;
  double? _dragging;

  @override
  void initState() {
    super.initState();
    // La app externa solo avisa al cambiar de estado: el avance se estima aquí.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _dragging == null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: externalPlayback,
      builder: (context, _) {
        final s = externalPlayback.session;
        if (s == null) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(24, 32, 24, 48),
            child: Text('Ya no hay nada sonando.', textAlign: TextAlign.center),
          );
        }
        final duration = s.duration;
        final position = s.positionAt(DateTime.now());
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExternalArtwork(session: s, size: 220, radius: 14),
                const SizedBox(height: 20),
                Text(s.title ?? 'Sin título',
                    maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: AppText.title3),
                if (s.artist != null) ...[
                  const SizedBox(height: 4),
                  Text(s.artist!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.callout.copyWith(color: context.textSecondary)),
                ],
                const SizedBox(height: 4),
                Text('Sonando en ${s.appName}', style: AppText.footnote.copyWith(color: context.textMuted)),
                const SizedBox(height: 12),
                if (duration != null) ...[
                  Slider(
                    value:
                        (_dragging ?? position.inMilliseconds.toDouble()).clamp(0, duration.inMilliseconds.toDouble()),
                    max: duration.inMilliseconds.toDouble(),
                    onChanged: s.canSeek ? (v) => setState(() => _dragging = v) : null,
                    onChangeEnd: (v) {
                      setState(() => _dragging = null);
                      externalPlayback.seekTo(Duration(milliseconds: v.round()));
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(formatDuration(Duration(milliseconds: (_dragging ?? position.inMilliseconds).round())),
                            style: AppText.caption.copyWith(color: context.textMuted)),
                        Text(formatDuration(duration), style: AppText.caption.copyWith(color: context.textMuted)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                ExternalControls(session: s, iconSize: 44),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: externalPlayback.openApp,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text('Abrir ${s.appName}'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Anterior, reproducir o pausar y siguiente.
class ExternalControls extends StatelessWidget {
  const ExternalControls({super.key, required this.session, this.iconSize = 30, this.compact = false});

  final ExternalSession session;
  final double iconSize;

  /// En la barra inferior: sin "anterior".
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact)
          IconButton(
            tooltip: 'Anterior',
            iconSize: iconSize,
            onPressed: session.canPrevious ? externalPlayback.previous : null,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
        IconButton(
          tooltip: session.playing ? 'Pausar' : 'Reproducir',
          iconSize: compact ? iconSize : iconSize * 1.3,
          onPressed: externalPlayback.togglePlay,
          icon: Icon(session.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        IconButton(
          tooltip: 'Siguiente',
          iconSize: iconSize,
          onPressed: session.canNext ? externalPlayback.next : null,
          icon: const Icon(Icons.skip_next_rounded),
        ),
      ],
    );
  }
}

/// Explica el permiso y abre Ajustes para darlo.
Future<void> requestExternalControlAccess(BuildContext context) async {
  final app = externalPlayback.handedOffTo ?? 'Brave';
  final open = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Controlar la reproducción desde aquí'),
      content: Text(
        'Para ver y controlar lo que suena en $app, Android pide activar el "acceso a notificaciones" '
        'para esta app. Solo se usa para la reproducción de Brave y YouTube Music; '
        'la app no lee tus notificaciones.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Ahora no')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Abrir ajustes')),
      ],
    ),
  );
  if (open == true) await externalPlayback.openAccessSettings();
}
