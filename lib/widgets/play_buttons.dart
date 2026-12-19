import 'dart:math';

import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/player_controller.dart';
import 'pressable.dart';

/// Botones "Reproducir" y "Aleatorio" para una lista de canciones.
class PlayButtons extends StatelessWidget {
  const PlayButtons({super.key, required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    final empty = songs.isEmpty;
    return Row(
      children: [
        Expanded(
          child: ActionButton(
            icon: Icons.play_arrow_rounded,
            label: 'Reproducir',
            onPressed: empty ? null : () => player.playQueue(songs, 0, shuffle: false),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ActionButton(
            icon: Icons.shuffle_rounded,
            label: 'Aleatorio',
            onPressed: empty ? null : () => player.playQueue(songs, Random().nextInt(songs.length), shuffle: true),
          ),
        ),
      ],
    );
  }
}
