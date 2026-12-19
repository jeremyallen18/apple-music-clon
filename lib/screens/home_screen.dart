import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/collections.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/animation_settings.dart';
import '../services/home_picks.dart';
import '../services/library_index.dart';
import '../services/play_stats.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../services/ui_settings.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import '../widgets/album_card.dart';
import '../widgets/app_settings_sheet.dart';
import '../widgets/artwork.dart';
import '../widgets/empty_state.dart';
import '../widgets/frosted_bar.dart';
import '../widgets/media_card.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/pressable.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';

/// Inicio: saludo según la hora y lo más escuchado (álbumes, artistas, listas, canciones).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenLibrary});

  /// Ir a la pestaña Biblioteca (por ejemplo, si todavía no hay música).
  final VoidCallback onOpenLibrary;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Cuánto se desplazó la página: la barra superior aparece al pasar el saludo.
  final _offset = ValueNotifier<double>(0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([libraryIndex, playStats, playlists, uiSettings, animations]),
        builder: (context, _) {
          final (library, picks) = _picks();
          final sections = library.isEmpty ? <Widget>[] : _sections(context, library, picks);
          return Stack(
            children: [
              // El degradado de la hora queda quieto detrás; el contenido pasa por encima.
              const Positioned(top: 0, left: 0, right: 0, height: 360, child: _MoodBackdrop()),
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                // El fondo llega a los bordes; el contenido deja libres la cámara y la barra del sistema.
                child: SafeSides(
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: SizedBox(height: padding.top)),
                      const SliverToBoxAdapter(child: _Greeting()),
                      if (library.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: padding.bottom),
                            child: EmptyState(
                              icon: Icons.library_music_outlined,
                              title: 'Aquí verás tu música favorita',
                              message: 'Cuando la biblioteca termine de cargar, o agregues una carpeta con canciones.',
                              actions: [
                                FilledButton(onPressed: widget.onOpenLibrary, child: const Text('Ir a la biblioteca')),
                              ],
                            ),
                          ),
                        )
                      else
                        SliverList.list(
                          children: [
                            for (var i = 0; i < sections.length; i++) _Entrance(order: i, child: sections[i]),
                            SizedBox(height: padding.bottom + 24),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              // Barra superior: translúcida y con el título al desplazarse.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ValueListenableBuilder<double>(
                  valueListenable: _offset,
                  builder: (context, offset, _) {
                    final t = ((offset - 70) / 40).clamp(0.0, 1.0);
                    return IgnorePointer(
                      ignoring: t < 1,
                      child: FrostedBar(
                        opacity: (offset / 24).clamp(0.0, 1.0),
                        topLine: false,
                        bottomLine: true,
                        child: SizedBox(
                          height: padding.top + 44,
                          child: Padding(
                            padding: EdgeInsets.only(top: padding.top),
                            child: Center(
                              child: Opacity(
                                opacity: t,
                                child: Text('Inicio', style: AppText.headline.copyWith(fontSize: 17)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // Última selección calculada: solo se rehace si cambian la biblioteca o las
  // reproducciones (no al cambiar el tema, el nombre o las animaciones).
  static Map<String, Song>? _picksIndex;
  static int _picksRevision = -1;
  static (List<Song>, HomePicks)? _lastPicks;

  static (List<Song>, HomePicks) _picks() {
    final index = libraryIndex.value;
    final cached = _lastPicks;
    if (cached != null && identical(index, _picksIndex) && playStats.revision == _picksRevision) return cached;
    final library = index.values.toList();
    _picksIndex = index;
    _picksRevision = playStats.revision;
    return _lastPicks =
        (library, HomePicks.build(library, plays: playStats.count, lastPlayed: playStats.lastPlayed));
  }

  List<Widget> _sections(BuildContext context, List<Song> library, HomePicks picks) {
    final history = picks.hasHistory;
    final lists = playlists.all;
    const card = 150.0;
    const artist = 112.0;
    return [
      _QuickActions(library: library),
      if (picks.recent.isNotEmpty)
        _Section(
          title: 'Escuchadas recientemente',
          height: MediaCard.heightFor(context, card),
          itemCount: picks.recent.length,
          itemBuilder: (context, i) => _SongCard(songs: picks.recent, index: i, size: card),
        ),
      if (picks.topAlbums.isNotEmpty)
        _Section(
          title: history ? 'Tus álbumes principales' : 'Álbumes recientes',
          height: MediaCard.heightFor(context, card),
          itemCount: picks.topAlbums.length,
          itemBuilder: (context, i) => AlbumCard(album: picks.topAlbums[i], size: card),
        ),
      if (picks.topArtists.isNotEmpty)
        _Section(
          title: history ? 'Artistas principales' : 'Tus artistas',
          height: MediaCard.heightFor(context, artist, withSubtitle: false),
          itemCount: picks.topArtists.length,
          itemBuilder: (context, i) => _ArtistCircle(artist: picks.topArtists[i], size: artist),
        ),
      if (lists.isNotEmpty)
        _Section(
          title: 'Tus listas',
          height: MediaCard.heightFor(context, card),
          itemCount: lists.length,
          itemBuilder: (context, i) => _PlaylistCard(playlist: lists[i], library: libraryIndex.value, size: card),
        ),
      if (picks.topSongs.isNotEmpty)
        _TopSongs(title: history ? 'Más escuchadas' : 'Agregadas recientemente', songs: picks.topSongs),
    ];
  }
}

/// Encabezado con la fecha, el saludo y el acceso a los ajustes.
class _Greeting extends StatefulWidget {
  const _Greeting();

  @override
  State<_Greeting> createState() => _GreetingState();
}

class _GreetingState extends State<_Greeting> {
  late Timer _timer;
  DateTime _now = DateTime.now();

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
  void initState() {
    super.initState();
    // El saludo cambia solo al pasar de la mañana a la tarde, etc.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  // Se crea como `const`: escucha el nombre por su cuenta para cambiar apenas se guarda.
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: uiSettings, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final mood = moodFor(_now);
    final name = uiSettings.name;
    final greeting = greetingFor(_now);
    final date = '${_days[_now.weekday - 1]}, ${_now.day} de ${_months[_now.month - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(mood.icon, color: mood.color, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  date.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.eyebrow.copyWith(color: context.textMuted),
                ),
              ),
              _Avatar(name: name),
            ],
          ),
          const SizedBox(height: 2),
          Pressable(
            onTap: () => askUserName(context),
            scale: 0.98,
            semanticLabel: name.isEmpty ? 'Decirme tu nombre' : 'Cambiar tu nombre',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // En horizontal sobra ancho y falta alto: el saludo va en una línea.
                Text(
                  name.isEmpty
                      ? greeting
                      : context.isLandscape
                          ? '$greeting, $name'
                          : '$greeting,\n$name',
                  style: AppText.largeTitle,
                ),
                if (name.isEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Toca aquí para decirme tu nombre', style: AppText.subhead.copyWith(color: context.accent)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Círculo con la inicial del nombre: abre los ajustes.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? null : name.characters.first.toUpperCase();
    return IconButton(
      tooltip: 'Ajustes',
      onPressed: () => showAppSettings(context),
      padding: EdgeInsets.zero,
      icon: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffa1a1aa), Color(0xff6b6b73)],
          ),
        ),
        child: initial == null
            ? const Icon(Icons.person_rounded, color: Colors.white, size: 22)
            : Text(initial, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Entrada escalonada de cada sección la primera vez que se muestra.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = animations.duration(AnimationKind.screens, Duration(milliseconds: 350 + 70 * order));
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Interval(min(order * 0.12, 0.6), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.library});

  final List<Song> library;

  @override
  Widget build(BuildContext context) {
    final favorites = playlists.favorites;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      // En pantallas anchas los botones no se estiran de lado a lado.
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Row(
            children: [
              Expanded(
                child: ActionButton(
                  icon: Icons.shuffle_rounded,
                  label: 'Aleatorio',
                  onPressed: () => player.playQueue(library, Random().nextInt(library.length), shuffle: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ActionButton(
                  icon: Icons.favorite_rounded,
                  label: 'Favoritas',
                  onPressed: () => Navigator.of(context).push(PlaylistScreen.route(favorites.id)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sección con título y una fila que se desplaza a los lados.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.height, required this.itemCount, required this.itemBuilder});

  final String title;
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title),
        Shelf(height: height, itemCount: itemCount, itemBuilder: itemBuilder),
      ],
    );
  }
}

class _SongCard extends StatelessWidget {
  const _SongCard({required this.songs, required this.index, required this.size});

  final List<Song> songs;
  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    final song = songs[index];
    return MediaCard(
      width: size,
      cover: Artwork(path: song.path, size: size, radius: 10),
      title: song.title,
      subtitle: song.artist,
      onTap: () => player.playQueue(songs, index, shuffle: false),
      onLongPress: () => showSongActions(context, [song], song.title),
    );
  }
}

class _ArtistCircle extends StatelessWidget {
  const _ArtistCircle({required this.artist, required this.size});

  final Artist artist;
  final double size;

  @override
  Widget build(BuildContext context) {
    return MediaCard(
      width: size,
      centered: true,
      cover: Artwork(path: artist.coverPath, size: size, radius: size / 2),
      title: artist.name,
      onTap: () => Navigator.of(context).push(ArtistScreen.route(artist)),
      onLongPress: () => showSongActions(context, freshSongs(artist.songs), artist.name),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist, required this.library, required this.size});

  final Playlist playlist;
  final Map<String, Song> library;
  final double size;

  @override
  Widget build(BuildContext context) {
    final songs = PlaylistStore.songsOf(playlist, library);
    return MediaCard(
      width: size,
      cover: PlaylistCover(playlist: playlist, size: size, radius: 10),
      title: playlist.name,
      subtitle: countLabel(songs.length),
      onTap: () => Navigator.of(context).push(PlaylistScreen.route(playlist.id)),
      onLongPress: songs.isEmpty ? null : () => showSongActions(context, songs, playlist.name),
    );
  }
}

class _TopSongs extends StatelessWidget {
  const _TopSongs({required this.title, required this.songs});

  final String title;
  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    String? subtitle(Song s) {
      final plays = playStats.count(s.path);
      if (plays == 0) return null;
      return '${s.artist} · $plays ${plays == 1 ? 'reproducción' : 'reproducciones'}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, padding: const EdgeInsets.fromLTRB(20, 28, 20, 4)),
        for (var i = 0; i < songs.length; i++)
          SongTile(queue: songs, index: i, subtitle: subtitle(songs[i]), separator: i < songs.length - 1),
      ],
    );
  }
}

/// Ícono y color de la hora del día: sol por la mañana, atardecer por la tarde, luna de noche.
({IconData icon, Color color}) moodFor(DateTime time) => switch (greetingFor(time)) {
      'Buenos días' => (icon: Icons.wb_sunny_rounded, color: const Color(0xffffa63d)),
      'Buenas tardes' => (icon: Icons.wb_twilight_rounded, color: const Color(0xff3d8bff)),
      _ => (icon: Icons.nightlight_round, color: const Color(0xff7b5cff)),
    };

/// Degradado del color de la hora, detrás del saludo. Se actualiza cada minuto.
class _MoodBackdrop extends StatefulWidget {
  const _MoodBackdrop();

  @override
  State<_MoodBackdrop> createState() => _MoodBackdropState();
}

class _MoodBackdropState extends State<_MoodBackdrop> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = moodFor(DateTime.now()).color;
    final strength = context.isDark ? 0.34 : 0.24;
    return AnimatedContainer(
      duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 800)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: strength), color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
