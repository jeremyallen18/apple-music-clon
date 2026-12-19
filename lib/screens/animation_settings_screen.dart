import 'package:flutter/material.dart';

import '../services/animation_settings.dart';
import '../utils/theme_colors.dart';
import '../widgets/grouped_list.dart';
import '../widgets/list_rows.dart';

/// Activar o desactivar las animaciones: todas a la vez o por grupo.
class AnimationSettingsScreen extends StatelessWidget {
  const AnimationSettingsScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const AnimationSettingsScreen());

  static const _icons = {
    AnimationKind.background: (Icons.blur_on_rounded, Color(0xff5e5ce6)),
    AnimationKind.artwork: (Icons.album_rounded, Color(0xffff2d55)),
    AnimationKind.controls: (Icons.touch_app_rounded, Color(0xff0a84ff)),
    AnimationKind.lyrics: (Icons.lyrics_rounded, Color(0xffff9f0a)),
    AnimationKind.screens: (Icons.flip_to_front_rounded, Color(0xff30d158)),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.groupedBackground,
      appBar: AppBar(title: const Text('Animaciones'), backgroundColor: context.groupedBackground),
      body: ListenableBuilder(
        listenable: animations,
        builder: (context, _) => GroupedListView(
          children: [
            GroupedSection(
              footer: 'Apágalas todas para una interfaz más quieta o para ahorrar batería.',
              children: [
                SettingsSwitchRow(
                  icon: const RowIcon(Icons.animation_rounded, color: Color(0xffbf5af2)),
                  title: 'Animaciones',
                  value: animations.enabled,
                  onChanged: animations.setEnabled,
                ),
              ],
            ),
            GroupedSection(
              header: 'Elige cuáles',
              // Con el general apagado se ven deshabilitadas, pero se recuerda la elección.
              footer: animations.enabled ? null : 'Activa las animaciones para elegir cuáles ver.',
              children: [
                for (final kind in AnimationKind.values)
                  Opacity(
                    opacity: animations.enabled ? 1 : 0.5,
                    child: SettingsSwitchRow(
                      icon: RowIcon(_icons[kind]!.$1, color: _icons[kind]!.$2),
                      title: kind.label,
                      subtitle: kind.description,
                      value: animations.chosen(kind),
                      onChanged: animations.enabled ? (v) => animations.setKind(kind, v) : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
