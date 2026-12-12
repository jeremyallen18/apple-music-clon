import 'package:flutter/material.dart';

import '../main.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../services/playlist_store.dart';

/// Pide un nombre de lista. Devuelve null si se cancela.
Future<String?> askPlaylistName(
  BuildContext context, {
  String initial = '',
  String title = 'Nueva lista',
  String confirm = 'Crear',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PlaylistNameDialog(initial: initial, title: title, confirm: confirm),
  );
}

/// El diálogo es dueño de su controlador y lo libera en [State.dispose], es decir,
/// cuando ya salió de pantalla. Liberarlo al cerrar el diálogo (durante la
/// animación de salida) hace fallar a Flutter con "_dependents.isEmpty".
class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({required this.initial, required this.title, required this.confirm});

  final String initial;
  final String title;
  final String confirm;

  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Nombre de la lista'),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ListenableBuilder(
          listenable: _controller,
          builder: (_, __) => FilledButton(
            onPressed: _controller.text.trim().isEmpty ? null : _submit,
            child: Text(widget.confirm),
          ),
        ),
      ],
    );
  }
}

Future<bool> confirmDeletePlaylist(BuildContext context, Playlist playlist) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Eliminar lista'),
      content: Text('¿Eliminar "${playlist.name}"? Las canciones no se borran del teléfono.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Eliminar')),
      ],
    ),
  );
  return ok ?? false;
}

/// Elige una lista (o crea una) y le agrega [songs].
Future<void> showAddToPlaylist(BuildContext context, List<Song> songs) async {
  final messenger = ScaffoldMessenger.of(context);
  void done(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

  final choice = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Agregar a una lista', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded, color: kAccent),
              title: const Text('Nueva lista…', style: TextStyle(color: kAccent)),
              onTap: () => Navigator.pop(sheetContext, 'new'),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in playlists.all)
                    ListTile(
                      leading: const Icon(Icons.queue_music_rounded),
                      title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${p.paths.length} canciones'),
                      onTap: () => Navigator.pop(sheetContext, p),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  if (choice == 'new') {
    final name = await askPlaylistName(context);
    if (name == null) return;
    playlists.create(name, songs: songs);
    done('Lista "$name" creada');
  } else if (choice is Playlist) {
    final added = playlists.addSongs(choice, songs);
    done(added == 0
        ? 'Ya estaba en "${choice.name}"'
        : '${added == 1 ? '1 canción agregada' : '$added canciones agregadas'} a "${choice.name}"');
  }
}
