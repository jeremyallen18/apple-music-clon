import 'package:flutter/material.dart';

import '../services/animation_settings.dart';

/// Activar o desactivar las animaciones: todas a la vez o por grupo.
class AnimationSettingsScreen extends StatelessWidget {
  const AnimationSettingsScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const AnimationSettingsScreen());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animaciones')),
      body: ListenableBuilder(
        listenable: animations,
        builder: (context, _) => ListView(
          children: [
            SwitchListTile(
              title: const Text('Animaciones', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Apágalas todas para una interfaz más quieta o para ahorrar batería'),
              value: animations.enabled,
              onChanged: animations.setEnabled,
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Elige cuáles', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            ),
            for (final kind in AnimationKind.values)
              SwitchListTile(
                title: Text(kind.label),
                subtitle: Text(kind.description),
                value: animations.chosen(kind),
                // Con el general apagado se ven deshabilitadas, pero se recuerda la elección.
                onChanged: animations.enabled ? (v) => animations.setKind(kind, v) : null,
              ),
          ],
        ),
      ),
    );
  }
}
