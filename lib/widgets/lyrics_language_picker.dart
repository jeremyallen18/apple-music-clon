import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/lyrics_translator.dart';

/// Elige cómo ver la letra: en su idioma original, en español o ambas.
class LyricsLanguagePicker extends StatelessWidget {
  const LyricsLanguagePicker({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lyricsTranslator,
        builder: (context, _) => SegmentedPicker<LyricsLanguage>(
          value: lyricsTranslator.language,
          onChanged: lyricsTranslator.setLanguage,
          options: {for (final l in LyricsLanguage.values) l: (l.icon, l.label)},
        ),
      );
}

/// Control segmentado deslizante (al estilo de iOS) que ocupa todo el ancho.
class SegmentedPicker<T extends Object> extends StatelessWidget {
  const SegmentedPicker({super.key, required this.value, required this.onChanged, required this.options});

  final T value;
  final ValueChanged<T> onChanged;

  /// Ícono (opcional) y texto de cada opción.
  final Map<T, (IconData?, String)> options;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<T>(
        groupValue: options.containsKey(value) ? value : null,
        padding: const EdgeInsets.all(3),
        onValueChanged: (v) {
          if (v != null) onChanged(v);
        },
        children: {
          for (final e in options.entries)
            e.key: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (e.value.$1 != null) ...[Icon(e.value.$1, size: 16), const SizedBox(width: 6)],
                  Flexible(
                    child: Text(e.value.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                  ),
                ],
              ),
            ),
        },
      ),
    );
  }
}
