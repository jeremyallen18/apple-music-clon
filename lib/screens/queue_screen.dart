import 'package:flutter/material.dart';

import '../utils/theme_colors.dart';
import '../main.dart';
import '../services/player_controller.dart';
import '../utils/format.dart';
import '../widgets/artwork.dart';

/// Canción actual y cola "A continuación": reordenar, quitar y saltar.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cola')),
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final current = player.current;
          if (current == null) {
            return const Center(child: Text('Nada en reproducción'));
          }
          final upNext = player.upNext;
          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 24),
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Section('Reproduciendo'),
                ListTile(
                  leading: Artwork(path: current.path),
                  title: Text(current.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kAccent, fontWeight: FontWeight.w600)),
                  subtitle: Text(current.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Icon(
                    player.isPlaying ? Icons.graphic_eq_rounded : Icons.pause_rounded,
                    color: kAccent,
                  ),
                ),
                _Section(
                  upNext.isEmpty ? 'A continuación: nada más' : 'A continuación · ${upNext.length}',
                  action:
                      upNext.isEmpty ? null : TextButton(onPressed: player.clearUpNext, child: const Text('Borrar')),
                ),
                if (player.loop == LoopMode.all && upNext.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('Al terminar, la cola vuelve a empezar.',
                        style: TextStyle(color: context.textSubtle, fontSize: 13)),
                  ),
              ],
            ),
            itemCount: upNext.length,
            onReorderItem: player.moveUpNext,
            itemBuilder: (context, i) {
              final entry = upNext[i];
              final song = entry.song;
              return Dismissible(
                key: ValueKey(entry.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  color: Colors.red.shade900,
                  child: const Icon(Icons.delete_outline_rounded),
                ),
                onDismissed: (_) => player.removeEntry(entry),
                child: ListTile(
                  leading: Artwork(path: song.path),
                  title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    [song.artist, if (song.duration != null) formatDuration(song.duration!)].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle_rounded, color: context.textSubtle),
                    ),
                  ),
                  onTap: () => player.skipToEntry(entry),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            if (action != null) action!,
          ],
        ),
      );
}
