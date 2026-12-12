import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../services/player_controller.dart';
import '../services/system_audio_effects.dart';

/// Ajustes de sonido: transición entre canciones y ecualizador del teléfono.
class SoundScreen extends StatelessWidget {
  const SoundScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const SoundScreen());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sonido')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: const [
          _CrossfadeSection(),
          Divider(height: 32),
          _SystemEqualizerSection(),
        ],
      ),
    );
  }
}

String _crossfadeLabel(int seconds) => seconds == 0 ? 'Desactivada' : '$seconds s';

class _CrossfadeSection extends StatelessWidget {
  const _CrossfadeSection();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        const options = PlayerController.crossfadeOptions;
        final seconds = player.crossfade.inSeconds;
        final index = options.indexOf(seconds).clamp(0, options.length - 1);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child:
                        Text('Transición entre canciones', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                  Text(_crossfadeLabel(seconds), style: const TextStyle(color: kAccent)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'El final de cada canción se mezcla con el inicio de la siguiente.',
                style: TextStyle(color: context.textMuted),
              ),
              Slider(
                value: index.toDouble(),
                max: (options.length - 1).toDouble(),
                divisions: options.length - 1,
                label: _crossfadeLabel(options[index]),
                onChanged: (v) => player.setCrossfade(Duration(seconds: options[v.round()])),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Ecualizador del teléfono (SoundAlive en Samsung, el de Android en otros).
/// La app registra su audio para que el teléfono le aplique sus efectos; así
/// funcionan con cualquier salida, incluidos los audífonos Bluetooth.
class _SystemEqualizerSection extends StatefulWidget {
  const _SystemEqualizerSection();

  @override
  State<_SystemEqualizerSection> createState() => _SystemEqualizerSectionState();
}

class _SystemEqualizerSectionState extends State<_SystemEqualizerSection> {
  late final Future<bool> _available = SystemAudioEffects.hasPanel();

  Future<void> _open() async {
    final opened = await SystemAudioEffects.openPanel(player.audioSessionId);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se pudo abrir el ecualizador del teléfono')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snap) {
        final available = snap.data;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Ecualizador', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                available == false
                    ? 'Este teléfono no tiene un ecualizador del sistema que se pueda abrir.'
                    : 'Se usa el ecualizador y los efectos de sonido del teléfono. '
                        'Se aplican a esta app con cualquier salida, también con audífonos Bluetooth.',
                style: TextStyle(color: context.textMuted),
              ),
              const SizedBox(height: 12),
              if (available == true)
                FilledButton.tonalIcon(
                  onPressed: _open,
                  icon: const Icon(Icons.graphic_eq_rounded),
                  label: const Text('Abrir ecualizador del teléfono'),
                ),
            ],
          ),
        );
      },
    );
  }
}
