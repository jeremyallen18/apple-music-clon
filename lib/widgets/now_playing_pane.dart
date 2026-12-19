import 'package:flutter/material.dart';

import '../models/song.dart';
import 'artwork.dart';
import 'transport.dart';

/// Columna izquierda de la letra y la cola en horizontal: la portada con el
/// título, la barra de progreso y los controles. Arriba va [header]
/// (cerrar y opciones). A la derecha queda la letra o la cola.
class NowPlayingPane extends StatelessWidget {
  const NowPlayingPane({super.key, required this.header, required this.song});

  final Widget header;
  final Song song;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        header,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // La portada se achica para dejar lugar al título y los controles.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Artwork(path: song.path, size: 280, radius: 10),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: Colors.white60),
                ),
              ],
            ),
          ),
        ),
        const SeekBar(horizontalPadding: 24),
        const TransportControls(),
        const SizedBox(height: 4),
      ],
    );
  }
}
