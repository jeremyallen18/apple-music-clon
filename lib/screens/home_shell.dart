import 'package:flutter/material.dart';

import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'library_screen.dart';

/// Pantalla raíz: Inicio y Biblioteca con una barra inferior y el mini reproductor encima.
/// Las dos pestañas se mantienen vivas: la Biblioteca carga la música aunque se abra en Inicio.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _select(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // "Atrás" en la Biblioteca vuelve a Inicio antes de salir de la app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            HomeScreen(onOpenLibrary: () => _select(1)),
            const LibraryScreen(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // La barra de navegación ya deja el espacio del borde inferior del teléfono.
            MediaQuery.removePadding(context: context, removeBottom: true, child: const MiniPlayer()),
            NavigationBar(
              height: 64,
              selectedIndex: _tab,
              onDestinationSelected: _select,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Inicio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: 'Biblioteca',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
