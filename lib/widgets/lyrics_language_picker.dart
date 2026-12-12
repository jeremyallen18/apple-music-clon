import 'package:flutter/material.dart';

import '../services/lyrics_translator.dart';

/// Elige cómo ver la letra: en su idioma original, en español o ambas.
class LyricsLanguagePicker extends StatelessWidget {
  const LyricsLanguagePicker({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: lyricsTranslator,
        builder: (context, _) => SegmentedButton<LyricsLanguage>(
          showSelectedIcon: false,
          segments: [
            for (final l in LyricsLanguage.values) ButtonSegment(value: l, icon: Icon(l.icon), label: Text(l.label)),
          ],
          selected: {lyricsTranslator.language},
          onSelectionChanged: (s) => lyricsTranslator.setLanguage(s.single),
        ),
      );
}
