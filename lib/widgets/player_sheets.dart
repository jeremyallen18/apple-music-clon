import 'dart:async';

import 'package:flutter/material.dart';

import '../main.dart';
import '../services/player_controller.dart';
import '../utils/format.dart';

/// Texto corto de la velocidad: "1x", "1.25x", "0.5x".
String speedLabel(double speed) {
  final s = speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '${s}x';
}

Future<void> showSpeedSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListenableBuilder(
        listenable: player,
        builder: (_, __) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SheetTitle('Velocidad de reproducción'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final s in PlayerController.speeds)
                    ChoiceChip(
                      label: Text(speedLabel(s)),
                      selected: player.speed == s,
                      onSelected: (_) => player.setSpeed(s),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showSleepTimerSheet(BuildContext context) {
  void set(BuildContext sheetContext, VoidCallback action) {
    action();
    Navigator.pop(sheetContext);
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetTitle('Temporizador'),
          if (player.sleepTimerActive)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: SleepTimerStatus(style: TextStyle(color: kAccent, fontWeight: FontWeight.w600)),
            ),
          for (final minutes in const [15, 30, 45, 60])
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: Text('$minutes minutos'),
              onTap: () => set(sheetContext, () => player.setSleepTimer(Duration(minutes: minutes))),
            ),
          ListTile(
            leading: const Icon(Icons.music_off_outlined),
            title: const Text('Al terminar la canción'),
            onTap: () => set(sheetContext, player.setStopAfterCurrent),
          ),
          if (player.sleepTimerActive)
            ListTile(
              leading: const Icon(Icons.timer_off_outlined, color: kAccent),
              title: const Text('Desactivar temporizador', style: TextStyle(color: kAccent)),
              onTap: () => set(sheetContext, player.cancelSleepTimer),
            ),
        ],
      ),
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

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );
}
