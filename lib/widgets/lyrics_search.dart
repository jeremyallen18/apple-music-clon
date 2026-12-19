import 'package:flutter/material.dart';

import '../main.dart';
import '../models/song.dart';
import '../services/lyrics_service.dart';
import '../services/metadata_search.dart';
import '../services/online_lyrics.dart';
import '../utils/format.dart';
import '../utils/layout.dart';
import 'song_actions.dart';

/// Busca letras en internet para [song] (empieza sola) y deja elegir una.
/// La elegida se guarda en la app y se llama a [onImported].
class LyricsSearchPanel extends StatefulWidget {
  const LyricsSearchPanel({
    super.key,
    required this.song,
    required this.onImported,
    this.header,
    this.service,
  });

  final Song song;
  final VoidCallback onImported;

  /// Se muestra encima del buscador (por ejemplo, "Esta canción no tiene letra").
  final Widget? header;
  final OnlineLyrics? service;

  @override
  State<LyricsSearchPanel> createState() => _LyricsSearchPanelState();
}

class _LyricsSearchPanelState extends State<LyricsSearchPanel> {
  late final OnlineLyrics _service = widget.service ?? OnlineLyrics();
  late final SearchQuery _songQuery = SearchQuery.fromSong(widget.song);
  late final TextEditingController _text = TextEditingController(text: _songQuery.text);
  List<LyricsResult>? _results;
  bool _loading = false;
  bool _failed = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    // Si no se tocó el texto, se busca con título y artista por separado (más preciso).
    final query = text == _songQuery.text ? _songQuery : SearchQuery.fromText(text, duration: widget.song.duration);
    final run = ++_run;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await _service.search(query);
      if (!mounted || run != _run) return;
      setState(() => _results = results);
    } catch (_) {
      if (!mounted || run != _run) return;
      setState(() => _failed = true);
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  Future<void> _preview(LyricsResult r) async {
    final use = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _PreviewSheet(result: r),
    );
    if (use != true || !mounted) return;
    try {
      await LyricsService.saveImported(widget.song.path, r.text);
      widget.onImported();
    } catch (_) {
      if (!mounted) return;
      showToast(ScaffoldMessenger.of(context), 'No se pudo guardar la letra.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (widget.header != null) widget.header!,
        Row(
          children: [
            const Icon(Icons.travel_explore_rounded, size: 20, color: Colors.white70),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Letras en internet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            if (_loading) const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Artista y título',
            filled: true,
            fillColor: Colors.white10,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            suffixIcon: IconButton(
              tooltip: 'Buscar',
              icon: const Icon(Icons.search_rounded),
              onPressed: _loading ? null : _search,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_failed)
          _Message(
            icon: Icons.wifi_off_rounded,
            text: 'No se pudo conectar. Revisa tu conexión a internet.',
            action: TextButton(onPressed: _search, child: const Text('Reintentar')),
          )
        else if (results != null && results.isEmpty && !_loading)
          const _Message(
            icon: Icons.search_off_rounded,
            text: 'No se encontró letra. Prueba a escribir el título o el artista de otra forma.',
          )
        else if (results != null)
          for (final r in results)
            Card(
              color: Colors.white.withValues(alpha: 0.08),
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => _preview(r),
                title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        r.artist,
                        if ((r.album ?? '').isNotEmpty) r.album!,
                        if (r.duration != null) formatDuration(r.duration!)
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(r.preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontStyle: FontStyle.italic, fontSize: 12)),
                  ],
                ),
                trailing: _Kind(synced: r.isSynced, score: r.score),
              ),
            ),
        if (results != null && results.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Letras de LRCLIB. Se guardan solo en la app; tus archivos no cambian.',
                style: TextStyle(color: Colors.white38, fontSize: 12)),
          ),
      ],
    );
  }
}

class _Kind extends StatelessWidget {
  const _Kind({required this.synced, required this.score});

  final bool synced;
  final double score;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: synced ? kAccent.withValues(alpha: 0.25) : Colors.white12,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(synced ? 'Sincronizada' : 'Solo texto',
                style: TextStyle(fontSize: 11, color: synced ? Colors.white : Colors.white70)),
          ),
          const SizedBox(height: 4),
          Text('${(score * 100).round()}%', style: const TextStyle(fontSize: 11, color: Colors.white54)),
        ],
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Icon(icon, size: 40, color: Colors.white38),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
            if (action != null) action!,
          ],
        ),
      );
}

/// Vista previa de la letra completa antes de usarla.
class _PreviewSheet extends StatelessWidget {
  const _PreviewSheet({required this.result});

  final LyricsResult result;

  @override
  Widget build(BuildContext context) {
    final lines = result.text.split('\n').map((l) => l.replaceAll(RegExp(r'\[[^\]]*\]'), '').trim()).join('\n').trim();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => SafeArea(
        child: Column(
          children: [
            ListTile(
              title: Text(result.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(result.artist),
              trailing: _Kind(synced: result.isSynced, score: result.score),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.all(20),
                child: Text(lines, style: const TextStyle(fontSize: 16, height: 1.5)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Usar esta letra'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pantalla para buscar otra letra cuando la canción ya tiene una.
/// Devuelve true si se importó una.
class LyricsSearchScreen extends StatelessWidget {
  const LyricsSearchScreen({super.key, required this.song});

  final Song song;

  static Future<bool?> open(BuildContext context, Song song) => Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => LyricsSearchScreen(song: song)),
      );

  @override
  Widget build(BuildContext context) => AlwaysDark(
          child: Scaffold(
        appBar: AppBar(title: const Text('Buscar letra')),
        // En horizontal deja libres la cámara y la barra del sistema a los costados.
        body: SafeSides(child: LyricsSearchPanel(song: song, onImported: () => Navigator.pop(context, true))),
      ));
}
