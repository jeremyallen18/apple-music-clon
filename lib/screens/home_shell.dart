import 'package:flutter/material.dart';

import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import '../widgets/frosted_bar.dart';
import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'library_screen.dart';

/// Pantalla raíz: Inicio y Biblioteca con el mini reproductor.
/// - En vertical: barra inferior translúcida con el mini reproductor encima.
///   El contenido pasa por debajo de la barra.
/// - En horizontal: la navegación va a un costado (así queda más alto para el
///   contenido) y el mini reproductor queda abajo, junto a ella.
/// Las dos pestañas se mantienen vivas: la Biblioteca carga la música aunque se abra en Inicio.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  /// Las pestañas cambian de lugar al girar el teléfono: con esta llave Flutter
  /// las mueve sin volver a crearlas (la biblioteca no se vuelve a cargar).
  final _pagesKey = GlobalKey();

  /// Fija: si cambiara en cada reconstrucción, las barras se volverían a armar.
  final _backdropKey = BackdropKey();

  void _select(int tab) => setState(() => _tab = tab);

  static const _destinations = [
    (icon: Icons.home_outlined, selected: Icons.home_rounded, label: 'Inicio'),
    (icon: Icons.library_music_outlined, selected: Icons.library_music_rounded, label: 'Biblioteca'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      key: _pagesKey,
      index: _tab,
      children: [
        HomeScreen(onOpenLibrary: () => _select(1)),
        const LibraryScreen(),
      ],
    );
    return PopScope(
      // "Atrás" en la Biblioteca vuelve a Inicio antes de salir de la app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      // Las barras translúcidas de esta pantalla comparten el desenfoque (ver FrostedBar).
      child: BackdropGroup(
        backdropKey: _backdropKey,
        child: context.isLandscape ? _sideLayout(context, pages) : _bottomLayout(pages),
      ),
    );
  }

  Widget _bottomLayout(Widget pages) {
    return Scaffold(
      extendBody: true,
      body: pages,
      bottomNavigationBar: FrostedBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            // La barra de navegación ya deja el espacio del borde inferior del teléfono.
            NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _select,
              destinations: [
                for (final d in _destinations)
                  NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: d.label),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sideLayout(BuildContext context, Widget pages) {
    // Fondo propio: la barra lateral es translúcida y debajo no hay otra pantalla.
    // (No es un Scaffold: los avisos deben salir sobre el contenido, no bajo la barra.)
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: context.barTint,
              border: Border(right: BorderSide(color: context.separator, width: 0.5)),
            ),
            // Deja libre por su cuenta la barra de estado y la cámara (a la izquierda).
            child: NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: _select,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: Text(d.label)),
              ],
            ),
          ),
          Expanded(
            // La navegación ya ocupa el costado izquierdo: el contenido no lo vuelve a dejar.
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              child: Scaffold(
                extendBody: true,
                body: pages,
                bottomNavigationBar: const MiniPlayer(standalone: true),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
