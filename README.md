# Reproductor local

Reproductor de música para Android que lee archivos de audio guardados en el teléfono.

## Funciones
- Busca canciones en `Music` y `Download` (y en las carpetas que se agreguen).
- Lee título, artista, álbum, duración y portada de las etiquetas del archivo.
- Formatos: mp3, m4a, aac, flac, wav, ogg y opus.
- Pestañas de canciones, artistas, álbumes, géneros, carpetas y listas, con pantalla de detalle para cada una.
- Orden de canciones por título, artista, álbum, fecha de alta, duración o más escuchadas (con orden inverso); se recuerda.
- Listas automáticas "Agregadas recientemente" y "Más escuchadas" (cuenta una reproducción a los 30 s o a la mitad de la canción).
- Listas de reproducción guardadas en la app: crear, renombrar, eliminar, agregar canciones (selector o menú de cada canción), reordenar y quitar.
- Búsqueda, reproducción aleatoria, repetir todas o una.
- Mini reproductor: deslizar a los lados cambia de canción; hacia arriba abre el reproductor.
- Reproductor completo: deslizar la portada a los lados cambia de canción y arrastrar hacia abajo lo cierra. Solo muestra los controles principales; "Más opciones" (⋯) despliega velocidad, temporizador, agregar a lista, editar y sonido. El botón de ajustes (⚙) también permite editar los datos de la canción.
- Fondo animado con los colores de la portada en el reproductor y la letra (más lento en pausa).
- Animaciones: se pueden desactivar todas o por grupo (fondo, portada, botones y textos, letra, pantallas) desde Ajustes ⚙ → Animaciones.
- Favoritos (❤️ en el reproductor y en el menú de cada canción), fija al inicio de "Listas".
- Temporizador para dormir: 15, 30, 45 o 60 minutos, o al terminar la canción.
- Letras: archivo `.lrc` junto a la canción o letra guardada en el archivo; las sincronizadas avanzan con la música. Si no hay, se buscan en internet (LRCLIB) y la elegida se guarda solo en la app; desde ⋮ se puede buscar otra o quitarla.
- Velocidad de reproducción de 0.5x a 2x, guardada entre sesiones.
- Ecualizador con preajustes (Plano, Más graves, Rock, Voz, etc.) y bandas ajustables; usa las bandas que ofrece el teléfono.
- Transición suave entre canciones de 2 a 12 segundos (pantalla "Sonido", ícono de ajustes en la biblioteca o en el reproductor).
- Editar datos de una canción (título, artista, álbum, año, pista, género y portada) en mp3, m4a, flac y wav. En Android 11+ pide "Acceso a todos los archivos". Se edita una copia y el original solo se reemplaza si la escritura salió bien.
- Al editar, busca sola en internet (iTunes y MusicBrainz) y muestra sugerencias ordenadas por coincidencia con las etiquetas actuales. Al elegir una se llenan los campos (menos el título, que se conserva) y se descarga la portada en alta calidad, recortada en cuadrado y ajustada a 1000 px (JPEG). Las portadas se guardan en la caché privada de la app, que no aparece en la galería. Si se cambian título, artista o álbum en el formulario, "Actualizar" vuelve a buscar con esos datos.
- Android Auto: canciones, artistas, álbumes y listas navegables desde el auto, y búsqueda por voz ("Ok Google, pon … en Reproductor").
- La biblioteca se guarda: abre al instante y solo vuelve a leer archivos nuevos o modificados.
- Reanuda la última sesión (cola, canción y minuto) al abrir la app.
- Cola editable ("A continuación"): reordenar, quitar, "Reproducir a continuación" y "Agregar a la cola".
- Notificación y controles en pantalla de bloqueo (audio_service); sigue sonando en segundo plano.
- Pausa al desconectar audífonos y durante llamadas (audio_session).
- Reproducción con just_audio.

## Android Auto
Una app instalada fuera de Play Store no aparece en el auto hasta activar, en la app Android Auto del teléfono,
los ajustes de desarrollador (tocar 10 veces la versión) y luego "Fuentes desconocidas".

## Estructura
- `lib/main.dart`: arranque y tema.
- `lib/models/song.dart`: modelo de canción.
- `lib/models/collections.dart`: agrupado por artista, álbum, género y carpeta; criterios de orden.
- `lib/services/play_stats.dart`: contador de reproducciones.
- `lib/models/playlist.dart` y `lib/services/playlist_store.dart`: listas de reproducción y su guardado.
- `lib/services/library_service.dart`: permisos, carpetas, escaneo y portadas.
- `lib/services/player_controller.dart`: cola, control de reproducción, transición y Android Auto.
- `lib/services/media_browser.dart`: biblioteca navegable para Android Auto.
- `lib/services/equalizer.dart`: ecualizador y preajustes.
- `lib/services/tag_editor.dart`: escritura de etiquetas.
- `lib/services/metadata_search.dart` y `lib/services/cover_image.dart`: búsqueda de datos en internet y preparación de portadas.
- `lib/screens/`: biblioteca (pestañas), artista, álbum, cola, reproductor completo, sonido y edición de datos.
- `lib/widgets/`: portada, fila de canción, tarjeta de álbum, botones de reproducción y mini reproductor.

## Ejecutar
```
flutter pub get
flutter run
```
