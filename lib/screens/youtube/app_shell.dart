import 'package:flutter/material.dart';

import '../../widgets/player/now_playing_bar.dart';
import '../../widgets/tab_shell.dart';
import 'search_screen.dart';
import 'youtube_home_screen.dart';
import 'youtube_library_screen.dart';

/// Pantalla principal con la cuenta conectada: Inicio, Biblioteca y Buscar,
/// con la barra de la última canción de YouTube encima de la navegación.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static const _destinations = <TabDestination>[
    (icon: Icons.home_outlined, selected: Icons.home_rounded, label: 'Inicio'),
    (icon: Icons.library_music_outlined, selected: Icons.library_music_rounded, label: 'Biblioteca'),
    (icon: Icons.search_rounded, selected: Icons.saved_search_rounded, label: 'Buscar'),
  ];

  @override
  Widget build(BuildContext context) {
    return TabShell(
      destinations: _destinations,
      pages: [
        (select) => YouTubeHomeScreen(onOpenLibrary: () => select(1)),
        (_) => const YouTubeLibraryScreen(),
        (_) => const SearchScreen(),
      ],
      bottomBar: (standalone) => NowPlayingBar(standalone: standalone),
    );
  }
}
