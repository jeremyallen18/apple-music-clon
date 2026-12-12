import 'package:flutter/material.dart';

import '../utils/format.dart';
import '../models/song.dart';
import '../services/library_index.dart';
import '../widgets/artwork.dart';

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
    ..sort((a, b) => sortKey(a.title).compareTo(sortKey(b.title)));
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

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Buscar',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
      ),
      body: visible.isEmpty
          ? const Center(child: Text('Sin resultados'))
          : ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final song = visible[i];
                final inList = widget.alreadyIn.contains(song.path);
                return CheckboxListTile(
                  value: inList || _selected.contains(song.path),
                  onChanged: inList
                      ? null
                      : (v) => setState(() => v == true ? _selected.add(song.path) : _selected.remove(song.path)),
                  secondary: Artwork(path: song.path),
                  title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle:
                      Text(inList ? 'Ya está en la lista' : song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                );
              },
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.pop(context, [
                      for (final s in _all)
                        if (_selected.contains(s.path)) s,
                    ]),
            child: Text(_selected.isEmpty ? 'Elige canciones' : 'Agregar (${_selected.length})'),
          ),
        ),
      ),
    );
  }
}
