import 'package:flutter/material.dart';

import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../services/app_services.dart';
import '../../utils/app_theme.dart';
import '../../utils/layout.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/common/status_views.dart';
import '../../widgets/list_rows.dart';
import '../../widgets/media_card.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/player/now_playing_bar.dart';
import '../home_shell.dart';
import 'youtube_widgets.dart';

/// Biblioteca de YouTube: listas propias, "Me gusta", suscripciones y el
/// acceso a la música del dispositivo.
class YouTubeLibraryScreen extends StatelessWidget {
  const YouTubeLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: youtubeLibrary,
        builder: (context, _) {
          final library = youtubeLibrary.library;
          final liked = library.likedPlaylist;
          final error = youtubeLibrary.syncError;
          const card = 160.0;
          return RefreshIndicator(
            edgeOffset: padding.top,
            onRefresh: () => syncWithFeedback(ScaffoldMessenger.of(context)),
            child: SafeSides(
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: padding.top)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: const Text('Biblioteca', style: AppText.largeTitle),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Sincronizar biblioteca',
                            icon: const Icon(Icons.sync_rounded),
                            onPressed:
                                youtubeLibrary.syncing ? null : () => syncWithFeedback(ScaffoldMessenger.of(context)),
                          ),
                          AccountAvatar(user: auth.user),
                        ],
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SyncStatusLine()),
                  if (error != null && !youtubeLibrary.syncing)
                    SliverToBoxAdapter(
                      child: InlineNotice(
                        icon: Icons.cloud_off_rounded,
                        text: error.message,
                        action: TextButton(
                          onPressed: () => syncWithFeedback(ScaffoldMessenger.of(context)),
                          child: const Text('Reintentar'),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  SliverList.list(
                    children: [
                      NavRow(
                        leading: const RowIcon(Icons.queue_music_rounded, color: Color(0xfffc3c44)),
                        leadingSize: 30,
                        title: 'Listas de reproducción',
                        trailing: _count(context, library.playlists.length),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => const _PlaylistsScreen(),
                        )),
                      ),
                      if (liked != null)
                        NavRow(
                          leading: const RowIcon(Icons.thumb_up_alt_rounded, color: Color(0xff0a84ff)),
                          leadingSize: 30,
                          title: 'Me gusta',
                          onTap: () => openPlaylist(context, liked),
                        ),
                      NavRow(
                        leading: const RowIcon(Icons.subscriptions_rounded, color: Color(0xffff9f0a)),
                        leadingSize: 30,
                        title: 'Suscripciones',
                        trailing: _count(context, library.subscriptions.length),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => const _SubscriptionsScreen(),
                        )),
                      ),
                      NavRow(
                        leading: const RowIcon(Icons.phone_android_rounded, color: Color(0xff30d158)),
                        leadingSize: 30,
                        title: 'En este dispositivo',
                        subtitle: 'Archivos de música guardados en el teléfono',
                        separator: false,
                        onTap: () => Navigator.of(context).push(HomeShell.route()),
                      ),
                    ],
                  ),
                  if (!youtubeLibrary.loaded || (library.isEmpty && youtubeLibrary.syncing))
                    const SliverToBoxAdapter(child: LoadingView(message: 'Cargando biblioteca'))
                  else if (library.playlists.isNotEmpty) ...[
                    const SliverToBoxAdapter(child: SectionHeader(title: 'Tus listas')),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: card + 30,
                          mainAxisSpacing: 18,
                          crossAxisSpacing: 16,
                          childAspectRatio: card / MediaCard.heightFor(context, card),
                        ),
                        itemCount: library.playlists.length,
                        itemBuilder: (context, i) => LayoutBuilder(
                          builder: (context, c) => PlaylistCard(playlist: library.playlists[i], size: c.maxWidth),
                        ),
                      ),
                    ),
                  ] else if (youtubeLibrary.loaded && library.isEmpty && error == null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
                        child: Text(
                          'Todavía no tienes listas, "Me gusta" ni suscripciones en YouTube.',
                          textAlign: TextAlign.center,
                          style: AppText.callout.copyWith(color: context.textMuted),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(child: SizedBox(height: padding.bottom + 24)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget _count(BuildContext context, int n) => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Text('$n', style: AppText.callout.copyWith(color: context.textMuted)),
      );
}

/// Todas las listas propias.
class _PlaylistsScreen extends StatelessWidget {
  const _PlaylistsScreen();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: youtubeLibrary,
      builder: (context, _) {
        final lists = youtubeLibrary.library.playlists;
        return Scaffold(
          appBar: AppBar(title: const Text('Listas de reproducción')),
          bottomNavigationBar: const NowPlayingBar(standalone: true),
          body: lists.isEmpty
              ? const Center(child: _EmptyText('No tienes listas de reproducción en YouTube.'))
              : ListView.builder(
                  itemCount: lists.length,
                  itemBuilder: (context, i) => _PlaylistRow(playlist: lists[i], separator: i < lists.length - 1),
                ),
        );
      },
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.playlist, required this.separator});

  final MusicPlaylist playlist;
  final bool separator;

  @override
  Widget build(BuildContext context) {
    final private = playlist.isPrivate ?? false;
    return NavRow(
      leading: NetArtwork(thumbnails: playlist.thumbnails, size: 56, icon: Icons.queue_music_rounded),
      title: playlist.title,
      subtitle: [playlistSubtitle(playlist), if (private) 'Privada'].nonNulls.join(' · '),
      separator: separator,
      onTap: () => openPlaylist(context, playlist),
    );
  }
}

/// Canales a los que el usuario está suscrito.
class _SubscriptionsScreen extends StatelessWidget {
  const _SubscriptionsScreen();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: youtubeLibrary,
      builder: (context, _) {
        final subs = youtubeLibrary.library.subscriptions;
        return Scaffold(
          appBar: AppBar(title: const Text('Suscripciones')),
          bottomNavigationBar: const NowPlayingBar(standalone: true),
          body: subs.isEmpty
              ? const Center(child: _EmptyText('No estás suscrito a ningún canal.'))
              : ListView.builder(
                  itemCount: subs.length,
                  itemBuilder: (context, i) => _ChannelRow(artist: subs[i], separator: i < subs.length - 1),
                ),
        );
      },
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({required this.artist, required this.separator});

  final MusicArtist artist;
  final bool separator;

  @override
  Widget build(BuildContext context) => NavRow(
        leading: NetArtwork(thumbnails: artist.thumbnails, size: 52, circle: true, icon: Icons.person_rounded),
        leadingSize: 52,
        title: artist.name,
        separator: separator,
        onTap: () => openChannel(context, artist),
      );
}

class _EmptyText extends StatelessWidget {
  const _EmptyText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center, style: AppText.callout.copyWith(color: context.textMuted)),
      );
}
