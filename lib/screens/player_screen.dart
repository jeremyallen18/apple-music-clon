import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models/song.dart';
import '../services/animation_settings.dart';
import '../services/player_controller.dart';
import '../services/playlist_store.dart';
import '../services/tag_editor.dart';
import '../services/ui_settings.dart';
import '../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/current_song_background.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/player_lyrics.dart';
import '../widgets/player_sheets.dart';
import 'animation_settings_screen.dart';
import 'edit_tags_screen.dart';
import 'lyrics_screen.dart';
import 'queue_screen.dart';
import 'sound_screen.dart';
import '../widgets/lyrics_language_picker.dart';

/// Duración de una animación del grupo [kind]: cero si el usuario lo desactivó.
Duration _a(AnimationKind kind, int ms) => animations.duration(kind, Duration(milliseconds: ms));

/// Reproductor a pantalla completa.
/// - Deslizar hacia abajo: se cierra.
/// - Deslizar la portada a la izquierda o derecha: siguiente o anterior.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  static Route<void> route() => PageRouteBuilder(
        opaque: false,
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

  void _onVerticalUpdate(DragUpdateDetails d) {
    _dy.value = (_dy.value + d.delta.dy).clamp(0.0, double.infinity);
  }

  void _onVerticalEnd(DragEndDetails d) {
    final height = MediaQuery.sizeOf(context).height;
    if ((d.primaryVelocity ?? 0) > 300 || _dy.value > height * 0.25) {
      Navigator.of(context).pop();
    } else {
      _dy.animateTo(0, duration: _a(AnimationKind.screens, 300), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _dy,
      builder: (context, child) => Transform.translate(offset: Offset(0, _dy.value), child: child),
      child: GestureDetector(
        onVerticalDragUpdate: _onVerticalUpdate,
        onVerticalDragEnd: _onVerticalEnd,
        child: Scaffold(
          body: CurrentSongBackground(
            child: SafeArea(
              child: ListenableBuilder(
                listenable: Listenable.merge([player, playlists, animations]),
                builder: (context, _) {
                  final song = player.current;
                  if (song == null) {
                    return const Center(child: Text('Nada en reproducción'));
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
    return LayoutBuilder(builder: (context, constraints) {
      // La portada se dibuja a un tamaño fijo y se reduce con FittedBox
      // cuando se abren las opciones extra (así no se vuelve a decodificar).
      final artSize = (constraints.maxWidth - 64).clamp(120.0, 600.0);
      return Column(
        children: [
          _Header(song: song),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _SwipeArtwork(song: song, size: artSize),
                ),
              ),
            ),
          ),
          PlayerLyrics(
            song: song,
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LyricsScreen())),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 28, right: 16),
            child: Row(
              children: [
                Expanded(child: _SongTitle(song: song)),
                _FavoriteButton(song: song),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SeekBar(),
          const SizedBox(height: 8),
          const _Controls(),
          const SizedBox(height: 8),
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
          const SizedBox(height: 12),
        ],
      );
    });
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 56),
        const Spacer(),
        IconButton(
          tooltip: 'Cerrar',
          iconSize: 36,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showPlayerSettings(context, song),
          ),
        ),
      ],
    );
  }
}

/// Hoja de ajustes del reproductor: editar la canción, sonido, velocidad, temporizador.
Future<void> showPlayerSettings(BuildContext context, Song song) {
  void go(BuildContext sheetContext, VoidCallback action) {
    Navigator.pop(sheetContext);
    action();
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true, // Crece según su contenido y se desplaza si no cabe.
    builder: (sheetContext) => SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([player, uiSettings]),
        builder: (_, __) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: Artwork(path: song.path, size: 44),
                title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const Divider(height: 8),
              if (TagEditor.canEdit(song.path))
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: const Text('Editar datos de la canción'),
                  subtitle: const Text('Título, artista, álbum, portada…'),
                  onTap: () => go(sheetContext, () => EditTagsScreen.open(context, song)),
                ),
              ListTile(
                leading: const Icon(Icons.equalizer_rounded),
                title: const Text('Sonido'),
                subtitle: const Text('Ecualizador y transición entre canciones'),
                onTap: () => go(sheetContext, () => Navigator.of(context).push(SoundScreen.route())),
              ),
              ListTile(
                leading: const Icon(Icons.speed_rounded),
                title: const Text('Velocidad'),
                trailing: Text(speedLabel(player.speed),
                    style: TextStyle(fontWeight: FontWeight.bold, color: player.speed == 1 ? Colors.white70 : kAccent)),
                onTap: () => go(sheetContext, () => showSpeedSheet(context)),
              ),
              ListTile(
                leading: Icon(Icons.bedtime_outlined, color: player.sleepTimerActive ? kAccent : null),
                title: const Text('Temporizador'),
                trailing: player.sleepTimerActive
                    ? const SleepTimerStatus(
                        short: true,
                        style: TextStyle(color: kAccent, fontWeight: FontWeight.w600),
                      )
                    : null,
                onTap: () => go(sheetContext, () => showSleepTimerSheet(context)),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.subtitles_outlined),
                title: const Text('Letra en el reproductor'),
                subtitle: const Text('Muestra la línea que suena entre la portada y el título'),
                value: uiSettings.playerLyrics,
                onChanged: uiSettings.setPlayerLyrics,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text('Idioma de la letra'),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: LyricsLanguagePicker(),
              ),
              ListTile(
                leading: const Icon(Icons.animation_rounded),
                title: const Text('Animaciones'),
                subtitle: Text(animations.enabled ? 'Elige cuáles quieres ver' : 'Desactivadas'),
                onTap: () => go(sheetContext, () => Navigator.of(context).push(AnimationSettingsScreen.route())),
              ),
            ],
          ),
        ),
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
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Artwork(path: widget.song.path, size: widget.size, radius: 12),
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

/// Título y artista; al cambiar de canción el texto entra deslizándose.
class _SongTitle extends StatelessWidget {
  const _SongTitle({required this.song});

  final Song song;

  @override
  Widget build(BuildContext context) {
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
          Text(song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${song.artist} · ${song.album}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, color: Colors.white70)),
        ],
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar();

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragValue; // Mientras se arrastra, no se sigue la posición real.

  @override
  Widget build(BuildContext context) {
    final dragging = _dragValue != null;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.duration,
      builder: (context, total, _) => ValueListenableBuilder<Duration>(
        valueListenable: player.position,
        builder: (context, pos, _) {
          final max = total.inMilliseconds.toDouble();
          final value = (_dragValue ?? pos.inMilliseconds.toDouble()).clamp(0.0, max <= 0 ? 0.0 : max);
          final shown = Duration(milliseconds: value.round());
          return Column(
            children: [
              // Al arrastrar, la barra se engrosa para que se note que se está tocando.
              TweenAnimationBuilder<double>(
                tween: Tween(end: dragging ? 1 : 0),
                duration: _a(AnimationKind.controls, 200),
                curve: Curves.easeOut,
                builder: (context, t, slider) => SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4 + 4 * t,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white24,
                    thumbColor: Colors.white,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6 + 3 * t),
                    overlayShape: SliderComponentShape.noOverlay,
                  ),
                  child: slider!,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: SizedBox(
                    height: 24,
                    child: Slider(
                      min: 0,
                      max: max <= 0 ? 1 : max,
                      value: max <= 0 ? 0 : value,
                      onChanged: max <= 0 ? null : (v) => setState(() => _dragValue = v),
                      onChangeEnd: (v) {
                        player.seek(Duration(milliseconds: v.round()));
                        setState(() => _dragValue = null);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: dragging ? Colors.white : Colors.white70,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(shown)),
                      Text('-${formatDuration(total - shown)}'),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Encoge un poco lo que contiene mientras se mantiene presionado.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, this.scale = 0.86});

  final Widget child;
  final double scale;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!animations.allows(AnimationKind.controls)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: Duration(milliseconds: _pressed ? 90 : 220),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    final repeatIcon = player.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _PressScale(
          child: IconButton(
            tooltip: 'Aleatorio',
            iconSize: 26,
            color: player.shuffle ? kAccent : Colors.white70,
            icon: const Icon(Icons.shuffle_rounded),
            onPressed: player.toggleShuffle,
          ),
        ),
        _PressScale(
          child: IconButton(
            tooltip: 'Anterior',
            iconSize: 48,
            icon: const Icon(Icons.skip_previous_rounded),
            onPressed: player.skipToPrevious,
          ),
        ),
        const _PressScale(scale: 0.9, child: _PlayPauseButton()),
        _PressScale(
          child: IconButton(
            tooltip: 'Siguiente',
            iconSize: 48,
            icon: const Icon(Icons.skip_next_rounded),
            onPressed: player.hasNext ? player.skipToNext : null,
          ),
        ),
        _PressScale(
          child: IconButton(
            tooltip: switch (player.loop) {
              LoopMode.off => 'Repetir: no',
              LoopMode.all => 'Repetir: todas',
              LoopMode.one => 'Repetir: una',
            },
            iconSize: 26,
            color: player.loop == LoopMode.off ? Colors.white70 : kAccent,
            icon: AnimatedSwitcher(
              duration: _a(AnimationKind.controls, 200),
              transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
              child: Icon(repeatIcon, key: ValueKey(repeatIcon)),
            ),
            onPressed: player.cycleLoop,
          ),
        ),
      ],
    );
  }
}

/// Botón de reproducir/pausar con el ícono que se transforma.
class _PlayPauseButton extends StatefulWidget {
  const _PlayPauseButton();

  @override
  State<_PlayPauseButton> createState() => _PlayPauseButtonState();
}

class _PlayPauseButtonState extends State<_PlayPauseButton> with SingleTickerProviderStateMixin {
  late final AnimationController _icon = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: player.isPlaying ? 1 : 0,
  );

  @override
  void dispose() {
    _icon.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = player.isPlaying;
    if (!animations.allows(AnimationKind.controls)) {
      _icon.value = playing ? 1 : 0; // Sin animación: cambia de golpe.
    } else if (playing && _icon.status != AnimationStatus.forward && _icon.value < 1) {
      _icon.forward();
    } else if (!playing && _icon.status != AnimationStatus.reverse && _icon.value > 0) {
      _icon.reverse();
    }
    return IconButton.filled(
      tooltip: playing ? 'Pausar' : 'Reproducir',
      iconSize: 52,
      style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
      icon: AnimatedIcon(icon: AnimatedIcons.play_pause, progress: _icon),
      onPressed: player.togglePlay,
    );
  }
}

/// Fila inferior: solo letra, cola y el botón que muestra el resto de opciones.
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
        _PressScale(
          child: IconButton(
            tooltip: 'Letra',
            iconSize: 26,
            color: Colors.white70,
            icon: const Icon(Icons.lyrics_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LyricsScreen()),
            ),
          ),
        ),
        _PressScale(
          child: IconButton(
            tooltip: expanded ? 'Menos opciones' : 'Más opciones',
            iconSize: 28,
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
        _PressScale(
          child: IconButton(
            tooltip: 'Cola',
            iconSize: 26,
            color: Colors.white70,
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const QueueScreen()),
            ),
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
        child: Text(speedLabel(player.speed), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
      _OptionButton(
        label: player.sleepTimerActive ? null : 'Temporizador',
        active: player.sleepTimerActive,
        onTap: () => showSleepTimerSheet(context),
        footer: player.sleepTimerActive
            ? const SleepTimerStatus(
                short: true,
                style: TextStyle(color: kAccent, fontSize: 11, fontWeight: FontWeight.w600),
              )
            : null,
        child: const Icon(Icons.bedtime_outlined, size: 26),
      ),
      _OptionButton(
        label: 'Agregar',
        onTap: () => showAddToPlaylist(context, [song]),
        child: const Icon(Icons.library_add_rounded, size: 26),
      ),
      if (TagEditor.canEdit(song.path))
        _OptionButton(
          label: 'Editar',
          onTap: () => EditTagsScreen.open(context, song),
          child: const Icon(Icons.edit_rounded, size: 26),
        ),
      _OptionButton(
        label: 'Sonido',
        onTap: () => Navigator.of(context).push(SoundScreen.route()),
        child: const Icon(Icons.equalizer_rounded, size: 26),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < items.length; i++)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: _a(AnimationKind.screens, 260 + 50 * i),
              curve: Interval(i * 0.12, 1, curve: Curves.easeOutCubic),
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
              ),
              child: items[i],
            ),
        ],
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.child, required this.onTap, this.label, this.footer, this.active = false});

  final Widget child;
  final VoidCallback onTap;
  final String? label;
  final Widget? footer;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? kAccent : Colors.white70;
    return _PressScale(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 28,
                child: Center(
                  child: IconTheme.merge(
                    data: IconThemeData(color: color),
                    child: DefaultTextStyle.merge(style: TextStyle(color: color), child: child),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              footer ?? Text(label ?? '', style: TextStyle(fontSize: 11, color: color)),
            ],
          ),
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
    return _PressScale(
      child: IconButton(
        tooltip: liked ? 'Quitar de Favoritos' : 'Agregar a Favoritos',
        iconSize: 30,
        color: liked ? kAccent : Colors.white70,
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
