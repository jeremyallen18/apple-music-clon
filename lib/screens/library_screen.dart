import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/collections.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../services/library_service.dart';
import '../services/play_stats.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import '../widgets/album_card.dart';
import '../widgets/app_sheet.dart';
import '../widgets/artwork.dart';
import '../widgets/empty_state.dart';
import '../widgets/list_rows.dart';
import '../widgets/media_card.dart';
import '../widgets/play_buttons.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/pressable.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';
import 'song_list_screen.dart';
import 'sound_screen.dart';

enum _Status { loading, noPermission, ready }

/// Espacio al final de cada lista: lo que ocupan el mini reproductor y la
/// barra de navegación, que van encima del contenido.
EdgeInsets _listPadding(BuildContext context, {double top = 4}) =>
    EdgeInsets.only(top: top, bottom: MediaQuery.paddingOf(context).bottom + 16);

/// Biblioteca con pestañas de canciones, artistas, álbumes, géneros, carpetas y listas.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  _Status _status = _Status.loading;
  List<Song> _songs = const [];
  List<String> _folders = const [];
  String _query = '';
  bool _searching = false;
  final _search = TextEditingController();

  // Resultado de aplicar la búsqueda; se recalcula solo al cambiar canciones o texto.
  List<Song> _visibleSongs = const [];
  List<Artist> _artists = const [];
  List<Album> _albums = const [];
  List<Genre> _genres = const [];
  List<Folder> _folderGroups = const [];

  bool _scanning = false;
  bool _sessionRestored = false;

  /// Último índice publicado por esta pantalla, para distinguirlo de cambios externos.
  Map<String, Song>? _publishedIndex;

  @override
  void initState() {
    super.initState();
    libraryIndex.addListener(_onIndexChanged);
    _load();
  }

  @override
  void dispose() {
    _queryTimer?.cancel();
    _search.dispose();
    libraryIndex.removeListener(_onIndexChanged);
    super.dispose();
  }

  /// Una canción cambió fuera de esta pantalla (se editaron sus datos).
  void _onIndexChanged() {
    final index = libraryIndex.value;
    if (identical(index, _publishedIndex) || _songs.isEmpty) return;
    _publishedIndex = index;
    final updated = [for (final s in _songs) index[s.path] ?? s];
    setState(() {
      _songs = updated;
      _applyQuery();
    });
    LibraryService.saveCache(updated);
  }

  /// Arranque: muestra la biblioteca guardada al instante y luego busca cambios.
  Future<void> _load() async {
    setState(() => _status = _Status.loading);
    if (!await LibraryService.requestPermission()) {
      if (mounted) setState(() => _status = _Status.noPermission);
      return;
    }
    _folders = await LibraryService.getFolders();
    final cached = await LibraryService.loadCache();
    if (!mounted) return;
    if (cached.isNotEmpty) _setSongs(cached);
    await _refresh();
  }

  /// Revisa las carpetas sin ocultar la lista. Solo lee archivos nuevos o modificados.
  Future<void> _refresh() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final before = _songs;
      var (songs, changed) = await LibraryService.scan(_folders, previous: before);
      if (!mounted) return;
      if (!identical(before, _songs)) {
        // Se editaron canciones mientras se escaneaba: el escaneo pudo leer el
        // archivo antes del cambio. Se queda la versión del archivo más nueva.
        final current = {for (final s in _songs) s.path: s};
        songs = [
          for (final s in songs)
            switch (current[s.path]) {
              final edited? when edited.modifiedMs > s.modifiedMs => edited,
              _ => s,
            },
        ];
      }
      if (changed || _status != _Status.ready) {
        _setSongs(songs);
        await LibraryService.saveCache(songs);
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _setSongs(List<Song> songs) {
    setState(() {
      _songs = songs;
      libraryIndex.value = _publishedIndex = {for (final s in songs) s.path: s};
      _status = _Status.ready;
      _applyQuery();
    });
    if (!_sessionRestored && songs.isNotEmpty) {
      _sessionRestored = true;
      player.restoreSession(songs);
    }
  }

  Timer? _queryTimer;

  /// Al escribir, se espera a que se deje de teclear un momento antes de
  /// filtrar y reagrupar toda la biblioteca.
  void _onQueryTyped(String value) {
    _queryTimer?.cancel();
    _queryTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) _setQuery(value);
    });
  }

  void _setQuery(String value) {
    _queryTimer?.cancel();
    setState(() {
      _query = value;
      _applyQuery();
    });
  }

  void _applyQuery() {
    final q = _query.trim().toLowerCase();
    _visibleSongs = q.isEmpty
        ? _songs
        : _songs
            .where((s) =>
                s.title.toLowerCase().contains(q) ||
                s.artist.toLowerCase().contains(q) ||
                s.album.toLowerCase().contains(q))
            .toList();
    _artists = groupArtists(_visibleSongs);
    _albums = groupAlbums(_visibleSongs);
    _genres = groupGenres(_visibleSongs);
    _folderGroups = groupFolders(_visibleSongs);
  }

  void _startSearch() => setState(() => _searching = true);

  void _stopSearch() {
    FocusScope.of(context).unfocus();
    _search.clear();
    setState(() => _searching = false);
    _setQuery('');
  }

  Future<void> _addFolder() async {
    // getDirectoryPath da una ruta de archivo, que es lo que necesita el escaneo.
    // ignore: deprecated_member_use
    final path = await FilePicker.getDirectoryPath(dialogTitle: 'Elige una carpeta con música');
    if (path == null || _folders.contains(path)) return;
    await LibraryService.saveFolders([..._folders, path]);
    _folders = [..._folders, path];
    await _refresh();
  }

  Future<void> _removeFolder(String path) async {
    await LibraryService.saveFolders(_folders.where((f) => f != path).toList());
    _folders = _folders.where((f) => f != path).toList();
    await _refresh();
  }

  void _showFolders() {
    showAppSheet<void>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(
            title: 'Carpetas de música',
            subtitle: 'La biblioteca muestra las canciones de estas carpetas',
          ),
          for (final f in _folders)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.folder_rounded, color: sheetContext.textMuted),
                  const SizedBox(width: 18),
                  Expanded(child: Text(f, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.callout)),
                  IconButton(
                    tooltip: 'Quitar carpeta',
                    icon: Icon(Icons.remove_circle_outline_rounded, color: Theme.of(sheetContext).colorScheme.error),
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _removeFolder(f);
                    },
                  ),
                ],
              ),
            ),
          const SheetDivider(),
          SheetAction(
            icon: Icons.create_new_folder_outlined,
            label: 'Agregar carpeta',
            highlighted: true,
            onTap: () {
              Navigator.pop(sheetContext);
              _addFolder();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTabs = _status == _Status.ready && _songs.isNotEmpty;
    final top = MediaQuery.paddingOf(context).top;
    // En horizontal falta alto: el título y las pestañas van en la misma fila.
    final tabsInTitle = showTabs && !_searching && context.isLandscape;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        // El contenido deja libres los costados que tapan la cámara y la barra del sistema.
        body: SafeSides(
          child: Column(
            children: [
              SizedBox(height: top),
              _searching ? _searchBar(context) : _titleBar(context, withTabs: tabsInTitle),
              if (showTabs && !tabsInTitle) const _LibraryTabs(padding: EdgeInsets.symmetric(horizontal: 6)),
              // Barra fina mientras se buscan cambios en segundo plano.
              SizedBox(
                height: 2,
                child: _scanning && _status == _Status.ready ? const LinearProgressIndicator(minHeight: 2) : null,
              ),
              Expanded(child: _body(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titleBar(BuildContext context, {bool withTabs = false}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 12, 2),
      child: Row(
        children: [
          if (withTabs) ...[
            Semantics(header: true, child: const Text('Biblioteca', style: AppText.title1)),
            const SizedBox(width: 12),
            const Expanded(child: _LibraryTabs(padding: EdgeInsets.zero)),
            const SizedBox(width: 8),
          ] else
            Expanded(
              child: Semantics(header: true, child: const Text('Biblioteca', style: AppText.largeTitle)),
            ),
          CircleIconButton(
            icon: Icons.search_rounded,
            tooltip: 'Buscar',
            onPressed: _status == _Status.ready && _songs.isNotEmpty ? _startSearch : null,
          ),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: 'Opciones de la biblioteca',
            icon: const Icon(Icons.more_horiz_rounded),
            iconSize: 20,
            style: IconButton.styleFrom(
              backgroundColor: context.fill,
              foregroundColor: context.accent,
              fixedSize: const Size.square(36),
              minimumSize: const Size.square(36),
              padding: EdgeInsets.zero,
            ),
            onSelected: (action) => switch (action) {
              'folders' => _showFolders(),
              'scan' => _refresh(),
              _ => Navigator.of(context).push(SoundScreen.route()),
            },
            itemBuilder: (_) => [
              if (_status == _Status.ready) _menuItem('folders', Icons.folder_open_rounded, 'Carpetas de música'),
              if (_status == _Status.ready) _menuItem('scan', Icons.refresh_rounded, 'Buscar música nueva'),
              _menuItem('sound', Icons.equalizer_rounded, 'Sonido'),
            ],
          ),
        ],
      ),
    );
  }

  static PopupMenuItem<String> _menuItem(String value, IconData icon, String label) => PopupMenuItem(
        value: value,
        child: Row(children: [Icon(icon, size: 22), const SizedBox(width: 14), Text(label)]),
      );

  Widget _searchBar(BuildContext context) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: _search,
              builder: (context, _) => TextField(
                controller: _search,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onQueryTyped,
                onSubmitted: _setQuery,
                decoration: InputDecoration(
                  hintText: 'Canción, artista o álbum',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  border: border,
                  enabledBorder: border,
                  focusedBorder: border,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar',
                          icon: const Icon(Icons.cancel_rounded, size: 18),
                          onPressed: () {
                            _search.clear();
                            _setQuery('');
                          },
                        ),
                ),
              ),
            ),
          ),
          TextButton(onPressed: _stopSearch, child: const Text('Cancelar')),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget padded(Widget child) => Padding(padding: EdgeInsets.only(bottom: bottom), child: child);
    return switch (_status) {
      _Status.loading => padded(Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(strokeWidth: 3),
              const SizedBox(height: 16),
              Text('Buscando música…', style: AppText.callout.copyWith(color: context.textMuted)),
            ],
          ),
        )),
      _Status.noPermission => padded(EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Permiso necesario',
          message: 'La app necesita permiso para leer tus archivos de audio.',
          actions: [
            FilledButton(onPressed: _load, child: const Text('Conceder permiso')),
            const TextButton(onPressed: openAppSettings, child: Text('Abrir ajustes')),
          ],
        )),
      _Status.ready when _songs.isEmpty => padded(EmptyState(
          icon: Icons.library_music_outlined,
          title: 'No se encontraron canciones',
          message: _folders.isEmpty ? 'Agrega una carpeta con música.' : 'Se buscó en:\n${_folders.join('\n')}',
          actions: [
            FilledButton.icon(
              onPressed: _addFolder,
              icon: const Icon(Icons.create_new_folder_rounded),
              label: const Text('Agregar carpeta'),
            ),
            TextButton(onPressed: _refresh, child: const Text('Volver a buscar')),
          ],
        )),
      _Status.ready => TabBarView(
          children: [
            _SongsTab(songs: _visibleSongs, onRefresh: _refresh),
            _ArtistsTab(artists: _artists, onRefresh: _refresh),
            _AlbumsTab(albums: _albums, onRefresh: _refresh),
            _GenresTab(genres: _genres, onRefresh: _refresh),
            _FoldersTab(folders: _folderGroups, onRefresh: _refresh),
            _PlaylistsTab(query: _query),
          ],
        ),
    };
  }
}

/// Pestañas de la biblioteca: bajo el título o, en horizontal, a su lado.
class _LibraryTabs extends StatelessWidget {
  const _LibraryTabs({required this.padding});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => TabBar(
        isScrollable: true,
        padding: padding,
        tabs: const [
          Tab(text: 'Canciones'),
          Tab(text: 'Artistas'),
          Tab(text: 'Álbumes'),
          Tab(text: 'Géneros'),
          Tab(text: 'Carpetas'),
          Tab(text: 'Listas'),
        ],
      );
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: const EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Sin resultados',
          message: 'Prueba con otro título, artista o álbum.',
        ),
      );
}

class _SongsTab extends StatefulWidget {
  const _SongsTab({required this.songs, required this.onRefresh});

  final List<Song> songs;
  final Future<void> Function() onRefresh;

  @override
  State<_SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends State<_SongsTab> {
  static const _kSort = 'songs_sort';
  static const _kReversed = 'songs_sort_reversed';

  SongSort _sort = SongSort.title;
  bool _reversed = false;

  // Resultado ordenado en caché: solo se recalcula si cambian canciones u orden.
  List<Song>? _sorted;
  List<Song>? _sortedFrom;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final saved = SongSort.values.where((s) => s.name == prefs.getString(_kSort)).firstOrNull;
      if (!mounted || saved == null) return;
      setState(() {
        _sort = saved;
        _reversed = prefs.getBool(_kReversed) ?? false;
        _sorted = null;
      });
    });
  }

  Future<void> _setSort(SongSort sort, bool reversed) async {
    setState(() {
      _sort = sort;
      _reversed = reversed;
      _sorted = null;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSort, sort.name);
    await prefs.setBool(_kReversed, reversed);
  }

  List<Song> get _songs {
    if (_sorted == null || !identical(_sortedFrom, widget.songs)) {
      _sortedFrom = widget.songs;
      _sorted = sortSongs(widget.songs, _sort, reversed: _reversed, plays: playStats.count);
    }
    return _sorted!;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.songs.isEmpty) return const _NoResults();
    final songs = _songs;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _listPadding(context),
        itemCount: songs.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(countLabel(songs.length),
                            style: AppText.footnote.copyWith(color: context.textMuted, fontWeight: FontWeight.w600)),
                      ),
                      _SortMenu(sort: _sort, reversed: _reversed, onChanged: _setSort),
                    ],
                  ),
                  const SizedBox(height: 6),
                  PlayButtons(songs: songs),
                ],
              ),
            );
          }
          final song = songs[i - 1];
          return SongTile(
            queue: songs,
            index: i - 1,
            subtitle: _sort == SongSort.plays ? _playsSubtitle(song) : null,
            separator: i < songs.length,
          );
        },
      ),
    );
  }
}

String _playsSubtitle(Song song) {
  final n = playStats.count(song.path);
  return '${song.artist} · ${countLabel(n, 'reproducción', 'reproducciones')}';
}

/// Botón con el orden actual; abre un menú con los criterios y "Orden inverso".
class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.sort, required this.reversed, required this.onChanged});

  final SongSort sort;
  final bool reversed;
  final void Function(SongSort sort, bool reversed) onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    return PopupMenuButton<Object>(
      tooltip: 'Ordenar',
      onSelected: (v) => v is SongSort ? onChanged(v, false) : onChanged(sort, !reversed),
      itemBuilder: (_) => [
        for (final s in SongSort.values)
          CheckedPopupMenuItem<Object>(value: s, checked: s == sort, child: Text(s.label)),
        const PopupMenuDivider(),
        CheckedPopupMenuItem<Object>(value: 'reverse', checked: reversed, child: const Text('Orden inverso')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(reversed ? Icons.arrow_upward_rounded : Icons.swap_vert_rounded, size: 18, color: accent),
            const SizedBox(width: 4),
            Text(sort.label, style: AppText.subhead.copyWith(color: accent, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _ArtistsTab extends StatelessWidget {
  const _ArtistsTab({required this.artists, required this.onRefresh});

  final List<Artist> artists;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (artists.isEmpty) return const _NoResults();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _listPadding(context),
        itemCount: artists.length,
        itemBuilder: (context, i) {
          final artist = artists[i];
          return NavRow(
            leading: Artwork(path: artist.coverPath, size: 52, radius: 26),
            leadingSize: 52,
            title: artist.name,
            subtitle: '${countLabel(artist.albums.length, 'álbum', 'álbumes')} · ${countLabel(artist.songs.length)}',
            separator: i < artists.length - 1,
            onTap: () => Navigator.of(context).push(ArtistScreen.route(artist)),
          );
        },
      ),
    );
  }
}

class _AlbumsTab extends StatelessWidget {
  const _AlbumsTab({required this.albums, required this.onRefresh});

  final List<Album> albums;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (albums.isEmpty) return const _NoResults();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(builder: (context, constraints) {
        // Columnas de unos 170 px; mínimo dos.
        const spacing = 16.0, side = 20.0;
        final columns = (constraints.maxWidth / 170).floor().clamp(2, 6);
        final cardWidth = (constraints.maxWidth - side * 2 - spacing * (columns - 1)) / columns;
        final bottom = MediaQuery.paddingOf(context).bottom;
        return GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(side, 12, side, bottom + 16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 18,
            mainAxisExtent: MediaCard.heightFor(context, cardWidth),
          ),
          itemCount: albums.length,
          itemBuilder: (context, i) => AlbumCard(album: albums[i], size: cardWidth),
        );
      }),
    );
  }
}

class _PlaylistsTab extends StatelessWidget {
  const _PlaylistsTab({required this.query});

  final String query;

  Future<void> _create(BuildContext context) async {
    final name = await askPlaylistName(context);
    if (name == null || !context.mounted) return;
    final playlist = playlists.create(name);
    // Abre la lista nueva para empezar a agregar canciones.
    await Navigator.of(context).push(PlaylistScreen.route(playlist.id));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([playlists, libraryIndex]),
      builder: (context, _) {
        final q = query.trim().toLowerCase();
        final items = playlists.all.where((p) => p.name.toLowerCase().contains(q)).toList();
        final smart = _SmartList.all.where((s) => s.name.toLowerCase().contains(q)).toList();
        // Orden: Favoritos, las automáticas y luego las listas propias.
        final favCount = items.where((p) => p.isFavorites).length;
        final entries = <Object>[...items.take(favCount), ...smart, ...items.skip(favCount)];
        final library = libraryIndex.value;
        return ListView.builder(
          padding: _listPadding(context),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return NavRow(
                leading: const IconTile(Icons.add_rounded, size: 52),
                leadingSize: 52,
                title: 'Nueva lista',
                titleStyle: AppText.headline.copyWith(color: context.accent),
                showChevron: false,
                onTap: () => _create(context),
              );
            }
            final last = i == entries.length;
            final entry = entries[i - 1];
            if (entry is _SmartList) return _SmartListTile(entry, separator: !last);
            final playlist = entry as Playlist;
            final count = PlaylistStore.songsOf(playlist, library).length;
            return NavRow(
              leading: PlaylistCover(playlist: playlist, size: 52, radius: 8),
              leadingSize: 52,
              title: playlist.name,
              subtitle: countLabel(count),
              separator: !last,
              showChevron: playlist.isFavorites,
              trailing: playlist.isFavorites
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'Opciones de la lista',
                      icon: Icon(Icons.more_horiz_rounded, color: context.textMuted),
                      onSelected: (action) async {
                        if (action == 'rename') {
                          final name = await askPlaylistName(context,
                              initial: playlist.name, title: 'Cambiar nombre', confirm: 'Guardar');
                          if (name != null) playlists.rename(playlist, name);
                        } else if (await confirmDeletePlaylist(context, playlist)) {
                          playlists.delete(playlist);
                        }
                      },
                      itemBuilder: (_) => [
                        _LibraryScreenState._menuItem('rename', Icons.edit_outlined, 'Cambiar nombre'),
                        _LibraryScreenState._menuItem('delete', Icons.delete_outline_rounded, 'Eliminar lista'),
                      ],
                    ),
              onTap: () => Navigator.of(context).push(PlaylistScreen.route(playlist.id)),
            );
          },
        );
      },
    );
  }
}

void _openSongList(BuildContext context, SongListScreen screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class _GenresTab extends StatelessWidget {
  const _GenresTab({required this.genres, required this.onRefresh});

  final List<Genre> genres;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (genres.isEmpty) return const _NoResults();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _listPadding(context),
        itemCount: genres.length,
        itemBuilder: (context, i) {
          final genre = genres[i];
          return NavRow(
            leading: Artwork(path: genre.songs.first.path, size: 52, radius: 8),
            leadingSize: 52,
            title: genre.name,
            subtitle: countLabel(genre.songs.length),
            separator: i < genres.length - 1,
            onTap: () {
              final songs = sortSongs(genre.songs, SongSort.artist);
              _openSongList(
                  context, SongListScreen(title: genre.name, listenable: libraryIndex, songs: () => freshSongs(songs)));
            },
          );
        },
      ),
    );
  }
}

class _FoldersTab extends StatelessWidget {
  const _FoldersTab({required this.folders, required this.onRefresh});

  final List<Folder> folders;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (folders.isEmpty) return const _NoResults();
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _listPadding(context),
        itemCount: folders.length,
        itemBuilder: (context, i) {
          final folder = folders[i];
          return NavRow(
            leading: IconTile(Icons.folder_rounded, size: 52, color: context.textMuted),
            leadingSize: 52,
            title: folder.name,
            subtitle: '${countLabel(folder.songs.length)} · ${folder.parent}',
            separator: i < folders.length - 1,
            onTap: () {
              // Dentro de una carpeta: por álbum y número de pista.
              final songs = sortSongs(folder.songs, SongSort.album);
              _openSongList(
                context,
                SongListScreen(
                  title: folder.name,
                  subtitle: folder.path,
                  icon: Icons.folder_rounded,
                  listenable: libraryIndex,
                  songs: () => freshSongs(songs),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Listas que la app arma sola a partir de la biblioteca y las reproducciones.
class _SmartList {
  const _SmartList(this.name, this.icon, this.colors, this.open);

  final String name;
  final IconData icon;
  final List<Color> colors;
  final void Function(BuildContext context, _SmartList list) open;

  static const recentLimit = 50;

  static final all = [
    _SmartList(
        'Agregadas recientemente',
        Icons.schedule_rounded,
        const [Color(0xff2a6fdb), Color(0xff1b3a7a)],
        (context, list) => _openSongList(
              context,
              SongListScreen(
                title: list.name,
                subtitle: 'Las $recentLimit más nuevas en tu biblioteca',
                icon: list.icon,
                colors: list.colors,
                listenable: libraryIndex,
                songs: () => sortSongs(libraryIndex.value.values.toList(), SongSort.added).take(recentLimit).toList(),
              ),
            )),
    _SmartList(
        'Más escuchadas',
        Icons.trending_up_rounded,
        const [Color(0xffe08a1e), Color(0xff8a4a10)],
        (context, list) => _openSongList(
              context,
              SongListScreen(
                title: list.name,
                subtitle: 'Se cuenta una reproducción al escuchar 30 s o la mitad de la canción',
                icon: list.icon,
                colors: list.colors,
                listenable: Listenable.merge([libraryIndex, playStats]),
                songs: () => playStats.mostPlayed(libraryIndex.value.values),
                songSubtitle: _playsSubtitle,
                emptyText: 'Todavía no hay reproducciones contadas.',
              ),
            )),
  ];
}

class _SmartListTile extends StatelessWidget {
  const _SmartListTile(this.list, {required this.separator});

  final _SmartList list;
  final bool separator;

  @override
  Widget build(BuildContext context) => NavRow(
        leading: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: list.colors,
            ),
          ),
          child: Icon(list.icon, color: Colors.white, size: 26),
        ),
        leadingSize: 52,
        title: list.name,
        subtitle: 'Automática',
        separator: separator,
        onTap: () => list.open(context, list),
      );
}
