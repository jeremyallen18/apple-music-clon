import 'package:flutter/material.dart';
import '../main.dart';

import '../models/lyrics.dart';
import '../models/song.dart';
import '../services/animation_settings.dart';
import '../services/lyrics_service.dart';
import '../services/lyrics_translator.dart';
import '../services/online_lyrics.dart';
import '../services/player_controller.dart';
import '../widgets/current_song_background.dart';
import '../widgets/karaoke_text.dart';
import '../widgets/lyrics_search.dart';

/// Letra de la canción actual. Si está sincronizada, resalta la línea que suena,
/// se desplaza sola y al tocar una línea salta a ese momento.
/// Si no hay letra, la busca en internet y deja importarla.
class LyricsScreen extends StatefulWidget {
  const LyricsScreen({super.key});

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  int _version = 0; // Sube al importar o quitar una letra para volver a leerla.

  void _reload(Song song, {String? message}) {
    LyricsService.forget(song.path);
    setState(() => _version++);
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
    }
  }

  Future<void> _searchOther(Song song) async {
    final imported = await LyricsSearchScreen.open(context, song);
    if (imported == true && mounted) _reload(song, message: 'Letra importada');
  }

  Future<void> _removeImported(Song song) async {
    await LyricsService.removeImported(song.path);
    if (mounted) _reload(song, message: 'Se quitó la letra importada');
  }

  @override
  Widget build(BuildContext context) {
    return AlwaysDark(
        child: Scaffold(
      body: CurrentSongBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([player, animations, lyricsTranslator]),
            builder: (context, _) {
              final song = player.current;
              return FutureBuilder<Lyrics?>(
                key: ValueKey('${song?.path}#$_version'),
                future: song == null ? Future.value() : LyricsService.load(song.path),
                builder: (context, snap) {
                  final lyrics = snap.data;
                  final loaded = snap.connectionState == ConnectionState.done;
                  return Column(
                    children: [
                      _header(context, song, lyrics),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: animations.duration(AnimationKind.lyrics, const Duration(milliseconds: 300)),
                          child: song == null
                              ? const Center(child: Text('Nada en reproducción'))
                              : !loaded
                                  ? const Center(child: CircularProgressIndicator())
                                  : lyrics == null
                                      ? LyricsSearchPanel(
                                          key: ValueKey('search${song.path}'),
                                          song: song,
                                          header: const _NoLyricsHeader(),
                                          onImported: () => _reload(song, message: 'Letra importada'),
                                        )
                                      : _TranslatedLyrics(
                                          key: ValueKey('${song.path}#$_version'),
                                          song: song,
                                          lyrics: lyrics,
                                        ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    ));
  }

  Widget _header(BuildContext context, Song? song, Lyrics? lyrics) {
    final imported = lyrics?.source == OnlineLyrics.source;
    return ListTile(
      leading: IconButton(
        tooltip: 'Cerrar',
        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(song?.title ?? '',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(song?.artist ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: song == null || lyrics == null
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              PopupMenuButton<LyricsLanguage>(
                tooltip: 'Idioma de la letra',
                initialValue: lyricsTranslator.language,
                icon: Icon(Icons.translate_rounded,
                    color: lyricsTranslator.showTranslation ? Colors.white : Colors.white60),
                onSelected: lyricsTranslator.setLanguage,
                itemBuilder: (_) => [
                  for (final l in LyricsLanguage.values)
                    CheckedPopupMenuItem(
                      value: l,
                      checked: l == lyricsTranslator.language,
                      child: Text(l.longLabel),
                    ),
                ],
              ),
              PopupMenuButton<String>(
              tooltip: 'Opciones de letra',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => v == 'search' ? _searchOther(song) : _removeImported(song),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'search',
                  child: ListTile(leading: Icon(Icons.travel_explore_rounded), title: Text('Buscar otra letra')),
                ),
                if (imported)
                  const PopupMenuItem(
                    value: 'remove',
                    child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Quitar letra importada')),
                  ),
              ],
            ),
            ]),
    );
  }
}

class _NoLyricsHeader extends StatelessWidget {
  const _NoLyricsHeader();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(bottom: 20, top: 8),
        child: Column(
          children: [
            Icon(Icons.lyrics_outlined, size: 48, color: Colors.white38),
            SizedBox(height: 8),
            Text('Esta canción no tiene letra', style: TextStyle(fontSize: 18)),
            SizedBox(height: 4),
            Text(
              'Elige una de internet, o coloca un archivo .lrc con el mismo nombre junto a la canción.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60),
            ),
          ],
        ),
      );
}

/// Muestra la letra y, si está activada, su traducción al español latino.
/// Mientras se traduce, la letra original sigue visible.
class _TranslatedLyrics extends StatelessWidget {
  const _TranslatedLyrics({super.key, required this.song, required this.lyrics});

  final Song song;
  final Lyrics lyrics;

  @override
  Widget build(BuildContext context) {
    if (!lyricsTranslator.showTranslation) return _content(null);
    return FutureBuilder<List<String>>(
      future: lyricsTranslator.translate(song.path, lyrics),
      initialData: lyricsTranslator.cached(song.path, lyrics),
      builder: (context, snap) {
        final translation = snap.data;
        Widget? banner;
        if (snap.hasError && translation == null) {
          banner = _TranslationBanner(
            icon: Icons.error_outline_rounded,
            text: '${snap.error}',
            onRetry: () => lyricsTranslator.setLanguage(lyricsTranslator.language),
          );
        } else if (translation == null) {
          banner = const _TranslationBanner(text: 'Traduciendo al español…', loading: true);
        }
        return Column(children: [
          if (banner != null) banner,
          Expanded(key: const ValueKey('content'), child: _content(translation)),
        ]);
      },
    );
  }

  Widget _content(List<String>? translation) {
    final spanishOnly = lyricsTranslator.language == LyricsLanguage.spanish;
    return lyrics.isSynced
        ? _SyncedLyrics(lyrics: lyrics, translation: translation, spanishOnly: spanishOnly)
        : _PlainLyrics(lyrics: lyrics, translation: translation, spanishOnly: spanishOnly);
  }
}

class _TranslationBanner extends StatelessWidget {
  const _TranslationBanner({required this.text, this.icon, this.loading = false, this.onRetry});

  final String text;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
        child: Row(children: [
          if (loading)
            const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 13))),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ]),
      );
}

const _translationStyle = TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600);

class _PlainLyrics extends StatelessWidget {
  const _PlainLyrics({required this.lyrics, this.translation, this.spanishOnly = false});

  final Lyrics lyrics;
  final List<String>? translation;

  /// Mostrar solo la traducción en lugar de la letra original.
  final bool spanishOnly;

  @override
  Widget build(BuildContext context) {
    final t = translation;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (t == null)
            Text(lyrics.plain!, style: const TextStyle(fontSize: 20, height: 1.6))
          else
            for (final (i, line) in lyrics.plain!.split('\n').indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(spanishOnly && i < t.length && t[i].isNotEmpty ? t[i] : line,
                      style: const TextStyle(fontSize: 20, height: 1.4)),
                  if (!spanishOnly && i < t.length && t[i].isNotEmpty && t[i] != line.trim())
                    Text(t[i], style: _translationStyle.copyWith(color: Colors.white60)),
                ]),
              ),
          const SizedBox(height: 24),
          _Source(lyrics.source),
        ],
      ),
    );
  }
}

class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.lyrics, this.translation, this.spanishOnly = false});

  final Lyrics lyrics;
  final List<String>? translation;

  /// Mostrar solo la traducción en lugar de la letra original.
  final bool spanishOnly;

  @override
  State<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<_SyncedLyrics> {
  late final List<GlobalKey> _keys = [for (final _ in widget.lyrics.lines) GlobalKey()];
  int _current = -2; // Distinto de cualquier índice para centrar al abrir.
  DateTime _userScrolledAt = DateTime(0);

  @override
  void initState() {
    super.initState();
    player.position.addListener(_onPosition);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPosition());
  }

  @override
  void dispose() {
    player.position.removeListener(_onPosition);
    super.dispose();
  }

  void _onPosition() {
    final i = widget.lyrics.indexAt(player.position.value);
    if (i == _current || !mounted) return;
    final first = _current == -2;
    setState(() => _current = i);
    // Si el usuario desplazó la letra hace poco, no se la quitamos de las manos.
    if (DateTime.now().difference(_userScrolledAt) < const Duration(seconds: 4)) return;
    final target = _keys[i < 0 ? 0 : i].currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target,
          alignment: 0.35,
          duration:
              first ? Duration.zero : animations.duration(AnimationKind.lyrics, const Duration(milliseconds: 500)),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.lyrics.lines;
    final t = widget.translation;
    final duration = animations.duration(AnimationKind.lyrics, const Duration(milliseconds: 350));
    const lineStyle = TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.bold);
    return NotificationListener<UserScrollNotification>(
      onNotification: (_) {
        _userScrolledAt = DateTime.now();
        return false;
      },
      // Column en lugar de ListView: todas las líneas existen, así ensureVisible
      // puede llegar a cualquiera. Una letra tiene a lo sumo unos cientos de líneas.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 120, 24, 240),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < lines.length; i++)
              InkWell(
                key: _keys[i],
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  _userScrolledAt = DateTime(0);
                  player.seek(lines[i].time);
                  if (!player.isPlaying) player.play();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  // La línea que suena crece un poco y se ilumina como karaoke;
                  // las lejanas se atenúan más.
                  child: AnimatedScale(
                    scale: i == _current ? 1.0 : 0.94,
                    alignment: Alignment.centerLeft,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (i == _current)
                          KaraokeText(
                            text: _text(i),
                            style: lineStyle,
                            start: lines[i].time,
                            end: i + 1 < lines.length ? lines[i + 1].time : null,
                            position: player.position,
                            isPlaying: () => player.isPlaying,
                            idleColor: Colors.white54,
                            animate: animations.allows(AnimationKind.lyrics),
                          )
                        else
                          AnimatedDefaultTextStyle(
                            duration: duration,
                            style: lineStyle.copyWith(color: _colorFor(i)),
                            child: Text(_text(i)),
                          ),
                        if (!widget.spanishOnly &&
                            t != null &&
                            i < t.length &&
                            t[i].isNotEmpty &&
                            t[i] != lines[i].text.trim())
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: AnimatedDefaultTextStyle(
                              duration: duration,
                              style: _translationStyle.copyWith(
                                color: i == _current ? Colors.white70 : _colorFor(i).withValues(alpha: 0.3),
                              ),
                              child: Text(t[i]),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            _Source(widget.lyrics.source),
          ],
        ),
      ),
    );
  }

  /// La línea a mostrar: en español si se eligió y ya está traducida.
  String _text(int i) {
    final t = widget.translation;
    if (widget.spanishOnly && t != null && i < t.length && t[i].isNotEmpty) return t[i];
    return widget.lyrics.lines[i].text.isEmpty ? '♪' : widget.lyrics.lines[i].text;
  }

  Color _colorFor(int i) {
    if (i == _current) return Colors.white;
    if (i < _current) return Colors.white38;
    final distance = i - _current;
    return distance <= 2 ? Colors.white60 : Colors.white38;
  }
}

class _Source extends StatelessWidget {
  const _Source(this.source);

  final String source;

  @override
  Widget build(BuildContext context) =>
      Text('Letra: $source', style: const TextStyle(color: Colors.white38, fontSize: 13));
}
