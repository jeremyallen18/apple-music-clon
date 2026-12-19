import 'package:flutter/material.dart';

import '../screens/animation_settings_screen.dart';
import '../screens/sound_screen.dart';
import '../services/animation_settings.dart';
import '../services/ui_settings.dart';
import '../utils/theme_colors.dart';
import 'app_sheet.dart';
import 'grouped_list.dart';
import 'list_rows.dart';
import 'lyrics_language_picker.dart';

/// Ajustes generales: tema, nombre del saludo, letra en el reproductor, animaciones y sonido.
Future<void> showAppSettings(BuildContext context) {
  void go(BuildContext sheetContext, VoidCallback action) {
    Navigator.pop(sheetContext);
    action();
  }

  return showAppSheet<void>(
    context,
    backgroundColor: context.groupedBackground,
    builder: (sheetContext) => ListenableBuilder(
      listenable: Listenable.merge([uiSettings, animations]),
      builder: (_, __) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: 'Ajustes'),
          GroupedSection(
            header: 'Apariencia',
            footer: 'El reproductor y la letra siempre usan fondo oscuro con los colores de la portada.',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedPicker<ThemeMode>(
                  value: uiSettings.themeMode,
                  onChanged: uiSettings.setThemeMode,
                  options: const {
                    ThemeMode.system: (Icons.brightness_auto_rounded, 'Sistema'),
                    ThemeMode.light: (Icons.light_mode_rounded, 'Claro'),
                    ThemeMode.dark: (Icons.dark_mode_rounded, 'Oscuro'),
                  },
                ),
              ),
            ],
          ),
          GroupedSection(
            header: 'Inicio',
            children: [
              SettingsRow(
                icon: const RowIcon(Icons.waving_hand_rounded, color: Color(0xffff9f0a)),
                title: 'Tu nombre',
                value: uiSettings.name.isEmpty ? 'Sin nombre' : uiSettings.name,
                showChevron: true,
                onTap: () => go(sheetContext, () => askUserName(context)),
              ),
            ],
          ),
          GroupedSection(
            header: 'Letra',
            children: [
              SettingsSwitchRow(
                icon: const RowIcon(Icons.subtitles_rounded, color: Color(0xffff375f)),
                title: 'Letra en el reproductor',
                subtitle: 'La línea que suena, entre la portada y el título',
                value: uiSettings.playerLyrics,
                onChanged: uiSettings.setPlayerLyrics,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RowIcon(Icons.translate_rounded, color: Color(0xff0a84ff)),
                        SizedBox(width: 14),
                        Text('Idioma de la letra', style: TextStyle(fontSize: 16)),
                      ],
                    ),
                    SizedBox(height: 10),
                    LyricsLanguagePicker(),
                  ],
                ),
              ),
            ],
          ),
          GroupedSection(
            header: 'Reproducción',
            children: [
              SettingsRow(
                icon: const RowIcon(Icons.equalizer_rounded, color: Color(0xffff2d55)),
                title: 'Sonido',
                subtitle: 'Ecualizador y transición entre canciones',
                showChevron: true,
                onTap: () => go(sheetContext, () => Navigator.of(context).push(SoundScreen.route())),
              ),
              SettingsRow(
                icon: const RowIcon(Icons.animation_rounded, color: Color(0xffbf5af2)),
                title: 'Animaciones',
                value: animations.enabled ? 'Activadas' : 'Desactivadas',
                showChevron: true,
                onTap: () => go(sheetContext, () => Navigator.of(context).push(AnimationSettingsScreen.route())),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    ),
  );
}

/// Pide el nombre para el saludo. Vacío lo quita.
Future<void> askUserName(BuildContext context) async {
  final controller = TextEditingController(text: uiSettings.name);
  final name = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('¿Cómo te llamas?'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        maxLength: 30,
        decoration: const InputDecoration(hintText: 'Tu nombre (opcional)'),
        onSubmitted: (v) => Navigator.pop(dialogContext, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Guardar')),
      ],
    ),
  );
  // No se libera aquí: el diálogo todavía lo usa mientras se cierra.
  if (name != null) uiSettings.setName(name);
}
