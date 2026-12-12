import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../models/collections.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../services/library_service.dart';
import '../services/play_stats.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../widgets/album_card.dart';
import '../widgets/artwork.dart';
import '../widgets/play_buttons.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';
import 'song_list_screen.dart';
import 'sound_screen.dart';

enum _Status { loading, noPermission, ready }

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
      final (songs, changed) = await LibraryService.scan(_folders, previous: _songs);
      if (!mounted) return;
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
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Carpetas escaneadas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            for (final f in _folders)
              ListTile(
                leading: const Icon(Icons.folder_rounded),
                title: Text(f, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: 'Quitar carpeta',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _removeFolder(f);
                  },
                ),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_rounded, color: kAccent),
              title: const Text('Agregar carpeta', style: TextStyle(color: kAccent)),
              onTap: () {
                Navigator.pop(sheetContext);
                _addFolder();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTabs = _status == _Status.ready && _songs.isNotEmpty;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Buscar canción, artista o álbum',
                    border: InputBorder.none,
                  ),
                  onChanged: _onQueryTyped,
                )
              : const Text('Mi música', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 28)),
          actions: [
            IconButton(
              tooltip: _searching ? 'Cerrar búsqueda' : 'Buscar',
              icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () {
                setState(() => _searching = !_searching);
                _setQuery('');
              },
            ),
            IconButton(
              tooltip: 'Sonido',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => Navigator.of(context).push(SoundScreen.route()),
            ),
            IconButton(
              tooltip: 'Carpetas',
              icon: const Icon(Icons.folder_open_rounded),
              onPressed: _status == _Status.ready ? _showFolders : null,
            ),
          ],
          bottom: showTabs
              ? const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(text: 'Canciones'),
                    Tab(text: 'Artistas'),
                    Tab(text: 'Álbumes'),
                    Tab(text: 'Géneros'),
                    Tab(text: 'Carpetas'),
                    Tab(text: 'Listas'),
                  ],
                )
              : null,
        ),
        body: switch (_status) {
          _Status.loading => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Buscando música…'),
                ],
              ),
            ),
          _Status.noPermission => _Message(
              icon: Icons.lock_outline_rounded,
              text: 'La app necesita permiso para leer tus archivos de audio.',
              actions: [
                FilledButton(onPressed: _load, child: const Text('Conceder permiso')),
                const TextButton(onPressed: openAppSettings, child: Text('Abrir ajustes')),
              ],
            ),
          _Status.ready when _songs.isEmpty => _Message(
              icon: Icons.library_music_outlined,
              text: 'No se encontraron canciones en:\n${_folders.join('\n')}',
              actions: [
                FilledButton.icon(
                  onPressed: _addFolder,
                  icon: const Icon(Icons.create_new_folder_rounded),
                  label: const Text('Agregar carpeta'),
                ),
                TextButton(onPressed: _refresh, child: const Text('Volver a buscar')),
              ],
            ),
          _Status.ready => Column(
              children: [
                // Barra fina mientras se buscan cambios en segundo plano.
                if (_scanning) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: TabBarView(
                    children: [
                      _SongsTab(songs: _visibleSongs, onRefresh: _refresh),
                      _ArtistsTab(artists: _artists, onRefresh: _refresh),
                      _AlbumsTab(albums: _albums, onRefresh: _refresh),
                      _GenresTab(genres: _genres, onRefresh: _refresh),
                      _FoldersTab(folders: _folderGroups, onRefresh: _refresh),
                      _PlaylistsTab(query: _query),
                    ],
                  ),
                ),
              ],
            ),
        },
      ),
    );
  }
}

const _noResults = _Message(icon: Icons.search_off_rounded, text: 'Sin resultados', actions: []);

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
    if (widget.songs.isEmpty) return _noResults;
    final songs = _songs;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: Builder(
        builder: (context) => ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: songs.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${songs.length} canciones', style: TextStyle(color: context.textMuted)),
                        ),
                        _SortMenu(sort: _sort, reversed: _reversed, onChanged: _setSort),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: PlayButtons(songs: songs),
                    ),
                  ],
                ),
              );
            }
            final song = songs[i - 1];
            return SongTile(
              queue: songs,
              index: i - 1,
              subtitle: _sort == SongSort.plays ? _playsSubtitle(song) : null,
            );
          },
        ),
      ),
    );
  }
}

String _playsSubtitle(Song song) {
  final n = playStats.count(song.path);
  return '${song.artist} · $n ${n == 1 ? 'reproducción' : 'reproducciones'}';
}

/// Botón con el orden actual; abre un menú con los criterios y "Orden inverso".
class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.sort, required this.reversed, required this.onChanged});

  final SongSort sort;
  final bool reversed;
  final void Function(SongSort sort, bool reversed) onChanged;

  @override
  Widget build(BuildContext context) {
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(reversed ? Icons.arrow_upward_rounded : Icons.sort_rounded, size: 18, color: kAccent),
            const SizedBox(width: 6),
            Text(sort.label, style: const TextStyle(color: kAccent, fontWeight: FontWeight.w600)),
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
    if (artists.isEmpty) return _noResults;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: artists.length,
        itemBuilder: (context, i) {
          final artist = artists[i];
          final albums = artist.albums.length;
          final songs = artist.songs.length;
          return ListTile(
            leading: ClipOval(child: Artwork(path: artist.coverPath, size: 52, radius: 0)),
            title: Text(artist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '$albums ${albums == 1 ? 'álbum' : 'álbumes'} · $songs ${songs == 1 ? 'canción' : 'canciones'}',
              style: TextStyle(color: context.textMuted),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: context.textFaint),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => ArtistScreen(artist: artist)),
            ),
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
    if (albums.isEmpty) return _noResults;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(builder: (context, constraints) {
        // Columnas de unos 170 px; mínimo dos.
        const spacing = 16.0;
        final columns = (constraints.maxWidth / 170).floor().clamp(2, 6);
        final cardWidth = (constraints.maxWidth - spacing * (columns + 1)) / columns;
        return GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(spacing),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: cardWidth + 48, // Portada + dos líneas de texto.
          ),
          itemCount: albums.length,
          itemBuilder: (context, i) => AlbumCard(album: albums[i], size: cardWidth),
        );
      }),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.actions});

  final IconData icon;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: context.textFaint),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            ...actions,
          ],
        ),
      ),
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
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlaylistScreen(playlistId: playlist.id)),
    );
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
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return ListTile(
                leading: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: kAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.add_rounded, color: kAccent, size: 30),
                ),
                title: const Text('Nueva lista', style: TextStyle(color: kAccent, fontWeight: FontWeight.w600)),
                onTap: () => _create(context),
              );
            }
            final entry = entries[i - 1];
            if (entry is _SmartList) return _SmartListTile(entry);
            final playlist = entry as Playlist;
            final count = PlaylistStore.songsOf(playlist, library).length;
            return ListTile(
              leading: PlaylistCover(playlist: playlist),
              title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle:
                  Text('$count ${count == 1 ? 'canción' : 'canciones'}', style: TextStyle(color: context.textMuted)),
              trailing: playlist.isFavorites
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'Más opciones',
                      icon: Icon(Icons.more_vert_rounded, color: context.textSubtle),
                      onSelected: (action) async {
                        if (action == 'rename') {
                          final name = await askPlaylistName(context,
                              initial: playlist.name, title: 'Cambiar nombre', confirm: 'Guardar');
                          if (name != null) playlists.rename(playlist, name);
                        } else if (await confirmDeletePlaylist(context, playlist)) {
                          playlists.delete(playlist);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Cambiar nombre')),
                        PopupMenuItem(value: 'delete', child: Text('Eliminar lista')),
                      ],
                    ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => PlaylistScreen(playlistId: playlist.id)),
              ),
            );
          },
        );
      },
    );
  }
}

String _songCount(int n) => '$n ${n == 1 ? 'canción' : 'canciones'}';

void _openSongList(BuildContext context, SongListScreen screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class _GenresTab extends StatelessWidget {
  const _GenresTab({required this.genres, required this.onRefresh});

  final List<Genre> genres;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (genres.isEmpty) return _noResults;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: genres.length,
        itemBuilder: (context, i) {
          final genre = genres[i];
          return ListTile(
            leading: Artwork(path: genre.songs.first.path, size: 52),
            title: Text(genre.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_songCount(genre.songs.length), style: TextStyle(color: context.textMuted)),
            trailing: Icon(Icons.chevron_right_rounded, color: context.textFaint),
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
    if (folders.isEmpty) return _noResults;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: folders.length,
        itemBuilder: (context, i) {
          final folder = folders[i];
          return ListTile(
            leading: SizedBox(
              width: 52,
              child: Icon(Icons.folder_rounded, size: 40, color: context.textSubtle),
            ),
            title: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${_songCount(folder.songs.length)} · ${folder.parent}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.textMuted),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: context.textFaint),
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
  final void Function(BuildContext context) open;

  static const recentLimit = 50;

  static final all = [
    _SmartList(
        'Agregadas recientemente',
        Icons.schedule_rounded,
        const [Color(0xff2a6fdb), Color(0xff1b3a7a)],
        (context) => _openSongList(
              context,
              SongListScreen(
                title: 'Agregadas recientemente',
                subtitle: 'Las $recentLimit más nuevas en tu biblioteca',
                icon: Icons.schedule_rounded,
                listenable: libraryIndex,
                songs: () => sortSongs(libraryIndex.value.values.toList(), SongSort.added).take(recentLimit).toList(),
              ),
            )),
    _SmartList(
        'Más escuchadas',
        Icons.trending_up_rounded,
        const [Color(0xffe08a1e), Color(0xff8a4a10)],
        (context) => _openSongList(
              context,
              SongListScreen(
                title: 'Más escuchadas',
                subtitle: 'Se cuenta una reproducción al escuchar 30 s o la mitad de la canción',
                icon: Icons.trending_up_rounded,
                listenable: Listenable.merge([libraryIndex, playStats]),
                songs: () => playStats.mostPlayed(libraryIndex.value.values),
                songSubtitle: _playsSubtitle,
                emptyText: 'Todavía no hay reproducciones contadas.',
              ),
            )),
  ];
}

class _SmartListTile extends StatelessWidget {
  const _SmartListTile(this.list);

  final _SmartList list;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: list.colors,
            ),
          ),
          child: Icon(list.icon, color: Colors.white, size: 28),
        ),
        title: Text(list.name),
        subtitle: Text('Automática', style: TextStyle(color: context.textMuted)),
        trailing: Icon(Icons.chevron_right_rounded, color: context.textFaint),
        onTap: () => list.open(context),
      );
}
