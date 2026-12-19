# Apple Music clon

Reproductor de música para Android hecho en Flutter. Lee los archivos de audio guardados en el teléfono y los muestra con una interfaz inspirada en Apple Music. No necesita cuenta ni conexión; internet solo se usa para letras, portadas y traducción.

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%3E%3D3.3-0175C2?logo=dart&logoColor=white)
![Android](https://img.shields.io/badge/Android-Auto%20compatible-3DDC84?logo=android&logoColor=white)

## Capturas

| Inicio | Biblioteca | Reproductor |
|:---:|:---:|:---:|
| <img src="docs/capturas/inicio.jpg" width="240" alt="Pantalla de inicio"> | <img src="docs/capturas/biblioteca.jpg" width="240" alt="Biblioteca"> | <img src="docs/capturas/reproductor.jpg" width="240" alt="Reproductor"> |

| Letra en karaoke | Álbum | Sonido |
|:---:|:---:|:---:|
| <img src="docs/capturas/letra.jpg" width="240" alt="Letra sincronizada"> | <img src="docs/capturas/album.jpg" width="240" alt="Pantalla de álbum"> | <img src="docs/capturas/sonido.jpg" width="240" alt="Ajustes de sonido"> |

## Funciones principales

### Inicio
- Saludo según la hora y la fecha. Al tocarlo se cambia el nombre; el círculo con la inicial abre Ajustes.
- Accesos rápidos a "Aleatorio" y "Favoritas".
- Secciones "Escuchadas recientemente" y "Tus álbumes principales". Sin historial, muestra las novedades de la biblioteca.
- Barra inferior translúcida con dos pestañas: Inicio y Biblioteca. El mini reproductor queda encima.

### Biblioteca
- Busca canciones en `Music` y `Download`, y en las carpetas que se agreguen.
- Formatos: mp3, m4a, aac, flac, wav, ogg y opus.
- Lee título, artista, álbum, duración y portada de las etiquetas del archivo.
- Pestañas de canciones, artistas, álbumes, géneros, carpetas y listas, con detalle para cada una.
- Orden por título, artista, álbum, fecha de alta, duración o más escuchadas. Se recuerda.
- Buscador por canción, artista o álbum. El menú ⋯ de arriba tiene carpetas, buscar música nueva y sonido.
- Menú ⋯ en cada canción: favoritos, cola, agregar a lista, ir al álbum o al artista y editar datos.
- La biblioteca se guarda: abre al instante y solo vuelve a leer archivos nuevos o modificados.

### Listas
- Listas automáticas "Agregadas recientemente" y "Más escuchadas". Una reproducción cuenta a los 30 s o a la mitad de la canción.
- Listas propias: crear, renombrar, eliminar, agregar, reordenar y quitar canciones. Deslizar una canción a la izquierda la quita, con opción de deshacer.
- Favoritos (❤️), fija al inicio de "Listas".

### Reproductor
- Mini reproductor: deslizar a los lados cambia de canción; hacia arriba abre el reproductor.
- Reproductor completo: deslizar la portada cambia de canción; arrastrar hacia abajo o tocar la barrita de arriba lo cierra.
- Tocar el artista o el álbum bajo el título abre su pantalla.
- Fondo animado con los colores de la portada. Va más lento en pausa.
- "Más opciones" (⋯): velocidad, temporizador, agregar a lista, editar, sonido y ajustes del reproductor (letra en pantalla, idioma de la letra y animaciones).
- Velocidad de 0.5x a 2x, guardada entre sesiones.
- Temporizador para dormir: 15, 30, 45 o 60 minutos, o al terminar la canción.
- Aleatorio y repetir todas o una.
- Cola editable ("A continuación"): reordenar, quitar, "Reproducir a continuación" y "Agregar a la cola". Tiene aleatorio, repetir y controles de reproducción.
- Reanuda la última sesión (cola, canción y minuto) al abrir la app.

### Letras
- Usa el archivo `.lrc` junto a la canción o la letra guardada en el archivo.
- Si no hay, se busca en internet (LRCLIB). La elegida se guarda solo en la app.
- Las letras sincronizadas se iluminan de izquierda a derecha, como en un karaoke.
- La pantalla de letra tiene barra de avance y controles de reproducción.
- Traducción gratuita al español: se elige ver el original, el español o ambos.
- Se puede mostrar la letra dentro del reproductor, entre la portada y el título.

### Sonido
- Transición suave entre canciones de 2 a 12 segundos.
- Abre el ecualizador del teléfono (en Samsung, SoundAlive). Funciona también con Bluetooth.

### Edición de datos
- Editar título, artista, álbum, año, pista, género y portada en mp3, m4a, flac y wav.
- En Android 11+ pide "Acceso a todos los archivos".
- Se edita una copia. El original solo se reemplaza si la escritura salió bien.
- Sugerencias automáticas desde iTunes y MusicBrainz, ordenadas por coincidencia.
- La portada se descarga en alta calidad, se recorta en cuadrado y se ajusta a 1000 px.

### Sistema
- Notificación y controles en pantalla de bloqueo. Sigue sonando en segundo plano.
- Pausa al desconectar audífonos y durante llamadas.
- Android Auto: canciones, artistas, álbumes y listas, más búsqueda por voz ("Ok Google, pon … en Reproductor").
- Tema claro, oscuro o del sistema. El reproductor y la letra siempre son oscuros.
- Animaciones: se desactivan todas o por grupo desde Ajustes → Animaciones, o desde el reproductor en Más opciones → Ajustes.

## Tecnologías

| Paquete | Uso |
|---|---|
| `just_audio` | Reproducción |
| `audio_service` | Notificación, segundo plano y Android Auto |
| `audio_session` | Audífonos y llamadas |
| `audio_metadata_reader` | Lectura de etiquetas |
| `permission_handler` | Permisos de almacenamiento |
| `file_picker` | Elegir carpetas y portadas |
| `shared_preferences` | Ajustes y estado guardado |
| `http` / `image` | Letras, sugerencias y portadas |

## Requisitos
- Flutter 3 con Dart 3.3 o superior.
- Teléfono o emulador con Android.

## Ejecutar
```
flutter pub get
flutter run
```

Para generar el APK:
```
flutter build apk --release
```

Pruebas:
```
flutter test
```

## Android Auto
Una app instalada fuera de Play Store no aparece en el auto hasta activar, en la app Android Auto del teléfono,
los ajustes de desarrollador (tocar 10 veces la versión) y luego "Fuentes desconocidas".

## Estructura
```
lib/
├── main.dart          Arranque
├── models/            Canción, listas, letras y agrupado (artista, álbum, género, carpeta)
├── services/          Biblioteca, reproductor, letras, traducción, etiquetas, ajustes y Android Auto
├── screens/           Inicio, biblioteca, reproductor, letra, álbum, artista, cola, sonido y edición
├── utils/             Tema (app_theme.dart), colores y formatos
└── widgets/           Portada, mini reproductor, texto karaoke, filas, tarjetas, hojas y controles
test/                  Pruebas de modelos, servicios y pantallas
```

Archivos clave:
- `lib/services/player_controller.dart`: cola, reproducción, transición y Android Auto.
- `lib/services/library_service.dart`: permisos, carpetas, escaneo y portadas.
- `lib/services/lyrics_service.dart` y `lib/services/online_lyrics.dart`: letras locales y de internet.
- `lib/services/lyrics_translator.dart`: traducción de letras.
- `lib/services/system_audio_effects.dart`: ecualizador del teléfono.
- `lib/services/tag_editor.dart`: escritura de etiquetas.
- `lib/services/metadata_search.dart` y `lib/services/cover_image.dart`: sugerencias y portadas.
- `lib/services/media_browser.dart`: biblioteca para Android Auto.

## Autor
Jeremy Allen ([@jeremyallen18](https://github.com/jeremyallen18))
