import 'package:flutter/material.dart';

import '../utils/layout.dart';
import '../utils/theme_colors.dart';
import 'frosted_bar.dart';

/// Una pestaña de [TabShell].
typedef TabDestination = ({IconData icon, IconData selected, String label});

/// Pestañas con una barra de reproducción encima de la navegación.
/// - En vertical: barra inferior translúcida con [bottomBar] encima. El
///   contenido pasa por debajo de la barra.
/// - En horizontal: la navegación va a un costado (así queda más alto para el
///   contenido) y [bottomBar] queda abajo, junto a ella.
/// Las pestañas se mantienen vivas al cambiar de una a otra.
class TabShell extends StatefulWidget {
  const TabShell({
    super.key,
    required this.destinations,
    required this.pages,
    required this.bottomBar,
  }) : assert(destinations.length == pages.length);

  final List<TabDestination> destinations;

  /// Cada página recibe cómo cambiar de pestaña (por ejemplo, "Ir a la biblioteca").
  final List<Widget Function(ValueChanged<int> select)> pages;

  /// La barra de reproducción; `standalone` es true cuando va sola al pie (en horizontal).
  final Widget Function(bool standalone) bottomBar;

  @override
  State<TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<TabShell> {
  int _tab = 0;

  /// Las pestañas cambian de lugar al girar el teléfono: con esta llave Flutter
  /// las mueve sin volver a crearlas.
  final _pagesKey = GlobalKey();

  /// Fija: si cambiara en cada reconstrucción, las barras se volverían a armar.
  final _backdropKey = BackdropKey();

  void _select(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      key: _pagesKey,
      index: _tab,
      children: [for (final page in widget.pages) page(_select)],
    );
    return PopScope(
      // "Atrás" en otra pestaña vuelve a la primera antes de salir.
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
            widget.bottomBar(false),
            // La barra de navegación ya deja el espacio del borde inferior del teléfono.
            NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _select,
              destinations: [
                for (final d in widget.destinations)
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
                for (final d in widget.destinations)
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
                bottomNavigationBar: widget.bottomBar(true),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
