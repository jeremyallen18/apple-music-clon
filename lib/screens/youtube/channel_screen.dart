import 'package:flutter/material.dart';

import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../services/app_error.dart';
import '../../services/app_services.dart';
import '../../utils/app_theme.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/collection_view.dart';
import '../../widgets/common/status_views.dart';
import '../../widgets/media_card.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/music/track_tile.dart';
import '../../widgets/player/now_playing_bar.dart';
import 'now_playing_screen.dart';
import 'youtube_widgets.dart';

/// Perfil de un canal (artista): sus videos más recientes y sus listas.
/// La YouTube Data API no ofrece los álbumes de YouTube Music; los canales
/// de artista suelen publicarlos como listas, y así aparecen aquí.
class ChannelScreen extends StatefulWidget {
  const ChannelScreen({super.key, required this.artist});

  final MusicArtist artist;

  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

class _ChannelScreenState extends State<ChannelScreen> {
  static const _recentLimit = 50;

  MusicArtist? _details;
  List<MusicTrack> _uploads = const [];
  List<MusicPlaylist> _playlists = const [];
  AppError? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final details = await youtubeMusic.channel(widget.artist.channelId);
      final uploadsId = details.uploadsPlaylistId;
      final results = await Future.wait([
        uploadsId == null
            ? Future.value(const <MusicTrack>[])
            : youtubeMusic.playlistTracks(uploadsId, maxItems: _recentLimit),
        youtubeMusic.channelPlaylists(details.channelId),
      ]);
      if (!mounted) return;
      setState(() {
        _details = details;
        _uploads = results[0] as List<MusicTrack>;
        _playlists = results[1] as List<MusicPlaylist>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppError.from(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final artist = _details ?? widget.artist;
    final cover = collectionCoverSize(context, widthFactor: 0.5, max: 220);
    const card = 150.0;
    return CollectionScaffold(
      title: artist.name,
      revealOffset: collectionRevealOffset(context, cover),
      bottomBar: const NowPlayingBar(standalone: true),
      slivers: [
        SliverToBoxAdapter(
          child: CollectionHeader(
            cover: CoverShadow(
              circle: true,
              child: NetArtwork(thumbnails: artist.thumbnails, size: cover, circle: true, icon: Icons.person_rounded),
            ),
            title: artist.name,
            details: artist.subscriberCount == null ? null : subscribersLabel(artist.subscriberCount!),
            buttons: _uploads.any((t) => t.isPlayable)
                ? FilledButton.icon(
                    onPressed: () =>
                        NowPlayingScreen.play(context, _uploads, 0, contextTitle: artist.name, shuffle: true),
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Aleatorio'),
                  )
                : null,
          ),
        ),
        if (_loading)
          const SliverFillRemaining(hasScrollBody: false, child: LoadingView(message: 'Cargando artista…'))
        else if (_error != null)
          SliverFillRemaining(hasScrollBody: false, child: ErrorView(error: _error!, onRetry: _load))
        else ...[
          if (_playlists.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionHeader(title: 'Listas de reproducción')),
            SliverToBoxAdapter(
              child: Shelf(
                height: MediaCard.heightFor(context, card),
                itemCount: _playlists.length,
                itemBuilder: (context, i) => PlaylistCard(playlist: _playlists[i], size: card),
              ),
            ),
          ],
          if (_uploads.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionHeader(title: 'Videos recientes')),
            SliverList.builder(
              itemCount: _uploads.length,
              itemBuilder: (context, i) => TrackTile(
                tracks: _uploads,
                index: i,
                separator: i < _uploads.length - 1,
                onPlay: (tracks, index) => NowPlayingScreen.play(context, tracks, index, contextTitle: artist.name),
              ),
            ),
          ],
          if (_playlists.isEmpty && _uploads.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Este canal no tiene videos ni listas públicas.',
                  textAlign: TextAlign.center,
                  style: AppText.callout.copyWith(color: context.textMuted),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
