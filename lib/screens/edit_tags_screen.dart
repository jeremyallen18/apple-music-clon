import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/collections.dart';
import '../models/song.dart';
import '../services/artwork_colors.dart';
import '../services/cover_image.dart';
import '../services/metadata_search.dart';
import '../services/library_index.dart';
import '../services/library_service.dart';
import '../services/player_controller.dart';
import '../services/tag_editor.dart';
import '../utils/app_theme.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import '../widgets/artwork.dart';
import '../widgets/collection_view.dart';
import '../widgets/grouped_list.dart';
import '../widgets/song_actions.dart';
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

  /// Falso en los WAV, que no guardan portada.
  late final bool _canCover = TagEditor.supportsCover(widget.song.path);

  /// Las demás canciones del álbum, y cuáles de ellas pueden recibir la portada.
  late final List<Song> _albumOthers = otherSongsOfAlbum(widget.song, libraryIndex.value.values);
  late final List<Song> _albumSongs = [
    for (final s in _albumOthers)
      if (TagEditor.canEdit(s.path) && TagEditor.supportsCover(s.path)) s,
  ];
  bool _applyToAlbum = true;

  /// Cuántas canciones del álbum ya tienen la portada mientras se guarda (null si no se está aplicando).
  int? _albumProgress;

  bool get _offerAlbum => _canCover && (_newCover != null || _removeCover) && _albumSongs.isNotEmpty;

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
    final Uint8List bytes;
    try {
      final file = await FilePicker.pickFile(type: FileType.image, dialogTitle: 'Elige una portada');
      if (file == null) return;
      // Una foto de la cámara puede medir 4000 px: se recorta y reduce igual que las descargadas.
      bytes = await prepareCoverInBackground(await file.readAsBytes());
    } on FormatException {
      if (mounted) {
        showToast(ScaffoldMessenger.of(context), 'No se pudo leer esa imagen. Prueba con una foto JPG o PNG.');
      }
      return;
    } catch (e) {
      // Sin este aviso, un error al elegir o leer la foto se perdía y no pasaba nada.
      debugPrint('No se pudo abrir la imagen elegida: $e');
      if (mounted) showToast(ScaffoldMessenger.of(context), 'No se pudo abrir esa imagen.');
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
      if (cover != null && _canCover) {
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
    final toAlbum = _offerAlbum && _applyToAlbum;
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
      final failed = toAlbum ? await _applyCoverToAlbum(_newCover) : 0;
      if (mounted) navigator.pop();
      showToast(messenger, toAlbum ? _albumResult(failed) : 'Datos guardados');
    } on TagEditException catch (e) {
      showToast(messenger, e.message);
    } catch (e) {
      debugPrint('No se pudieron guardar las etiquetas: $e');
      showToast(messenger, 'No se pudieron guardar los datos.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _albumProgress = null;
        });
      }
    }
  }

  /// Pone [cover] en las demás canciones del álbum (null les quita la portada).
  /// Solo cambia la imagen: letras y demás datos de cada archivo quedan igual.
  /// Devuelve cuántas no se pudieron cambiar.
  Future<int> _applyCoverToAlbum(Uint8List? cover) async {
    final saved = <Song>[];
    for (final (i, s) in _albumSongs.indexed) {
      if (mounted) setState(() => _albumProgress = i);
      try {
        final updated = await player.withFileReleased(s.path, () => TagEditor.saveCover(s, cover));
        ArtworkColors.forget(s.path);
        LibraryService.artworkUpdated(s.path);
        player.songUpdated(updated);
        saved.add(updated);
      } catch (e) {
        debugPrint('No se pudo cambiar la portada de ${s.path}: $e');
      }
    }
    updateSongs(saved); // Un solo aviso a la biblioteca para todo el álbum.
    return _albumSongs.length - saved.length;
  }

  String _albumResult(int failed) => switch (failed) {
        0 => _newCover != null ? 'Portada aplicada a todo el álbum' : 'Portada quitada de todo el álbum',
        1 => 'Datos guardados. 1 canción del álbum no se pudo cambiar.',
        _ => 'Datos guardados. $failed canciones del álbum no se pudieron cambiar.',
      };

  String _albumNote() {
    final n = _albumSongs.length;
    if (_albumProgress != null) return 'Guardando en el álbum: ${_albumProgress! + 1} de $n…';
    if (!_applyToAlbum) return 'Solo cambia esta canción.';
    final removing = _newCover == null;
    final note = n == 1
        ? 'La otra canción del álbum también ${removing ? 'quedará sin portada' : 'tendrá esta portada'}.'
        : 'Las otras $n canciones del álbum también ${removing ? 'quedarán sin portada' : 'tendrán esta portada'}.';
    final skipped = _albumOthers.length - n;
    if (skipped == 0) return note;
    return '$note ${skipped == 1 ? '1 canción no admite' : '$skipped canciones no admiten'} portada.';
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
    const coverSize = 116.0;
    final cover = _newCover != null
        ? Image.memory(_newCover!, width: coverSize, height: coverSize, fit: BoxFit.cover)
        : _removeCover
            ? Container(
                width: coverSize,
                height: coverSize,
                color: context.placeholder,
                child: Icon(Icons.music_note_rounded, size: 52, color: context.textFaint),
              )
            : Artwork(path: widget.song.path, size: coverSize, radius: 0);
    // Mientras se guarda no se puede salir: al terminar, la pantalla se cierra sola.
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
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
                  : TextButton(
                      onPressed: _save,
                      child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
            ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: Form(
            key: _formKey,
            // Todo el formulario existe a la vez (sin ListView): así se validan
            // también los campos que quedaron fuera de la pantalla.
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: readableSides(context, MediaQuery.sizeOf(context).width) +
                  EdgeInsets.fromLTRB(20, 12, 20, 32 + MediaQuery.paddingOf(context).bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Semantics(
                        button: true,
                        enabled: _canCover,
                        label: 'Cambiar portada',
                        child: GestureDetector(
                          onTap: _canCover ? _pickCover : null,
                          child: CoverShadow(radius: 10, child: cover),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Portada', style: AppText.headline),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              onPressed: _canCover ? _pickCover : null,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 40),
                                backgroundColor: context.fill,
                                foregroundColor: context.accent,
                              ),
                              icon: const Icon(Icons.image_rounded, size: 20),
                              label: const Text('Cambiar portada'),
                            ),
                            const SizedBox(height: 4),
                            if (_canCover)
                              TextButton.icon(
                                onPressed: _removeCover ? null : _clearCover,
                                style: TextButton.styleFrom(foregroundColor: context.textSecondary),
                                icon: const Icon(Icons.hide_image_outlined, size: 20),
                                label: const Text('Quitar'),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Los archivos WAV no guardan portada.',
                                  style: AppText.footnote.copyWith(color: context.textSecondary),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_offerAlbum) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: context.fill,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          SettingsSwitchRow(
                            title: 'Aplicar a todo el álbum',
                            subtitle: _albumNote(),
                            value: _applyToAlbum,
                            onChanged: (v) => setState(() => _applyToAlbum = v),
                          ),
                          if (_albumProgress != null)
                            LinearProgressIndicator(value: _albumProgress! / _albumSongs.length, minHeight: 3),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _field(_title, 'Título',
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'El título no puede quedar vacío' : null),
                  _field(_artist, 'Artista'),
                  _field(_album, 'Álbum'),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _number(_year, 'Año', max: 9999)),
                      const SizedBox(width: 12),
                      Expanded(child: _number(_track, 'N.º de pista', max: 999)),
                    ],
                  ),
                  _field(_genres, 'Género', helper: 'Separa varios con comas'),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.folder_outlined, size: 16, color: context.textFaint),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(widget.song.path, style: AppText.caption.copyWith(color: context.textFaint)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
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
                ],
              ),
            ),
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
          decoration: InputDecoration(labelText: label, helperText: helper),
        ),
      );

  Widget _number(TextEditingController c, String label, {required int max}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          validator: (v) {
            final n = int.tryParse(v?.trim() ?? '');
            if (v != null && v.trim().isNotEmpty && (n == null || n < 1 || n > max)) return 'Número no válido';
            return null;
          },
          decoration: InputDecoration(labelText: label),
        ),
      );
}
