import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../models/song.dart';
import '../services/artwork_colors.dart';
import '../services/cover_image.dart';
import '../services/metadata_search.dart';
import '../services/library_index.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../services/tag_editor.dart';
import '../widgets/artwork.dart';
import '../widgets/tag_suggestions.dart';

/// Formulario para cambiar título, artista, álbum, año, pista, género y portada.
class EditTagsScreen extends StatefulWidget {
  const EditTagsScreen({super.key, required this.song, this.search});

  final Song song;

  /// Buscador de sugerencias (las pruebas pasan uno simulado).
  final MetadataSearch? search;

  static Future<void> open(BuildContext context, Song song) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EditTagsScreen(song: song)));

  @override
  State<EditTagsScreen> createState() => _EditTagsScreenState();
}

class _EditTagsScreenState extends State<EditTagsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.song.title);
  late final _artist = TextEditingController(text: _known(widget.song.artist, kUnknownArtist));
  late final _album = TextEditingController(text: _known(widget.song.album, kUnknownAlbum));
  late final _year = TextEditingController(text: widget.song.year?.toString() ?? '');
  late final _track = TextEditingController(text: widget.song.trackNumber?.toString() ?? '');
  late final _genres = TextEditingController(text: widget.song.genres.join(', '));

  Uint8List? _newCover;
  bool _removeCover = false;
  bool _saving = false;

  /// Los textos de "desconocido" no son datos reales: el campo empieza vacío.
  static String _known(String value, String unknown) => value == unknown ? '' : value;

  @override
  void dispose() {
    for (final c in [_title, _artist, _album, _year, _track, _genres]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCover() async {
    final file = await FilePicker.pickFile(type: FileType.image, dialogTitle: 'Elige una portada');
    if (file == null) return;
    final raw = await file.readAsBytes();
    final Uint8List bytes;
    try {
      // Una foto de la cámara puede medir 4000 px: se recorta y reduce igual que las descargadas.
      bytes = await Isolate.run(() => prepareCover(raw));
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Ese archivo no es una imagen válida.')));
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _newCover = bytes;
      _removeCover = false;
    });
  }

  /// Llena el formulario con una sugerencia de internet, excepto el título:
  /// la versión elegida puede llamarse distinto ("Remastered", "En vivo"…) y
  /// cambiarlo puede confundir la canción con otra. Los campos que la sugerencia
  /// no trae se dejan como estaban. Nada se guarda hasta "Guardar".
  void _applySuggestion(TagSuggestion s, Uint8List? cover) {
    setState(() {
      if (s.artist.isNotEmpty) _artist.text = s.artist;
      if (s.album.isNotEmpty) _album.text = s.album;
      if (s.year != null) _year.text = '${s.year}';
      if (s.trackNumber != null) _track.text = '${s.trackNumber}';
      if (s.genre != null && s.genre!.isNotEmpty) _genres.text = s.genre!;
      if (cover != null) {
        _newCover = cover;
        _removeCover = false;
      }
    });
  }

  void _clearCover() => setState(() {
        _newCover = null;
        _removeCover = true;
      });

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      if (!await TagEditor.requestWriteAccess()) {
        if (mounted) await _explainPermission();
        return;
      }
      final song = widget.song;
      final edit = TagEdit(
        title: _title.text,
        artist: _artist.text,
        album: _album.text,
        year: int.tryParse(_year.text.trim()),
        trackNumber: int.tryParse(_track.text.trim()),
        genres: [
          for (final g in _genres.text.split(RegExp(r'[,;/]')))
            if (g.trim().isNotEmpty) g.trim(),
        ],
        cover: _newCover,
        removeCover: _removeCover,
      );
      // Si está sonando, se suelta el archivo mientras se escribe.
      final updated = await player.withFileReleased(song.path, () => TagEditor.save(song, edit));
      if (_newCover != null || _removeCover) {
        ArtworkColors.forget(song.path);
        LibraryService.artworkUpdated(song.path);
      }
      updateSong(updated);
      player.songUpdated(updated);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Datos guardados')));
    } on TagEditException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      debugPrint('No se pudieron guardar las etiquetas: $e');
      messenger.showSnackBar(const SnackBar(content: Text('No se pudieron guardar los datos.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _explainPermission() => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Permiso necesario'),
          content: const Text(
            'Para guardar cambios dentro de tus archivos de música, Android pide '
            'activar «Acceso a todos los archivos» para esta app.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                openAppSettings();
              },
              child: const Text('Abrir ajustes'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    const coverSize = 168.0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar datos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _saving
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : TextButton(onPressed: _save, child: const Text('Guardar')),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: coverSize,
                    child: _newCover != null
                        ? Image.memory(_newCover!, fit: BoxFit.cover)
                        : _removeCover
                            ? ColoredBox(
                                color: context.placeholder,
                                child: Icon(Icons.music_note_rounded, size: 72, color: context.textFaint),
                              )
                            : Artwork(path: widget.song.path, size: coverSize, radius: 0),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _pickCover,
                    icon: const Icon(Icons.image_rounded),
                    label: const Text('Cambiar portada'),
                  ),
                  TextButton.icon(
                    onPressed: _removeCover ? null : _clearCover,
                    style: TextButton.styleFrom(foregroundColor: context.textSecondary),
                    icon: const Icon(Icons.hide_image_rounded),
                    label: const Text('Quitar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TagSuggestionsPanel(
                query: () => SearchQuery.fromFields(
                  title: _title.text,
                  artist: _artist.text,
                  album: _album.text,
                  duration: widget.song.duration,
                ),
                formChanges: Listenable.merge([_title, _artist, _album]),
                onApply: _applySuggestion,
                search: widget.search,
              ),
              const Divider(height: 32),
              _field(_title, 'Título',
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'El título no puede quedar vacío' : null),
              _field(_artist, 'Artista'),
              _field(_album, 'Álbum'),
              Row(
                children: [
                  Expanded(child: _number(_year, 'Año', max: 9999)),
                  const SizedBox(width: 16),
                  Expanded(child: _number(_track, 'N.º de pista', max: 999)),
                ],
              ),
              _field(_genres, 'Género', helper: 'Separa varios con comas'),
              const SizedBox(height: 12),
              Text(
                widget.song.path,
                style: TextStyle(color: context.textFaint, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {String? helper, FormFieldValidator<String>? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          validator: validator,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          cursorColor: kAccent,
          decoration: InputDecoration(labelText: label, helperText: helper, border: const OutlineInputBorder()),
        ),
      );

  Widget _number(TextEditingController c, String label, {required int max}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          cursorColor: kAccent,
          validator: (v) {
            final n = int.tryParse(v?.trim() ?? '');
            if (v != null && v.trim().isNotEmpty && (n == null || n < 1 || n > max)) return 'Número no válido';
            return null;
          },
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );
}
