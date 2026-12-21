import 'package:flutter/material.dart';

import '../widgets/mini_player.dart';
import '../widgets/tab_shell.dart';
import 'home_screen.dart';
import 'library_screen.dart';

/// Música del dispositivo: Inicio y Biblioteca de los archivos locales, con
/// el mini reproductor. Se abre desde la Biblioteca de YouTube o desde la
/// pantalla de inicio de sesión, y funciona igual que antes de la integración.
/// La Biblioteca carga la música aunque se abra en Inicio.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static Route<void> route() => MaterialPageRoute<void>(builder: (_) => const HomeShell());

  static const _destinations = <TabDestination>[
    (icon: Icons.home_outlined, selected: Icons.home_rounded, label: 'Inicio'),
    (icon: Icons.library_music_outlined, selected: Icons.library_music_rounded, label: 'Biblioteca'),
  ];

  @override
  Widget build(BuildContext context) {
    return TabShell(
      destinations: _destinations,
      pages: [
        (select) => HomeScreen(onOpenLibrary: () => select(1)),
        (_) => const LibraryScreen(),
      ],
      bottomBar: (standalone) => MiniPlayer(standalone: standalone),
    );
  }
}
