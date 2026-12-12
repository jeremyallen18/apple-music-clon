import 'package:flutter/material.dart';

import '../services/artwork_colors.dart';
import '../services/player_controller.dart';

/// Fondo con los colores de la portada de la canción que suena.
class CurrentSongBackground extends StatelessWidget {
  const CurrentSongBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, child) => ArtworkBackground(
        path: player.current?.path,
        moving: player.isPlaying,
        child: child!,
      ),
      child: child,
    );
  }
}
