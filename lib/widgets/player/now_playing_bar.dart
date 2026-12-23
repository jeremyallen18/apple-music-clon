import 'package:flutter/material.dart';

import '../../screens/youtube/now_playing_screen.dart';
import '../../services/app_services.dart';
import '../../utils/theme_colors.dart';
import '../frosted_bar.dart';
import '../music/net_artwork.dart';
import 'external_player_sheet.dart';

/// Sobre la barra de navegación, en este orden:
/// - lo que suena en Brave o YouTube Music, con sus controles;
/// - si se pasó una canción a esas apps sin permiso para controlarlas, la oferta de darlo;
/// - la última canción de YouTube de la app. Esa no tiene botón de reproducir:
///   el video solo suena con el reproductor visible, así que al tocarla se
///   vuelve a abrir "Reproduciendo".
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, this.standalone = false});

  /// Sola al pie de una pantalla, con su propio fondo (como MiniPlayer).
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([playbackQueue, externalPlayback]),
      builder: (context, _) {
        final card = _content(context);
        if (card == null) return const SizedBox.shrink();
        if (!standalone) return Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: card);
        return FrostedBar(
          child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(8), child: card)),
        );
      },
    );
  }

  Widget? _content(BuildContext context) {
    final external = externalPlayback.session;
    if (external != null) {
      return _BarCard(
        label: '${external.title ?? 'Reproducción'} en ${external.appName}. Abrir los controles',
        onTap: () => showExternalPlayerSheet(context),
        leading: ExternalArtwork(session: external, size: 44),
        title: external.title ?? 'Reproduciendo',
        subtitle: [if (external.artist != null) external.artist!, 'En ${external.appName}'].join(' · '),
        trailing: ExternalControls(session: external, compact: true),
      );
    }
    final handedOff = externalPlayback.handedOffTo;
    if (handedOff != null && !externalPlayback.hasAccess) {
      return _BarCard(
        label: 'Sonando en $handedOff. Permitir controlarlo desde aquí',
        onTap: () => requestExternalControlAccess(context),
        leading: const SizedBox.square(dimension: 44, child: Icon(Icons.tune_rounded)),
        title: 'Sonando en $handedOff',
        subtitle: 'Toca para controlarlo desde aquí',
        trailing: IconButton(
          tooltip: 'Descartar',
          onPressed: externalPlayback.dismissHandOff,
          icon: const Icon(Icons.close_rounded),
        ),
      );
    }
    final track = playbackQueue.current;
    if (track == null) return null;
    return _BarCard(
      label: 'Última canción: ${track.title}. Abrir el reproductor',
      onTap: () => NowPlayingScreen.open(context, autoPlay: false),
      leading: NetArtwork(thumbnails: track.thumbnails, size: 44, radius: 8),
      title: track.title,
      subtitle: 'En pausa · Toca para abrir el reproductor',
      trailing: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Icon(Icons.smart_display_rounded, color: context.textMuted),
      ),
    );
  }
}

class _BarCard extends StatelessWidget {
  const _BarCard({
    required this.label,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String label;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Material(
          color: dark ? const Color(0xff2a2a2d) : Colors.white,
          elevation: dark ? 0 : 3,
          shadowColor: Colors.black26,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: dark ? BorderSide(color: Colors.white.withValues(alpha: 0.06), width: 0.5) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          leading,
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25)),
                                Text(subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, height: 1.3, color: context.textMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
