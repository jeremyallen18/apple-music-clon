import 'package:flutter/material.dart';

import '../screens/animation_settings_screen.dart';
import '../screens/sound_screen.dart';
import '../services/animation_settings.dart';
import '../services/ui_settings.dart';
import 'lyrics_language_picker.dart';

/// Ajustes generales: tema, nombre del saludo, letra en el reproductor, animaciones y sonido.
Future<void> showAppSettings(BuildContext context) {
  void go(BuildContext sheetContext, VoidCallback action) {
    Navigator.pop(sheetContext);
    action();
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([uiSettings, animations]),
        builder: (_, __) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text('Ajustes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Tema'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                        value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded), label: Text('Sistema')),
                    ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('Claro')),
                    ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('Oscuro')),
                  ],
                  selected: {uiSettings.themeMode},
                  onSelectionChanged: (s) => uiSettings.setThemeMode(s.single),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'El reproductor y la letra siempre usan fondo oscuro con los colores de la portada.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.waving_hand_outlined),
                title: const Text('Tu nombre'),
                subtitle: Text(uiSettings.name.isEmpty ? 'Para saludarte en Inicio' : uiSettings.name),
                onTap: () => go(sheetContext, () => askUserName(context)),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.subtitles_outlined),
                title: const Text('Letra en el reproductor'),
                subtitle: const Text('Muestra la línea que suena entre la portada y el título'),
                value: uiSettings.playerLyrics,
                onChanged: uiSettings.setPlayerLyrics,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text('Idioma de la letra'),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: LyricsLanguagePicker(),
              ),
              ListTile(
                leading: const Icon(Icons.animation_rounded),
                title: const Text('Animaciones'),
                subtitle: Text(animations.enabled ? 'Elige cuáles quieres ver' : 'Desactivadas'),
                onTap: () => go(sheetContext, () => Navigator.of(context).push(AnimationSettingsScreen.route())),
              ),
              ListTile(
                leading: const Icon(Icons.equalizer_rounded),
                title: const Text('Sonido'),
                subtitle: const Text('Ecualizador y transición entre canciones'),
                onTap: () => go(sheetContext, () => Navigator.of(context).push(SoundScreen.route())),
              ),
            ],
          ),
        ),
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
