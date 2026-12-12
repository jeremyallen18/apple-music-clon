import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/lyrics.dart';
import '../models/song.dart';
import '../services/animation_settings.dart';
import '../services/lyrics_service.dart';
import '../services/lyrics_translator.dart';
import '../services/player_controller.dart';
import '../services/ui_settings.dart';
import 'karaoke_text.dart';

/// Letra sincronizada en el reproductor: la línea que suena y la siguiente.
/// Al avanzar, la línea actual sube y se desvanece mientras entra la nueva.
/// No ocupa lugar si está desactivada o la canción no tiene letra sincronizada.
class PlayerLyrics extends StatelessWidget {
  const PlayerLyrics({super.key, required this.song, required this.onTap});

  final Song song;

  /// Al tocarla (por ejemplo, abrir la letra completa).
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([uiSettings, LyricsService.changes, animations, lyricsTranslator]),
      builder: (context, _) => AnimatedSize(
        duration: animations.duration(AnimationKind.screens, const Duration(milliseconds: 300)),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: !uiSettings.playerLyrics
            ? const SizedBox(width: double.infinity)
            : FutureBuilder<Lyrics?>(
                future: LyricsService.load(song.path),
                builder: (context, snap) {
                  final lyrics = snap.data;
                  if (lyrics == null || !lyrics.isSynced) return const SizedBox(width: double.infinity);
                  List<String>? translation;
                  if (lyricsTranslator.showTranslation) {
                    translation = lyricsTranslator.cached(song.path, lyrics);
                    // La primera vez se traduce en segundo plano; al terminar avisa y se redibuja.
                    if (translation == null) lyricsTranslator.translate(song.path, lyrics).ignore();
                  }
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: SyncedLyricsStrip(
                      key: ValueKey(song.path),
                      lyrics: lyrics,
                      translation: translation,
                      language: lyricsTranslator.language,
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Letra sincronizada que sigue la posición del reproductor: la línea que
/// suena, completa aunque sea larga, y debajo la siguiente o su traducción.
/// Crece lo necesario para mostrar el verso entero (la portada se encoge).
class SyncedLyricsStrip extends StatefulWidget {
  const SyncedLyricsStrip({
    super.key,
    required this.lyrics,
    this.position,
    this.translation,
    this.isPlaying,
    this.language,
  });

  final Lyrics lyrics;

  /// Posición a seguir; por defecto la del reproductor (se cambia en pruebas).
  final ValueListenable<Duration>? position;

  /// Si el reproductor está sonando; por defecto el del reproductor.
  final bool Function()? isPlaying;

  /// Traducción de cada línea, en el mismo orden que la letra.
  final List<String>? translation;

  /// Cómo mostrar la letra; por defecto, la del ajuste guardado.
  final LyricsLanguage? language;

  /// Altura mínima: con versos cortos no cambia de tamaño en cada línea.
  static const height = 84.0;

  /// Tamaño de la línea que suena: más chica cuanto más larga, para que quepa entera.
  static double fontSizeFor(String text) => text.length <= 40
      ? 19
      : text.length <= 80
          ? 17
          : 15.5;

  @override
  State<SyncedLyricsStrip> createState() => _SyncedLyricsStripState();
}

class _SyncedLyricsStripState extends State<SyncedLyricsStrip> {
  late final ValueListenable<Duration> _position = widget.position ?? player.position;
  late int _index = widget.lyrics.indexAt(_position.value);

  @override
  void initState() {
    super.initState();
    _position.addListener(_onPosition);
  }

  @override
  void dispose() {
    _position.removeListener(_onPosition);
    super.dispose();
  }

  void _onPosition() {
    final i = widget.lyrics.indexAt(_position.value);
    if (i != _index && mounted) setState(() => _index = i);
  }

  String _text(int i) {
    final lines = widget.lyrics.lines;
    if (i < 0 || i >= lines.length) return '';
    return lines[i].text.isEmpty ? '♪' : lines[i].text;
  }

  String? _translated(int i) {
    final t = widget.translation;
    if (t == null || i < 0 || i >= t.length || t[i].isEmpty) return null;
    return t[i];
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language ?? lyricsTranslator.language;
    // En español se muestra la traducción; mientras no llega, la original.
    String main(int i) => language == LyricsLanguage.spanish ? (_translated(i) ?? _text(i)) : _text(i);

    // Antes de la primera línea: una nota y, debajo, lo que viene.
    final current = _index < 0 ? '♪' : main(_index);
    final translationBelow = language == LyricsLanguage.both ? _translated(_index) : null;
    final below = translationBelow ?? main(_index + 1);
    final lines = widget.lyrics.lines;
    final duration = animations.duration(AnimationKind.lyrics, const Duration(milliseconds: 420));
    final currentStyle = TextStyle(fontSize: SyncedLyricsStrip.fontSizeFor(current), height: 1.25, fontWeight: FontWeight.bold);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: SyncedLyricsStrip.height, minWidth: double.infinity),
      child: ClipRect(
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, if (current != null) current],
          ),
          // La nueva entra desde abajo; la anterior sale hacia arriba.
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey('$_index$language');
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(begin: Offset(0, incoming ? 0.3 : -0.3), end: Offset.zero).animate(animation),
                child: child,
              ),
            );
          },
          child: Padding(
            key: ValueKey('$_index$language'),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_index < 0)
                  Text(current, style: currentStyle.copyWith(color: Colors.white))
                else
                  KaraokeText(
                    text: current,
                    style: currentStyle,
                    start: lines[_index].time,
                    end: _index + 1 < lines.length ? lines[_index + 1].time : null,
                    position: _position,
                    isPlaying: widget.isPlaying ?? (widget.position != null ? () => true : () => player.isPlaying),
                    idleColor: Colors.white54,
                    animate: animations.allows(AnimationKind.lyrics),
                  ),
                if (below.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    below,
                    // La traducción se ve completa; la línea siguiente es solo un adelanto.
                    maxLines: translationBelow != null ? 4 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: translationBelow != null ? 15 : 14,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: translationBelow != null ? Colors.white70 : Colors.white54,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
