import 'package:flutter/material.dart';

import '../services/player_controller.dart';
import '../services/system_audio_effects.dart';
import '../utils/app_theme.dart';
import '../utils/theme_colors.dart';
import '../widgets/grouped_list.dart';
import '../widgets/list_rows.dart';
import '../widgets/song_actions.dart';

/// Ajustes de sonido: transición entre canciones y ecualizador del teléfono.
class SoundScreen extends StatelessWidget {
  const SoundScreen({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const SoundScreen());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.groupedBackground,
      appBar: AppBar(title: const Text('Sonido'), backgroundColor: context.groupedBackground),
      body: const GroupedListView(
        children: [
          _CrossfadeSection(),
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
        final muted = AppText.caption.copyWith(color: context.textMuted);
        return GroupedSection(
          header: 'Transición entre canciones',
          footer: 'El final de cada canción se mezcla con el inicio de la siguiente.',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                children: [
                  Row(
                    children: [
                      const RowIcon(Icons.compare_arrows_rounded, color: Color(0xff5e5ce6)),
                      const SizedBox(width: 14),
                      const Expanded(child: Text('Duración', style: AppText.body)),
                      Text(
                        _crossfadeLabel(seconds),
                        style: AppText.body.copyWith(color: seconds == 0 ? context.textMuted : context.accent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Slider(
                    value: index.toDouble(),
                    max: (options.length - 1).toDouble(),
                    divisions: options.length - 1,
                    label: _crossfadeLabel(options[index]),
                    onChanged: (v) => player.setCrossfade(Duration(seconds: options[v.round()])),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [Text('No', style: muted), Text('${options.last} s', style: muted)],
                    ),
                  ),
                ],
              ),
            ),
          ],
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
    if (!opened && mounted) showToast(ScaffoldMessenger.of(context), 'No se pudo abrir el ecualizador del teléfono');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snap) {
        final available = snap.data;
        return GroupedSection(
          header: 'Ecualizador',
          footer: available == false
              ? 'Este teléfono no tiene un ecualizador del sistema que se pueda abrir.'
              : 'Se usa el ecualizador y los efectos de sonido del teléfono. '
                  'Se aplican a esta app con cualquier salida, también con audífonos Bluetooth.',
          children: [
            // Sin ecualizador (o mientras se consulta) la fila se ve apagada.
            Opacity(
              opacity: available == true ? 1 : 0.45,
              child: SettingsRow(
                icon: const RowIcon(Icons.graphic_eq_rounded, color: Color(0xffff375f)),
                title: 'Abrir ecualizador del teléfono',
                trailing: available == true ? Icon(Icons.open_in_new_rounded, size: 20, color: context.textFaint) : null,
                onTap: available == true ? _open : null,
              ),
            ),
          ],
        );
      },
    );
  }
}
