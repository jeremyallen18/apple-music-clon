import 'package:flutter/material.dart';

import '../../models/music_track.dart';
import '../../services/app_services.dart';
import '../../utils/app_theme.dart';
import '../../utils/format.dart';
import '../../utils/theme_colors.dart';
import '../list_rows.dart';
import 'net_artwork.dart';

/// Fila de una canción de YouTube. Al tocarla abre el reproductor con
/// [tracks] desde [index]. Las que no se pueden reproducir se ven atenuadas.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.tracks,
    required this.index,
    required this.onPlay,
    this.separator = true,
  });

  final List<MusicTrack> tracks;
  final int index;

  /// Abre el reproductor con la cola elegida (lo resuelve la pantalla que la contiene).
  final void Function(List<MusicTrack> tracks, int index) onPlay;
  final bool separator;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: playbackQueue,
      builder: (context, _) => _tile(context, playbackQueue.current?.videoId),
    );
  }

  Widget _tile(BuildContext context, String? currentVideo) {
    final track = tracks[index];
    final isCurrent = track.videoId == currentVideo;
    final playable = track.isPlayable;
    final accent = context.accent;
    final sub = playable ? track.artistLabel : _unavailableLabel(track);
    const tabular = [FontFeature.tabularFigures()];

    return Opacity(
      opacity: playable ? 1 : 0.45,
      child: InkWell(
        onTap: () => onPlay(tracks, index),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 20),
          child: Row(
            children: [
              NetArtwork(thumbnails: track.thumbnails, size: 48, radius: 6),
              const SizedBox(width: 14),
              Expanded(
                child: DecoratedBox(
                  decoration: rowSeparator(context, show: separator),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(top: 6, bottom: 6, end: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.body.copyWith(
                                    color: isCurrent ? accent : null,
                                    fontWeight: isCurrent ? FontWeight.w600 : null,
                                  ),
                                ),
                                if (sub != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.subhead.copyWith(color: context.textMuted),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (track.duration != null && playable)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(start: 8),
                              child: Text(
                                formatDuration(track.duration!),
                                style: AppText.footnote.copyWith(color: context.textFaint, fontFeatures: tabular),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _unavailableLabel(MusicTrack track) => switch (track.availability) {
        TrackAvailability.notEmbeddable => 'Solo se puede ver en YouTube',
        _ => 'No disponible',
      };
}
