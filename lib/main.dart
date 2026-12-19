import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_shell.dart';
import 'services/animation_settings.dart';
import 'services/artwork_colors.dart';
import 'services/library_service.dart';
import 'services/lyrics_translator.dart';
import 'services/play_stats.dart';
import 'services/player_controller.dart';
import 'services/playlist_store.dart';
import 'services/ui_settings.dart';
import 'utils/app_theme.dart';

export 'utils/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _limitImageCache();
  // La app se dibuja detrás de las barras del sistema (de borde a borde).
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Lo que no depende entre sí se carga a la vez para abrir antes.
  await Future.wait([
    animations.load(),
    uiSettings.load(),
    lyricsTranslator.load(),
  ]);
  await Future.wait([
    initPlayer(),
    playlists.load(),
    playStats.load(),
  ]);
  runApp(const MusicPlayerApp());
}

/// Las portadas se decodifican al tamaño en pantalla; con este límite la caché
/// de imágenes decodificadas no crece sin control al recorrer la biblioteca.
void _limitImageCache() {
  PaintingBinding.instance.imageCache
    ..maximumSize = 300
    ..maximumSizeBytes = 60 << 20; // 60 MB (por defecto, 100 MB).
  WidgetsBinding.instance.addObserver(_MemoryPressureObserver());
}

/// Si Android avisa que queda poca memoria, se sueltan las portadas guardadas;
/// se vuelven a leer cuando hagan falta.
class _MemoryPressureObserver with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() {
    LibraryService.clearArtworkCache();
    ArtworkColors.clear();
    PaintingBinding.instance.imageCache.clear();
  }
}

/// Mantiene oscuro lo que va sobre los colores de la portada (reproductor, letra),
/// aunque la app esté en modo claro. También aclara los íconos de las barras del sistema.
class AlwaysDark extends StatelessWidget {
  const AlwaysDark({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBarsFor(Brightness.dark),
        child: Theme(data: kDarkTheme, child: child),
      );
}

class MusicPlayerApp extends StatelessWidget {
  const MusicPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: uiSettings,
      builder: (context, _) => MaterialApp(
        title: 'Música',
        debugShowCheckedModeBanner: false,
        theme: kLightTheme,
        darkTheme: kDarkTheme,
        themeMode: uiSettings.themeMode,
        // Íconos de las barras del sistema según el tema en uso.
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBarsFor(Theme.of(context).brightness),
          child: child!,
        ),
        home: const HomeShell(),
      ),
    );
  }
}
