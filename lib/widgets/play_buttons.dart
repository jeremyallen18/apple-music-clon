import 'dart:math';

import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/player_controller.dart';

/// Botones "Reproducir" y "Aleatorio" para una lista de canciones.
class PlayButtons extends StatelessWidget {
  const PlayButtons({super.key, required this.songs});

  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: () => player.playQueue(songs, 0, shuffle: false),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Reproducir'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: () => player.playQueue(songs, Random().nextInt(songs.length), shuffle: true),
            icon: const Icon(Icons.shuffle_rounded),
            label: const Text('Aleatorio'),
          ),
        ),
      ],
    );
  }
}
