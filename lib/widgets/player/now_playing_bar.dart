import 'package:flutter/material.dart';

import '../../screens/youtube/now_playing_screen.dart';
import '../../services/app_services.dart';
import '../../utils/theme_colors.dart';
import '../frosted_bar.dart';
import '../music/net_artwork.dart';

/// La última canción de YouTube, sobre la barra de navegación. No tiene
/// botón de reproducir: el video solo suena con el reproductor visible, así
/// que al tocarla se vuelve a abrir "Reproduciendo".
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, this.standalone = false});

  /// Sola al pie de una pantalla, con su propio fondo (como MiniPlayer).
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: playbackQueue,
      builder: (context, _) {
        final track = playbackQueue.current;
        if (track == null) return const SizedBox.shrink();
        final dark = context.isDark;
        final card = Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Semantics(
              button: true,
              label: 'Última canción: ${track.title}. Abrir el reproductor',
              excludeSemantics: true,
              child: Material(
                color: dark ? const Color(0xff2a2a2d) : Colors.white,
                elevation: dark ? 0 : 3,
                shadowColor: Colors.black26,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: dark ? BorderSide(color: Colors.white.withValues(alpha: 0.06), width: 0.5) : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => NowPlayingScreen.open(context, autoPlay: false),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: Row(
                      children: [
                        NetArtwork(thumbnails: track.thumbnails, size: 44, radius: 8),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25)),
                              Text('En pausa · Toca para abrir el reproductor',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, height: 1.3, color: context.textMuted)),
                            ],
                          ),
                        ),
                        Icon(Icons.smart_display_rounded, color: context.textMuted),
                        const SizedBox(width: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        if (!standalone) return Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: card);
        return FrostedBar(
          child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(8), child: card)),
        );
      },
    );
  }
}
