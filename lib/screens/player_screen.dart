import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models/song.dart';
import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../services/tag_editor.dart';
import '../services/ui_settings.dart';
import '../utils/layout.dart';
import '../widgets/app_sheet.dart';
import '../widgets/artwork.dart';
import '../widgets/current_song_background.dart';
import '../widgets/grouped_list.dart';
import '../widgets/list_rows.dart';
import '../widgets/lyrics_language_picker.dart';
import '../widgets/player_lyrics.dart';
import '../widgets/player_sheets.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/pressable.dart';
import '../widgets/transport.dart';
import 'album_screen.dart';
import 'animation_settings_screen.dart';
import 'artist_screen.dart';
import 'edit_tags_screen.dart';
import 'lyrics_screen.dart';
import 'queue_screen.dart';
import 'sound_screen.dart';

/// Duración de una animación del grupo [kind]: cero si el usuario lo desactivó.
Duration _a(AnimationKind kind, int ms) => animations.duration(kind, Duration(milliseconds: ms));

/// Reproductor a pantalla completa.
/// - Deslizar hacia abajo (o tocar la barrita de arriba): se cierra.
/// - Deslizar la portada a la izquierda o derecha: siguiente o anterior.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  // Ruta opaca: con el reproductor abierto, Flutter deja de dibujar la pantalla
  // de abajo (con sus desenfoques y animaciones). Mientras sube o baja, y al
  // arrastrarlo para cerrar (ver _showScreenBelow), la de abajo sí se ve.
  static Route<void> route() => PageRouteBuilder(
        transitionDuration: _a(AnimationKind.screens, 350),
        reverseTransitionDuration: _a(AnimationKind.screens, 250),
        pageBuilder: (_, __, ___) => const AlwaysDark(child: PlayerScreen()),
        transitionsBuilder: (_, animation, __, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
          ),
          child: child,
        ),
      );

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with SingleTickerProviderStateMixin {
  /// Las opciones extra se recuerdan abiertas o cerradas durante la sesión.
  static bool _showMore = false;

  /// Desplazamiento vertical mientras se arrastra para cerrar.
  late final AnimationController _dy = AnimationController.unbounded(vsync: this);

  @override
  void dispose() {
    _dy.dispose();
    super.dispose();
  }

  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  /// Al arrastrar para cerrar debe verse la pantalla de abajo; en reposo se
  /// vuelve a tapar para no dibujarla. Solo con la ruta ya abierta: mientras
  /// anima, Flutter la mantiene visible por su cuenta.
  void _showScreenBelow(bool show) {
    final route = _route;
    if (route == null || route.overlayEntries.isEmpty) return;
    if (!show && !(route.isActive && (route.animation?.isCompleted ?? false))) return;
    route.overlayEntries.first.opaque = !show;
  }

  void _onVerticalStart(DragStartDetails d) => _showScreenBelow(true);

  void _onVerticalUpdate(DragUpdateDetails d) {
    _dy.value = (_dy.value + d.delta.dy).clamp(0.0, double.infinity);
  }

  void _onVerticalEnd(DragEndDetails d) {
    final height = MediaQuery.sizeOf(context).height;
    if ((d.primaryVelocity ?? 0) > 300 || _dy.value > height * 0.25) {
      Navigator.of(context).pop();
    } else {
      _snapBack();
    }
  }

  void _snapBack() {
    _dy.animateTo(0, duration: _a(AnimationKind.screens, 300), curve: Curves.easeOutCubic).whenCompleteOrCancel(() {
      if (mounted && _dy.value == 0) _showScreenBelow(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _dy,
      builder: (context, child) {
        // Al arrastrarlo hacia abajo, se ve como una tarjeta con las esquinas redondeadas.
        // El ClipRRect siempre está (sin recortar en reposo): si apareciera recién al
        // arrastrar, el árbol cambiaría a mitad del gesto y este se perdería.
        final radius = (_dy.value / 6).clamp(0.0, 28.0);
        return Transform.translate(
          offset: Offset(0, _dy.value),
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
            clipBehavior: radius == 0 ? Clip.none : Clip.antiAlias,
            child: child,
          ),
        );
      },
      child: GestureDetector(
        onVerticalDragStart: _onVerticalStart,
        onVerticalDragUpdate: _onVerticalUpdate,
        onVerticalDragEnd: _onVerticalEnd,
        onVerticalDragCancel: _snapBack,
        child: Scaffold(
          body: CurrentSongBackground(
            child: SafeArea(
              child: ListenableBuilder(
                listenable: Listenable.merge([player, playlists, animations]),
                builder: (context, _) {
                  final song = player.current;
                  if (song == null) {
                    return Column(
                      children: [
                        _Grabber(onTap: () => Navigator.of(context).pop()),
                        const Expanded(
                          child: Center(child: Text('Nada en reproducción', style: TextStyle(color: Colors.white70))),
                        ),
                      ],
                    );
                  }
                  return _content(context, song);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Song song) {
    if (context.isLandscape) return _sideBySide(context, song);
    return LayoutBuilder(builder: (context, constraints) {
      // La portada se dibuja a un tamaño fijo y se reduce con FittedBox
      // cuando se abren las opciones extra (así no se vuelve a decodificar).
      final artSize = (constraints.maxWidth - 56).clamp(120.0, 600.0);
      return Column(
        children: [
          _Grabber(onTap: () => Navigator.of(context).pop()),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _SwipeArtwork(song: song, size: artSize),
                ),
              ),
            ),
          ),
          ..._details(song),
          const SizedBox(height: 10),
        ],
      );
    });
  }

  /// En horizontal no cabe todo en una columna: la portada va a la izquierda,
  /// con la barrita de cerrar encima, y el título con los controles a la
  /// derecha, que así aprovechan todo el alto.
  Widget _sideBySide(BuildContext context, Song song) {
    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              _Grabber(onTap: () => Navigator.of(context).pop()),
              Expanded(
                child: LayoutBuilder(builder: (context, constraints) {
                  final artSize = min(constraints.maxWidth - 48, constraints.maxHeight - 32).clamp(120.0, 600.0);
                  return Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _SwipeArtwork(song: song, size: artSize),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            // La línea de letra cede su lugar a las opciones extra y en pantallas
            // bajas (la letra completa sigue en el botón Letra).
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final lyrics = !_showMore && constraints.maxHeight >= 340 * textScale;
            return _CenterOrScroll(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _details(song, lyrics: lyrics),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// Letra, título, progreso, controles y opciones: debajo de la portada en
  /// vertical y a su lado en horizontal. Sin [lyrics] no muestra la línea de letra.
  List<Widget> _details(Song song, {bool lyrics = true}) {
    return [
      AnimatedSize(
        duration: _a(AnimationKind.screens, 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: lyrics
            ? PlayerLyrics(
                song: song,
                onTap: () => Navigator.of(context).push(LyricsScreen.route()),
              )
            : const SizedBox(width: double.infinity),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.only(left: 28, right: 14),
        child: Row(
          children: [
            Expanded(child: _SongTitle(song: song)),
            _FavoriteButton(song: song),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const SeekBar(),
      const SizedBox(height: 2),
      const _Controls(),
      const SizedBox(height: 2),
      _BottomBar(
        expanded: _showMore,
        onToggle: () => setState(() => _showMore = !_showMore),
      ),
      AnimatedSize(
        duration: _a(AnimationKind.screens, 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _showMore ? _MoreOptions(song: song) : const SizedBox(width: double.infinity),
      ),
    ];
  }
}

/// Centra [child] en el alto disponible. Si no cabe (letra en pantalla,
/// opciones abiertas o texto grande), se desplaza en lugar de cortarse.
/// Mientras cabe no se puede desplazar, así deslizar hacia abajo sigue cerrando el reproductor.
class _CenterOrScroll extends StatelessWidget {
  const _CenterOrScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      );
}

/// Barrita de arriba: indica que la pantalla se cierra deslizando hacia abajo.
/// Al tocarla también se cierra.
class _Grabber extends StatelessWidget {
  const _Grabber({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Cerrar el reproductor',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 32,
          width: 120,
          child: Center(
            child: Container(
              width: 38,
              height: 5,
              decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ajustes del reproductor: letra en pantalla, idioma de la letra y animaciones.
Future<void> showPlayerPreferences(BuildContext context) {
  return showAppSheet<void>(
    context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: Listenable.merge([uiSettings, animations]),
      builder: (_, __) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: 'Ajustes del reproductor'),
          SettingsSwitchRow(
            icon: const RowIcon(Icons.subtitles_rounded, color: Color(0xffff9f0a)),
            title: 'Letra en el reproductor',
            subtitle: 'La línea que suena, entre la portada y el título',
            value: uiSettings.playerLyrics,
            onChanged: uiSettings.setPlayerLyrics,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                RowIcon(Icons.translate_rounded, color: Color(0xff0a84ff)),
                SizedBox(width: 14),
                Text('Idioma de la letra', style: TextStyle(fontSize: 16)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: LyricsLanguagePicker(),
          ),
          SettingsRow(
            icon: const RowIcon(Icons.animation_rounded, color: Color(0xffbf5af2)),
            title: 'Animaciones',
            value: animations.enabled ? 'Activadas' : 'Desactivadas',
            showChevron: true,
            onTap: () {
              Navigator.pop(sheetContext);
              Navigator.of(context).push(AnimationSettingsScreen.route());
            },
          ),
        ],
      ),
    ),
  );
}

/// Portada que sigue al dedo: al soltarla lejos (o rápido) cambia de canción.
/// También se encoge un poco en pausa y "rebota" al cambiar con los botones.
class _SwipeArtwork extends StatefulWidget {
  const _SwipeArtwork({required this.song, required this.size});

  final Song song;
  final double size;

  @override
  State<_SwipeArtwork> createState() => _SwipeArtworkState();
}

class _SwipeArtworkState extends State<_SwipeArtwork> with TickerProviderStateMixin {
  late final AnimationController _dx = AnimationController.unbounded(vsync: this);
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  bool _switching = false;

  double get _width => widget.size + 64;

  @override
  void didUpdateWidget(_SwipeArtwork old) {
    super.didUpdateWidget(old);
    // Cambió la canción con los botones: pequeña entrada con rebote.
    if (old.song.path != widget.song.path && !_switching && animations.allows(AnimationKind.artwork)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _dx.dispose();
    _pop.dispose();
    super.dispose();
  }

  bool _canGo(double direction) => direction < 0 ? player.hasNext : player.hasPrevious;

  void _onDragUpdate(DragUpdateDetails d) {
    if (_switching) return;
    final next = _dx.value + d.delta.dx;
    // Sin canción hacia ese lado: se mueve poco, como una goma.
    _dx.value = _canGo(next) ? next : _dx.value + d.delta.dx * 0.25;
  }

  Future<void> _onDragEnd(DragEndDetails d) async {
    if (_switching) return;
    final offset = _dx.value;
    final velocity = d.primaryVelocity ?? 0;
    final farEnough = offset.abs() > _width * 0.3;
    final fastEnough = velocity.abs() > 700 && velocity.sign == offset.sign;
    if (offset == 0 || !(farEnough || fastEnough) || !_canGo(offset)) {
      await _dx.animateTo(0, duration: _a(AnimationKind.artwork, 350), curve: Curves.easeOutBack);
      return;
    }

    _switching = true;
    final toLeft = offset < 0;
    HapticFeedback.selectionClick();
    await _dx.animateTo(toLeft ? -_width : _width, duration: _a(AnimationKind.artwork, 180), curve: Curves.easeIn);
    toLeft ? player.skipToNext() : player.previousTrack();
    // La nueva portada entra por el lado contrario.
    _dx.value = toLeft ? _width * 0.6 : -_width * 0.6;
    if (mounted) {
      await _dx.animateTo(0, duration: _a(AnimationKind.artwork, 320), curve: Curves.easeOutCubic);
    }
    _switching = false;
  }

  @override
  Widget build(BuildContext context) {
    // En su propia capa: al deslizarla, girarla o escalarla solo se mueve la
    // capa, sin volver a dibujar la sombra difuminada ni la imagen.
    final art = Hero(
      tag: 'artwork',
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 32, offset: Offset(0, 14))],
          ),
          child: Artwork(path: widget.song.path, size: widget.size, radius: 14),
        ),
      ),
    );

    final animated = animations.allows(AnimationKind.artwork);
    return GestureDetector(
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: AnimatedScale(
        // En pausa la portada se encoge, como en Apple Music.
        scale: player.isPlaying || !animated ? 1 : 0.86,
        duration: _a(AnimationKind.artwork, 450),
        curve: player.isPlaying ? Curves.easeOutBack : Curves.easeOutCubic,
        child: AnimatedBuilder(
          animation: Listenable.merge([_dx, _pop]),
          builder: (context, child) {
            // Sin animaciones de portada, se desliza sin inclinarse ni desvanecerse.
            final drag = animated ? (_dx.value.abs() / _width).clamp(0.0, 1.0) : 0.0;
            final pop = Curves.easeOutBack.transform(_pop.value);
            return Transform.translate(
              offset: Offset(_dx.value, 0),
              child: Transform.rotate(
                angle: animated ? _dx.value / _width * 0.08 : 0,
                child: Transform.scale(
                  scale: (0.92 + 0.08 * pop) * (1 - drag * 0.1),
                  child: Opacity(
                    opacity: ((1 - drag * 0.6) * (0.4 + 0.6 * _pop.value)).clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
              ),
            );
          },
          child: art,
        ),
      ),
    );
  }
}

/// Título, artista y álbum; al cambiar de canción el texto entra deslizándose.
/// Tocar el artista o el álbum cierra el reproductor y los abre.
class _SongTitle extends StatefulWidget {
  const _SongTitle({required this.song});

  final Song song;

  @override
  State<_SongTitle> createState() => _SongTitleState();
}

class _SongTitleState extends State<_SongTitle> {
  late final _artistTap = TapGestureRecognizer()..onTap = _openArtist;
  late final _albumTap = TapGestureRecognizer()..onTap = _openAlbum;

  @override
  void dispose() {
    _artistTap.dispose();
    _albumTap.dispose();
    super.dispose();
  }

  void _go(Route<void> route) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(route);
  }

  void _openArtist() {
    final artist = ArtistScreen.artistNamed(widget.song.artist);
    if (artist != null) _go(ArtistScreen.route(artist));
  }

  void _openAlbum() {
    final album = AlbumScreen.albumOf(widget.song);
    if (album != null) _go(AlbumScreen.route(album));
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final hasAlbum = song.album != kUnknownAlbum;
    return AnimatedSwitcher(
      duration: _a(AnimationKind.controls, 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey(song.path),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            song.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.2),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: song.artist, recognizer: _artistTap),
              if (hasAlbum) ...[
                const TextSpan(text: ' · '),
                TextSpan(text: song.album, recognizer: _albumTap),
              ],
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, color: Colors.white60, height: 1.3),
          ),
        ],
      ),
    );
  }
}

/// Aleatorio, anterior, reproducir/pausar, siguiente y repetir.
/// Escucha al reproductor por su cuenta: la pantalla lo crea como `const`, y
/// Flutter no vuelve a construir un widget `const` cuando se reconstruye su padre.
class _Controls extends StatelessWidget {
  const _Controls();

  /// Ancho que necesitan los cinco botones con sus márgenes (y un poco de aire entre ellos).
  static const _minWidth = 344.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        // Con menos ancho (horizontal en un teléfono chico) se achican en lugar de desbordarse.
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: max(constraints.maxWidth, _minWidth),
            child: ListenableBuilder(listenable: player, builder: (context, _) => _buttons()),
          ),
        ),
      );

  Widget _buttons() {
    final repeatIcon = player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _ToggleButton(
            tooltip: player.shuffle ? 'Aleatorio: sí' : 'Aleatorio: no',
            active: player.shuffle,
            icon: const Icon(Icons.shuffle_rounded),
            onPressed: player.toggleShuffle,
          ),
          PressScale(
            child: IconButton(
              tooltip: 'Anterior',
              iconSize: 46,
              color: Colors.white,
              icon: const Icon(Icons.fast_rewind_rounded),
              onPressed: player.skipToPrevious,
            ),
          ),
          PressScale(
            scale: 0.86,
            child: IconButton(
              tooltip: player.isPlaying ? 'Pausar' : 'Reproducir',
              iconSize: 68,
              color: Colors.white,
              icon: PlayPauseIcon(playing: player.isPlaying, size: 68, color: Colors.white),
              onPressed: player.togglePlay,
            ),
          ),
          PressScale(
            child: IconButton(
              tooltip: 'Siguiente',
              iconSize: 46,
              color: Colors.white,
              disabledColor: Colors.white30,
              icon: const Icon(Icons.fast_forward_rounded),
              onPressed: player.hasNext ? player.skipToNext : null,
            ),
          ),
          _ToggleButton(
            tooltip: switch (player.loop) {
              LoopMode.off => 'Repetir: no',
              LoopMode.all => 'Repetir: todas',
              LoopMode.one => 'Repetir: una',
            },
            active: player.loop != LoopMode.off,
            icon: AnimatedSwitcher(
              duration: _a(AnimationKind.controls, 200),
              transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
              child: Icon(repeatIcon, key: ValueKey(repeatIcon)),
            ),
            onPressed: player.cycleLoop,
          ),
        ],
      ),
    );
  }
}

/// Aleatorio y repetir: encendidos se ven como una pastilla clara con el ícono oscuro.
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({required this.tooltip, required this.active, required this.icon, required this.onPressed});

  final String tooltip;
  final bool active;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: Semantics(
        toggled: active,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: AnimatedContainer(
            duration: _a(AnimationKind.controls, 200),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: active ? Colors.white.withValues(alpha: 0.9) : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: IconTheme.merge(
              data: IconThemeData(size: 22, color: active ? const Color(0xff1c1c1e) : Colors.white60),
              child: Center(child: icon),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila inferior: letra, cola y el botón que muestra el resto de opciones.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.expanded, required this.onToggle});

  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    // Si hay algo activo entre las opciones ocultas, se avisa con un punto.
    final hiddenActive = !expanded && (player.speed != 1 || player.sleepTimerActive);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        PressScale(
          child: IconButton(
            tooltip: 'Letra',
            iconSize: 24,
            color: Colors.white70,
            icon: const Icon(Icons.lyrics_outlined),
            onPressed: () => Navigator.of(context).push(LyricsScreen.route()),
          ),
        ),
        PressScale(
          child: IconButton(
            tooltip: expanded ? 'Menos opciones' : 'Más opciones',
            iconSize: 26,
            color: expanded ? Colors.white : Colors.white70,
            onPressed: onToggle,
            icon: Badge(
              isLabelVisible: hiddenActive,
              smallSize: 8,
              backgroundColor: kAccent,
              child: AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: _a(AnimationKind.controls, 280),
                curve: Curves.easeOutCubic,
                child: Icon(expanded ? Icons.expand_less_rounded : Icons.more_horiz_rounded),
              ),
            ),
          ),
        ),
        PressScale(
          child: IconButton(
            tooltip: 'Cola',
            iconSize: 24,
            color: Colors.white70,
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => Navigator.of(context).push(QueueScreen.route()),
          ),
        ),
      ],
    );
  }
}

/// Opciones que se muestran con "Más opciones". Entran una tras otra.
class _MoreOptions extends StatelessWidget {
  const _MoreOptions({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      _OptionButton(
        label: 'Velocidad',
        active: player.speed != 1,
        onTap: () => showSpeedSheet(context),
        child: Text(speedLabel(player.speed), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      ),
      _OptionButton(
        label: 'Temporizador',
        active: player.sleepTimerActive,
        onTap: () => showSleepTimerSheet(context),
        footer: player.sleepTimerActive
            ? const SleepTimerStatus(
                short: true,
                style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              )
            : null,
        child: const Icon(Icons.bedtime_outlined, size: 22),
      ),
      _OptionButton(
        label: 'Agregar',
        onTap: () => showAddToPlaylist(context, [song]),
        child: const Icon(Icons.library_add_outlined, size: 22),
      ),
      if (TagEditor.canEdit(song.path))
        _OptionButton(
          label: 'Editar',
          onTap: () => EditTagsScreen.open(context, song),
          child: const Icon(Icons.edit_outlined, size: 22),
        ),
      _OptionButton(
        label: 'Sonido',
        onTap: () => Navigator.of(context).push(SoundScreen.route()),
        child: const Icon(Icons.equalizer_rounded, size: 22),
      ),
      _OptionButton(
        label: 'Ajustes',
        onTap: () => showPlayerPreferences(context),
        child: const Icon(Icons.tune_rounded, size: 22),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: _a(AnimationKind.screens, 260 + 50 * i),
                curve: Interval(i * 0.1, 1, curve: Curves.easeOutCubic),
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
                ),
                child: items[i],
              ),
            ),
        ],
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.child, required this.onTap, required this.label, this.footer, this.active = false});

  final Widget child;
  final VoidCallback onTap;
  final String label;
  final Widget? footer;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xff1c1c1e) : Colors.white;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: _a(AnimationKind.controls, 200),
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? Colors.white.withValues(alpha: 0.92) : Colors.white.withValues(alpha: 0.12),
              ),
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(color: color),
                  child: DefaultTextStyle.merge(style: TextStyle(color: color), child: child),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 16,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: footer ??
                    Text(label, maxLines: 1, style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    final liked = playlists.isFavorite(song.path);
    return PressScale(
      child: IconButton(
        tooltip: liked ? 'Quitar de Favoritos' : 'Agregar a Favoritos',
        iconSize: 28,
        color: liked ? kAccent : Colors.white60,
        icon: AnimatedSwitcher(
          duration: _a(AnimationKind.controls, 300),
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: CurvedAnimation(parent: animation, curve: Curves.elasticOut, reverseCurve: Curves.easeIn),
            child: child,
          ),
          child: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(liked),
          ),
        ),
        onPressed: () {
          if (!liked) HapticFeedback.lightImpact();
          playlists.toggleFavorite(song);
        },
      ),
    );
  }
}
