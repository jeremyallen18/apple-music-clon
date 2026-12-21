import 'package:flutter/material.dart';

import '../../models/music_track.dart';
import '../../services/app_services.dart';
import '../../services/home_picks.dart';
import '../../utils/app_theme.dart';
import '../../utils/layout.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/common/status_views.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_card.dart';
import '../../widgets/music/track_tile.dart';
import 'now_playing_screen.dart';
import 'youtube_widgets.dart';

/// Inicio: saludo y accesos a la biblioteca de YouTube. Solo muestra datos
/// reales de la cuenta (no hay recomendaciones: la API oficial no las ofrece).
class YouTubeHomeScreen extends StatelessWidget {
  const YouTubeHomeScreen({super.key, required this.onOpenLibrary});

  /// Ir a la pestaña Biblioteca.
  final VoidCallback onOpenLibrary;

  static const _days = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([youtubeLibrary, auth]),
        builder: (context, _) {
          final library = youtubeLibrary.library;
          final recent = youtubeLibrary.recentTracks;
          final liked = library.likedPlaylist;
          final likedTracks = liked == null
              ? const <MusicTrack>[]
              : youtubeLibrary.tracksState(liked.playlistId).cached?.tracks ?? const <MusicTrack>[];
          final loading = !youtubeLibrary.loaded || (library.isEmpty && youtubeLibrary.syncing);
          final empty = !loading && library.isEmpty && recent.isEmpty;
          const card = 150.0;
          const artist = 112.0;

          return RefreshIndicator(
            edgeOffset: padding.top,
            onRefresh: () => syncWithFeedback(ScaffoldMessenger.of(context)),
            child: SafeSides(
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: padding.top)),
                  SliverToBoxAdapter(child: _greeting(context)),
                  const SliverToBoxAdapter(child: SyncStatusLine()),
                  if (loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: LoadingView(message: 'Cargando biblioteca'),
                    )
                  else if (empty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: youtubeLibrary.syncError != null
                          ? ErrorView(
                              error: youtubeLibrary.syncError!,
                              onRetry: () => syncWithFeedback(ScaffoldMessenger.of(context)),
                            )
                          : EmptyState(
                              icon: Icons.library_music_outlined,
                              title: 'Tu biblioteca está vacía',
                              message: 'Cuando tengas listas, "Me gusta" o suscripciones en YouTube, aparecerán aquí.',
                              actions: [
                                FilledButton(onPressed: onOpenLibrary, child: const Text('Ir a la biblioteca')),
                              ],
                            ),
                    )
                  else
                    SliverList.list(
                      children: [
                        if (recent.isNotEmpty) ...[
                          const SectionHeader(title: 'Reproducido recientemente'),
                          Shelf(
                            height: MediaCard.heightFor(context, card),
                            itemCount: recent.length,
                            itemBuilder: (context, i) => TrackCard(
                              tracks: recent,
                              index: i,
                              size: card,
                              contextTitle: 'Reproducido recientemente',
                            ),
                          ),
                        ],
                        if (library.playlists.isNotEmpty) ...[
                          SectionHeader(title: 'Tus listas', onTap: onOpenLibrary),
                          Shelf(
                            height: MediaCard.heightFor(context, card),
                            itemCount: library.playlists.length,
                            itemBuilder: (context, i) => PlaylistCard(playlist: library.playlists[i], size: card),
                          ),
                        ],
                        if (liked != null && likedTracks.isNotEmpty) ...[
                          SectionHeader(title: 'Me gusta', onTap: () => openPlaylist(context, liked)),
                          for (var i = 0; i < likedTracks.length && i < HomePicks.songLimit; i++)
                            TrackTile(
                              tracks: likedTracks,
                              index: i,
                              separator: i < HomePicks.songLimit - 1 && i < likedTracks.length - 1,
                              onPlay: (tracks, index) =>
                                  NowPlayingScreen.play(context, tracks, index, contextTitle: 'Me gusta'),
                            ),
                        ],
                        if (library.subscriptions.isNotEmpty) ...[
                          const SectionHeader(title: 'Suscripciones'),
                          Shelf(
                            height: MediaCard.heightFor(context, artist, withSubtitle: false),
                            itemCount: library.subscriptions.length,
                            itemBuilder: (context, i) => ArtistCircle(artist: library.subscriptions[i], size: artist),
                          ),
                        ],
                        SizedBox(height: padding.bottom + 24),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _greeting(BuildContext context) {
    final now = DateTime.now();
    final name = auth.user?.firstName;
    final greeting = greetingFor(now);
    final date = '${_days[now.weekday - 1]}, ${now.day} de ${_months[now.month - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  date.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.eyebrow.copyWith(color: context.textMuted),
                ),
              ),
              AccountAvatar(user: auth.user),
            ],
          ),
          Semantics(
            header: true,
            child: Text(name == null ? greeting : '$greeting, $name', style: AppText.largeTitle),
          ),
        ],
      ),
    );
  }
}
