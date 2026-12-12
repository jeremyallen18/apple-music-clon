import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../services/metadata_search.dart';

/// Sugerencias de internet para la pantalla de edición. Busca sola al abrir
/// con los datos del formulario, y vuelve a buscar con "Actualizar" si se
/// cambian. Al elegir una, descarga su portada en alta calidad y llama a [onApply].
class TagSuggestionsPanel extends StatefulWidget {
  const TagSuggestionsPanel({
    super.key,
    required this.query,
    required this.formChanges,
    required this.onApply,
    this.search,
  });

  /// Buscador a usar (las pruebas pasan uno con un servidor simulado).
  final MetadataSearch? search;

  /// Búsqueda armada con lo que hay ahora en el formulario.
  final SearchQuery Function() query;

  /// Avisa cuando se escribe en los campos que usa la búsqueda.
  final Listenable formChanges;
  final void Function(TagSuggestion suggestion, Uint8List? cover) onApply;

  @override
  State<TagSuggestionsPanel> createState() => _TagSuggestionsPanelState();
}

class _TagSuggestionsPanelState extends State<TagSuggestionsPanel> {
  late final MetadataSearch _search = widget.search ?? MetadataSearch();
  late final _queryText = TextEditingController(text: widget.query().text);

  /// Datos del formulario con los que se hizo la última búsqueda.
  String? _lastKey;
  bool _formChanged = false;

  List<TagSuggestion> _results = const [];
  bool _loading = false;
  String? _error;
  bool _showAll = false;

  /// Sugerencia aplicada y la que está descargando su portada.
  TagSuggestion? _applied;
  TagSuggestion? _downloading;

  /// Evita que una búsqueda vieja pise a una más nueva.
  int _searchId = 0;

  static const _collapsed = 4;

  @override
  void initState() {
    super.initState();
    widget.formChanges.addListener(_onFormChanged);
    _refreshFromForm();
  }

  @override
  void didUpdateWidget(TagSuggestionsPanel old) {
    super.didUpdateWidget(old);
    if (old.formChanges != widget.formChanges) {
      old.formChanges.removeListener(_onFormChanged);
      widget.formChanges.addListener(_onFormChanged);
    }
  }

  @override
  void dispose() {
    widget.formChanges.removeListener(_onFormChanged);
    _search.close();
    _queryText.dispose();
    super.dispose();
  }

  void _onFormChanged() {
    final changed = widget.query().key != _lastKey;
    if (changed != _formChanged) setState(() => _formChanged = changed);
  }

  /// Vuelve a buscar con el título, artista y álbum que hay en el formulario.
  void _refreshFromForm() {
    final query = widget.query();
    _queryText.text = query.text;
    _lastKey = query.key;
    _formChanged = false;
    _run(query);
  }

  void _searchTyped() {
    FocusScope.of(context).unfocus();
    final text = _queryText.text.trim();
    if (text.isEmpty) return;
    final form = widget.query();
    // Si el texto es el del formulario, se usa la búsqueda detallada (con artista y álbum).
    _run(text == form.text ? form : SearchQuery.fromText(text, duration: form.duration));
  }

  Future<void> _run(SearchQuery query) async {
    final id = ++_searchId;
    setState(() {
      _loading = true;
      _error = null;
      _showAll = false;
    });
    try {
      final results = await _search.search(query);
      if (!mounted || id != _searchId) return;
      setState(() => _results = results);
    } on SocketException {
      if (mounted && id == _searchId) setState(() => _error = 'Sin conexión a internet.');
    } on TimeoutException {
      if (mounted && id == _searchId) setState(() => _error = 'La búsqueda tardó demasiado.');
    } catch (_) {
      if (mounted && id == _searchId) setState(() => _error = 'No se pudo buscar en este momento.');
    } finally {
      if (mounted && id == _searchId) setState(() => _loading = false);
    }
  }

  Future<void> _apply(TagSuggestion s) async {
    if (_downloading != null) return;
    final messenger = ScaffoldMessenger.of(context);
    Uint8List? cover;
    if (s.coverUrl != null) {
      setState(() => _downloading = s);
      try {
        cover = await _search.downloadCover(s.coverUrl!);
        if (cover == null) messenger.showSnackBar(const SnackBar(content: Text('Esta sugerencia no tiene portada.')));
      } catch (_) {
        messenger.showSnackBar(const SnackBar(content: Text('No se pudo descargar la portada.')));
      }
      if (!mounted) return;
    }
    setState(() {
      _downloading = null;
      _applied = s;
    });
    widget.onApply(s, cover);
    // Lo que cambió al aplicar la sugerencia no cuenta como cambio a mano.
    _lastKey = widget.query().key;
    _formChanged = false;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _showAll ? _results : _results.take(_collapsed).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Sugerencias de internet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              tooltip: 'Actualizar con los datos del formulario',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading ? null : _refreshFromForm,
            ),
          ],
        ),
        if (_formChanged)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              color: kAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text('Cambiaste los datos del formulario.', style: TextStyle(color: context.textSecondary)),
                ),
                TextButton.icon(
                  onPressed: _loading ? null : _refreshFromForm,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Actualizar'),
                ),
              ],
            ),
          )
        else
          const SizedBox(height: 4),
        TextField(
          controller: _queryText,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _searchTyped(),
          cursorColor: kAccent,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Artista y título',
            prefixIcon: const Icon(Icons.travel_explore_rounded),
            suffixIcon: IconButton(
              tooltip: 'Buscar',
              icon: const Icon(Icons.search_rounded),
              onPressed: _loading ? null : _searchTyped,
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 6),
        if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(child: Text(_error!, style: TextStyle(color: context.textMuted))),
                TextButton(onPressed: _searchTyped, child: const Text('Reintentar')),
              ],
            ),
          )
        else if (!_loading && _results.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Sin resultados. Prueba escribiendo el artista y el título.',
                style: TextStyle(color: context.textMuted)),
          ),
        for (final s in visible)
          _SuggestionTile(
            suggestion: s,
            applied: identical(s, _applied),
            downloading: identical(s, _downloading),
            onTap: () => _apply(s),
          ),
        if (!_showAll && _results.length > _collapsed)
          TextButton(
            onPressed: () => setState(() => _showAll = true),
            child: Text('Mostrar ${_results.length - _collapsed} más'),
          ),
      ],
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.suggestion,
    required this.applied,
    required this.downloading,
    required this.onTap,
  });

  final TagSuggestion suggestion;
  final bool applied;
  final bool downloading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final details = [
      s.artist,
      if (s.album.isNotEmpty) s.album,
      if (s.year != null) '${s.year}',
    ].join(' · ');
    final percent = (s.score * 100).round();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox.square(
          dimension: 52,
          child: s.thumbUrl == null
              ? _noCover(context)
              // Miniatura solo en memoria: no se guarda en el teléfono.
              : Image.network(
                  s.thumbUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: (52 * MediaQuery.devicePixelRatioOf(context)).round(),
                  errorBuilder: (_, __, ___) => _noCover(context),
                  loadingBuilder: (_, child, progress) => progress == null ? child : _noCover(context),
                ),
        ),
      ),
      title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '$details\n$percent % de coincidencia · ${s.source}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.textMuted, height: 1.3),
      ),
      isThreeLine: true,
      trailing: downloading
          ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
          : applied
              ? const Icon(Icons.check_circle_rounded, color: kAccent)
              : Icon(Icons.download_rounded, color: percent >= 80 ? kAccent : context.textFaint),
    );
  }

  static Widget _noCover(BuildContext context) => ColoredBox(
        color: context.placeholder,
        child: Icon(Icons.album_rounded, color: context.textFaint),
      );
}
