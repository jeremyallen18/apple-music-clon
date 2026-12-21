import 'package:flutter/material.dart';

import '../../services/app_error.dart';
import '../../services/app_services.dart';
import '../../services/youtube_music/youtube_music_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/layout.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/common/status_views.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/list_rows.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/music/track_tile.dart';
import 'now_playing_screen.dart';
import 'youtube_widgets.dart';

/// Buscar en YouTube por categoría. Se busca al confirmar (no con cada
/// letra): cada búsqueda gasta 100 de las 10 000 unidades diarias de la API.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _field = TextEditingController();
  SearchCategory _category = SearchCategory.songs;

  /// Resultados por categoría de la última consulta (para cambiar de pestaña sin volver a buscar).
  final Map<SearchCategory, SearchResults> _results = {};
  String _query = '';
  bool _loading = false;
  AppError? _error;

  /// Identifica la búsqueda en curso: si llega una respuesta vieja, se ignora.
  int _request = 0;

  static const _labels = {
    SearchCategory.songs: 'Canciones',
    SearchCategory.playlists: 'Listas de reproducción',
    SearchCategory.artists: 'Artistas',
  };

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    _query = query;
    _results.clear();
    _search();
  }

  void _select(SearchCategory category) {
    setState(() => _category = category);
    if (_query.isNotEmpty && !_results.containsKey(category)) _search();
  }

  Future<void> _search() async {
    final request = ++_request;
    final category = _category;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await youtubeMusic.search(_query, category);
      if (!mounted || request != _request) return;
      setState(() {
        _results[category] = results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = AppError.from(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: SafeSides(
        child: Column(
          children: [
            SizedBox(height: padding.top),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(header: true, child: const Text('Buscar', style: AppText.largeTitle)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _field,
                textInputAction: TextInputAction.search,
                onSubmitted: _submit,
                decoration: InputDecoration(
                  hintText: 'Canciones, artistas o listas',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: context.fill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  suffixIcon: ListenableBuilder(
                    listenable: _field,
                    builder: (context, _) => _field.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.cancel_rounded),
                            onPressed: _field.clear,
                          ),
                  ),
                ),
              ),
            ),
            // Las tres categorías siempre a la vista (en dos líneas si no caben).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final c in SearchCategory.values)
                      ChoiceChip(
                        label: Text(_labels[c]!),
                        selected: c == _category,
                        onSelected: (_) => _select(c),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const LoadingView(message: 'Buscando…');
    if (_error != null) return ErrorView(error: _error!, onRetry: _search);
    if (_query.isEmpty) {
      return const EmptyState(
        icon: Icons.search_rounded,
        title: 'Busca en YouTube',
        message: 'Escribe el nombre de una canción, un artista o una lista y toca buscar.',
      );
    }
    final results = _results[_category];
    if (results == null) return const SizedBox.shrink();
    if (results.isEmpty) {
      return const EmptyState(icon: Icons.search_off_rounded, title: 'No se encontraron resultados');
    }
    final bottom = MediaQuery.paddingOf(context).bottom + 24;
    return switch (_category) {
      SearchCategory.songs => ListView.builder(
          padding: EdgeInsets.only(bottom: bottom),
          itemCount: results.tracks.length,
          itemBuilder: (context, i) => TrackTile(
            tracks: results.tracks,
            index: i,
            separator: i < results.tracks.length - 1,
            onPlay: (tracks, index) => NowPlayingScreen.play(context, tracks, index, contextTitle: 'Búsqueda: $_query'),
          ),
        ),
      SearchCategory.playlists => ListView.builder(
          padding: EdgeInsets.only(bottom: bottom),
          itemCount: results.playlists.length,
          itemBuilder: (context, i) {
            final p = results.playlists[i];
            return NavRow(
              leading: NetArtwork(thumbnails: p.thumbnails, size: 56, icon: Icons.queue_music_rounded),
              title: p.title,
              subtitle: p.owner,
              separator: i < results.playlists.length - 1,
              onTap: () => openPlaylist(context, p),
            );
          },
        ),
      SearchCategory.artists => ListView.builder(
          padding: EdgeInsets.only(bottom: bottom),
          itemCount: results.artists.length,
          itemBuilder: (context, i) {
            final a = results.artists[i];
            return NavRow(
              leading: NetArtwork(thumbnails: a.thumbnails, size: 52, circle: true, icon: Icons.person_rounded),
              leadingSize: 52,
              title: a.name,
              separator: i < results.artists.length - 1,
              onTap: () => openChannel(context, a),
            );
          },
        ),
    };
  }
}
