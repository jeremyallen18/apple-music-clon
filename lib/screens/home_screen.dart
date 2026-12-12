import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../main.dart';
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
import '../utils/theme_colors.dart';
import '../widgets/album_card.dart';
import '../widgets/app_settings_sheet.dart';
import '../widgets/artwork.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';

/// Inicio: saludo según la hora y lo más escuchado (álbumes, artistas, listas, canciones).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenLibrary});

  /// Ir a la pestaña Biblioteca (por ejemplo, si todavía no hay música).
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([libraryIndex, playStats, playlists, uiSettings, animations]),
        builder: (context, _) {
          final (library, picks) = _picks();
          final sections = library.isEmpty ? <Widget>[] : _sections(context, library, picks);
          final background = Theme.of(context).scaffoldBackgroundColor;
          return Stack(
            children: [
              // El degradado de la hora queda quieto detrás; el contenido pasa por encima.
              const Positioned(top: 0, left: 0, right: 0, height: 380, child: _MoodBackdrop()),
              CustomScrollView(
                slivers: [
                  // Franja de la barra de estado: transparente arriba, opaca al desplazar.
                  SliverAppBar(
                    pinned: true,
                    toolbarHeight: 0,
                    automaticallyImplyLeading: false,
                    backgroundColor: WidgetStateColor.resolveWith(
                      (states) => states.contains(WidgetState.scrolledUnder) ? background : Colors.transparent,
                    ),
                  ),
                  const SliverToBoxAdapter(child: _Greeting()),
                  if (library.isEmpty)
                    SliverFillRemaining(hasScrollBody: false, child: _EmptyHome(onOpenLibrary: onOpenLibrary))
                  else
                    SliverList.list(
                      children: [
                        for (var i = 0; i < sections.length; i++) _Entrance(order: i, child: sections[i]),
                        const SizedBox(height: 24),
                      ],
                    ),
                ],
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
    return [
      _QuickActions(library: library),
      if (picks.recent.isNotEmpty)
        _Section(
          title: 'Escuchadas recientemente',
          height: 196,
          itemCount: picks.recent.length,
          itemBuilder: (context, i) => _SongCard(songs: picks.recent, index: i),
        ),
      if (picks.topAlbums.isNotEmpty)
        _Section(
          title: history ? 'Tus álbumes principales' : 'Álbumes recientes',
          height: 196,
          itemCount: picks.topAlbums.length,
          itemBuilder: (context, i) => AlbumCard(album: picks.topAlbums[i], size: 140),
        ),
      if (picks.topArtists.isNotEmpty)
        _Section(
          title: history ? 'Artistas principales' : 'Tus artistas',
          height: 150,
          itemCount: picks.topArtists.length,
          itemBuilder: (context, i) => _ArtistCircle(artist: picks.topArtists[i]),
        ),
      if (lists.isNotEmpty)
        _Section(
          title: 'Tus listas',
          height: 196,
          itemCount: lists.length,
          itemBuilder: (context, i) => _PlaylistCard(playlist: lists[i], library: libraryIndex.value),
        ),
      if (picks.topSongs.isNotEmpty)
        _TopSongs(title: history ? 'Más escuchadas' : 'Agregadas recientemente', songs: picks.topSongs),
    ];
  }
}

/// Encabezado con el saludo, la fecha y un degradado del color de la hora del día.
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

  ({IconData icon, Color color}) get _mood => moodFor(_now);

  @override
  Widget build(BuildContext context) {
    final mood = _mood;
    final name = uiSettings.name;
    final greeting = greetingFor(_now);
    final date = '${_days[_now.weekday - 1]} ${_now.day} de ${_months[_now.month - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => askUserName(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(mood.icon, color: mood.color, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        date[0].toUpperCase() + date.substring(1),
                        style: TextStyle(color: context.textMuted, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    name.isEmpty ? greeting : '$greeting,\n$name',
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, height: 1.1),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name.isEmpty ? 'Toca aquí para decirme tu nombre' : '¿Qué quieres escuchar hoy?',
                    style: TextStyle(color: context.textMuted),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showAppSettings(context),
          ),
        ],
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => player.playQueue(library, Random().nextInt(library.length), shuffle: true),
              icon: const Icon(Icons.shuffle_rounded),
              label: const Text('Aleatorio'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => PlaylistScreen(playlistId: favorites.id)),
              ),
              icon: const Icon(Icons.favorite_rounded, color: kAccent),
              label: const Text('Favoritas'),
            ),
          ),
        ],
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
        _SectionTitle(title),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: itemCount,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: itemBuilder,
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        child: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      );
}

class _SongCard extends StatelessWidget {
  const _SongCard({required this.songs, required this.index});

  final List<Song> songs;
  final int index;

  @override
  Widget build(BuildContext context) {
    final song = songs[index];
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => player.playQueue(songs, index, shuffle: false),
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Artwork(path: song.path, size: 140, radius: 8),
            const SizedBox(height: 6),
            Text(song.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(song.artist,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.textMuted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _ArtistCircle extends StatelessWidget {
  const _ArtistCircle({required this.artist});

  final Artist artist;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(60),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ArtistScreen(artist: artist)),
      ),
      child: SizedBox(
        width: 104,
        child: Column(
          children: [
            ClipOval(child: Artwork(path: artist.coverPath, size: 104, radius: 0)),
            const SizedBox(height: 8),
            Text(artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist, required this.library});

  final Playlist playlist;
  final Map<String, Song> library;

  @override
  Widget build(BuildContext context) {
    final count = PlaylistStore.songsOf(playlist, library).length;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PlaylistScreen(playlistId: playlist.id)),
      ),
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PlaylistCover(playlist: playlist, size: 140, radius: 8),
            const SizedBox(height: 6),
            Text(playlist.name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('$count ${count == 1 ? 'canción' : 'canciones'}',
                style: TextStyle(color: context.textMuted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _TopSongs extends StatelessWidget {
  const _TopSongs({required this.title, required this.songs});

  final String title;
  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title),
        Builder(
          builder: (context) => Column(
            children: [
              for (var i = 0; i < songs.length; i++)
                SongTile(
                  queue: songs,
                  index: i,
                  subtitle: playStats.count(songs[i].path) > 0
                      ? '${songs[i].artist} · ${playStats.count(songs[i].path)} '
                          '${playStats.count(songs[i].path) == 1 ? 'reproducción' : 'reproducciones'}'
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({required this.onOpenLibrary});

  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.library_music_outlined, size: 64, color: context.textFaint),
            const SizedBox(height: 16),
            const Text('Aquí verás tu música favorita', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            Text('Cuando la biblioteca termine de cargar, o agregues una carpeta con canciones.',
                textAlign: TextAlign.center, style: TextStyle(color: context.textMuted)),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onOpenLibrary, child: const Text('Ir a la biblioteca')),
          ],
        ),
      );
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
    return AnimatedContainer(
      duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 800)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.4), color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
