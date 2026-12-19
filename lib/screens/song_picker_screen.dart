import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/library_index.dart';
import '../utils/format.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import '../widgets/artwork.dart';
import '../widgets/empty_state.dart';

/// Selector de canciones con búsqueda. Devuelve las elegidas al cerrar,
/// o null si se cancela. Las de [alreadyIn] aparecen marcadas y bloqueadas.
class SongPickerScreen extends StatefulWidget {
  const SongPickerScreen({super.key, this.alreadyIn = const {}, required this.title});

  final Set<String> alreadyIn;
  final String title;

  @override
  State<SongPickerScreen> createState() => _SongPickerScreenState();
}

class _SongPickerScreenState extends State<SongPickerScreen> {
  late final List<Song> _all = libraryIndex.value.values.toList()
    ..sort((a, b) => orderKey(a.title).compareTo(orderKey(b.title)));
  final _selected = <String>{};
  String _query = '';

  List<Song> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where((s) =>
            s.title.toLowerCase().contains(q) ||
            s.artist.toLowerCase().contains(q) ||
            s.album.toLowerCase().contains(q))
        .toList();
  }

  void _toggle(Song song, bool on) => setState(() => on ? _selected.add(song.path) : _selected.remove(song.path));

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    // Las que se pueden elegir entre las visibles (para "Elegir todas").
    final selectable = [
      for (final s in visible)
        if (!widget.alreadyIn.contains(s.path)) s.path,
    ];
    final allChosen = selectable.isNotEmpty && selectable.every(_selected.contains);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (selectable.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => allChosen ? _selected.removeAll(selectable) : _selected.addAll(selectable)),
              child: Text(allChosen ? 'Ninguna' : 'Todas'),
            ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Canción, artista o álbum',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
      ),
      body: visible.isEmpty
          ? EmptyState(
              icon: Icons.search_off_rounded,
              title: _all.isEmpty ? 'No hay canciones' : 'Sin resultados',
              message: _all.isEmpty ? 'Agrega música desde la Biblioteca.' : 'Prueba con otra palabra.',
            )
          : ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: readableSides(context, MediaQuery.sizeOf(context).width),
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final song = visible[i];
                final inList = widget.alreadyIn.contains(song.path);
                return CheckboxListTile(
                  value: inList || _selected.contains(song.path),
                  onChanged: inList ? null : (v) => _toggle(song, v == true),
                  secondary: Artwork(path: song.path, size: 48, radius: 6),
                  title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    inList ? 'Ya está en la lista' : song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.textMuted),
                  ),
                );
              },
            ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: context.separator, width: 0.5))),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: FilledButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, [
                        for (final s in _all)
                          if (_selected.contains(s.path)) s,
                      ]),
              child: Text(_selected.isEmpty ? 'Elige canciones' : 'Agregar ${countLabel(_selected.length)}'),
            ),
          ),
        ),
      ),
    );
  }
}
