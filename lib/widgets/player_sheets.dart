import 'dart:async';

import 'package:flutter/material.dart';

import '../services/player_controller.dart';
import '../utils/app_theme.dart';
import '../utils/format.dart';
import '../utils/theme_colors.dart';
import 'app_sheet.dart';
import 'lyrics_language_picker.dart';

/// Texto corto de la velocidad: "1x", "1.25x", "0.5x".
String speedLabel(double speed) {
  final s = speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '${s}x';
}

Future<void> showSpeedSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: player,
      builder: (_, __) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: 'Velocidad de reproducción', subtitle: 'Se recuerda entre sesiones'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedPicker<double>(
              value: player.speed,
              onChanged: player.setSpeed,
              options: {for (final s in PlayerController.speeds) s: (null, speedLabel(s))},
            ),
          ),
          if (player.speed != 1)
            Center(
              child: TextButton(onPressed: () => player.setSpeed(1), child: const Text('Volver a velocidad normal')),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

Future<void> showSleepTimerSheet(BuildContext context) {
  void set(BuildContext sheetContext, VoidCallback action) {
    action();
    Navigator.pop(sheetContext);
  }

  return showAppSheet<void>(
    context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Temporizador', style: AppText.title3),
              const SizedBox(height: 2),
              if (player.sleepTimerActive)
                SleepTimerStatus(
                  style: AppText.subhead.copyWith(color: sheetContext.accent, fontWeight: FontWeight.w600),
                )
              else
                Text('Pausa la música después de un tiempo',
                    style: AppText.subhead.copyWith(color: sheetContext.textMuted)),
            ],
          ),
        ),
        const SheetDivider(),
        for (final minutes in const [15, 30, 45, 60])
          SheetAction(
            icon: Icons.timer_outlined,
            label: minutes == 60 ? '1 hora' : '$minutes minutos',
            onTap: () => set(sheetContext, () => player.setSleepTimer(Duration(minutes: minutes))),
          ),
        SheetAction(
          icon: Icons.music_off_outlined,
          label: 'Al terminar la canción',
          highlighted: player.stopAfterCurrent,
          onTap: () => set(sheetContext, player.setStopAfterCurrent),
        ),
        if (player.sleepTimerActive) ...[
          const SheetDivider(),
          SheetAction(
            icon: Icons.timer_off_outlined,
            label: 'Desactivar temporizador',
            destructive: true,
            onTap: () => set(sheetContext, player.cancelSleepTimer),
          ),
        ],
      ],
    ),
  );
}

/// Estado del temporizador con cuenta regresiva ("Se pausará en 12:34").
class SleepTimerStatus extends StatefulWidget {
  const SleepTimerStatus({super.key, this.style, this.short = false});

  final TextStyle? style;

  /// Solo el tiempo restante ("12:34"), para mostrar junto a un ícono.
  final bool short;

  @override
  State<SleepTimerStatus> createState() => _SleepTimerStatusState();
}

class _SleepTimerStatusState extends State<SleepTimerStatus> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final at = player.sleepAt;
    final String text;
    if (player.stopAfterCurrent) {
      text = widget.short ? 'Fin' : 'Se pausará al terminar la canción';
    } else if (at != null) {
      final left = formatDuration(at.difference(DateTime.now()));
      text = widget.short ? left : 'Se pausará en $left';
    } else {
      text = '';
    }
    return Text(text, style: widget.style);
  }
}
