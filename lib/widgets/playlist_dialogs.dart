import 'package:flutter/material.dart';

import '../models/playlist.dart';
import '../models/song.dart';
import '../services/playlist_store.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import 'app_sheet.dart';
import 'list_rows.dart';
import 'playlist_cover.dart';
import 'song_actions.dart';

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
  void done(String text) => showToast(messenger, text);

  final choice = await showAppSheet<Object>(
    context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: 'Agregar a una lista',
          subtitle: songs.length == 1 ? songs.first.title : countLabel(songs.length),
        ),
        NavRow(
          leading: const IconTile(Icons.add_rounded, size: 48),
          leadingSize: 48,
          title: 'Nueva lista…',
          titleStyle: AppText.body.copyWith(color: sheetContext.accent),
          showChevron: false,
          onTap: () => Navigator.pop(sheetContext, 'new'),
        ),
        for (final (i, p) in playlists.all.indexed)
          Builder(builder: (_) {
            final already = songs.every((s) => p.paths.contains(s.path));
            return NavRow(
              leading: PlaylistCover(playlist: p, size: 48, radius: 6),
              leadingSize: 48,
              title: p.name,
              subtitle: already ? 'Ya está en la lista' : countLabel(p.paths.length),
              showChevron: false,
              separator: i < playlists.all.length - 1,
              trailing: already ? Icon(Icons.check_rounded, color: sheetContext.textFaint) : null,
              onTap: () => Navigator.pop(sheetContext, p),
            );
          }),
      ],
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
