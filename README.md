# Apple Music clon

Reproductor de música para Android hecho en Flutter, con una interfaz en español inspirada en Apple Music. Tiene dos fuentes de música:

- **YouTube**: se conecta la cuenta de Google y se navega la biblioteca propia (listas, "Me gusta" y suscripciones). Los videos se reproducen con el reproductor oficial de YouTube incrustado.
- **El dispositivo**: lee los archivos de audio guardados en el teléfono. No necesita cuenta ni conexión.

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

## YouTube (cuenta de Google)

### Qué hace
- Inicio de sesión con la cuenta de Google del usuario. La contraseña la pide Google; la app nunca la ve.
- Permiso de solo lectura (`youtube.readonly`) sobre la cuenta de YouTube.
- Inicio: saludo con el nombre de la cuenta, "Reproducido recientemente", tus listas, "Me gusta" y suscripciones.
- Biblioteca: listas de reproducción propias, "Me gusta", suscripciones y el acceso a la música del dispositivo.
- Pantalla de cada lista y de cada canal (videos recientes y listas del canal).
- Buscar: canciones (categoría Música de YouTube), listas de reproducción y artistas (canales).
- Reproduciendo: el reproductor oficial de YouTube arriba, visible y con sus controles. Debajo van el título, el canal, "Reproduciendo desde", anterior y siguiente, y la cola.
- La biblioteca se guarda en el teléfono por cuenta. Abre al instante con lo guardado y se sincroniza con YouTube.
- "Sincronizar biblioteca" manual (botón o deslizar hacia abajo). Muestra la fecha de la última sincronización completa.
- Sin conexión se muestran los datos guardados, con un aviso.
- Cerrar sesión conserva la caché de la cuenta. "Quitar cuenta y borrar datos guardados" revoca el permiso y borra la caché.

### Cómo funciona
- API oficial: YouTube Data API v3, llamada directo desde la app. No hay servidor propio.
- Autenticación: `google_sign_in` (Credential Manager en Android). Google Play Services guarda y renueva los tokens; la app no los almacena ni los registra.
- Reproducción: `youtube_player_iframe`, que usa la IFrame Player API oficial dentro de un WebView.
- Caché: archivos JSON en `youtube/<cuenta>/` dentro de la carpeta de la app. Cada cuenta tiene su carpeta. Las escrituras reemplazan el archivo de una vez.
- Sincronización: lo que llega reemplaza lo guardado por identificador, sin duplicados. Lo eliminado en YouTube se quita. Si una parte falla, se conserva lo guardado de esa parte; si falla todo, la caché no cambia.

### Limitaciones
Son límites de la API oficial y de las políticas de YouTube, no errores de la app:

- **No hay álbumes, "canciones de la biblioteca" ni artistas de YouTube Music.** La YouTube Data API no los ofrece. Solo existen en la API interna de YouTube Music, que no está documentada y que las políticas de YouTube no permiten usar.
- "Suscripciones" incluye todos los canales suscritos, no solo artistas.
- La API no informa el álbum ni si una canción es explícita: esos datos quedan vacíos.
- Las listas de otros que se guardaron en la biblioteca no aparecen; solo las propias.
- **Sin segundo plano dentro de la app**: el video se pausa al salir de "Reproduciendo" o de la app. No hay notificación, pantalla de bloqueo ni Android Auto para YouTube. Las políticas de YouTube prohíben reproducir en segundo plano con el reproductor incrustado. Tampoco se usa imagen en imagen, porque esa ventana queda por debajo del tamaño mínimo que YouTube exige (200 × 200).
- Para escuchar en segundo plano, Reproduciendo tiene dos botones que pasan la canción y su lista a otra app:
  - **"Seguir en Brave"** abre music.youtube.com en Brave, aunque esté instalada la app de YouTube Music. Brave sigue reproduciendo con la app cerrada o la pantalla apagada; es una función del navegador. Sin Brave, se usa el navegador predeterminado, que puede no reproducir en segundo plano.
  - **"YouTube Music"** abre la app oficial. Allí el segundo plano requiere YouTube Premium.
- Lo que suena en Brave o en YouTube Music se controla desde la app:
  - La barra inferior muestra la canción, con pausa y siguiente.
  - Al tocarla se abre un panel con la portada, la barra de progreso, anterior/siguiente y "Abrir Brave".
  - Funciona con la sesión multimedia de Android, la misma de la notificación y la pantalla de bloqueo. Android solo deja hacerlo con **acceso a notificaciones**, que se activa una vez en Ajustes; la app lo pide la primera vez.
  - La app no lee notificaciones: el servicio `MediaListenerService` no tiene código y el puente (`ExternalMediaBridge.kt`) solo mira las sesiones de Brave y YouTube Music.
  - Si Brave no informa la duración, no se muestra la barra de progreso.
- No hay audio sin video, descarga, modo sin conexión para videos, ecualizador, transición ni velocidad para YouTube.
- Los anuncios de YouTube se muestran como en cualquier reproductor incrustado.
- Algunos videos no permiten reproducirse fuera de YouTube; se marcan y se saltan.
- Cuota de la API: 10 000 unidades diarias por proyecto. Cada página de listas o canciones cuesta 1; cada búsqueda, 100 (unas 100 búsquedas al día para todos los usuarios del proyecto).
- Mientras la app no esté verificada por Google, solo pueden entrar hasta 100 usuarios de prueba y el permiso vence cada 7 días.

### Configuración de Google Cloud
1. Crear un proyecto en [Google Cloud Console](https://console.cloud.google.com/).
2. Activar **YouTube Data API v3** (APIs y servicios → Biblioteca).
3. Configurar la **pantalla de consentimiento de OAuth**: tipo externo, nombre de la app y correo de soporte. En "Permisos" agregar `https://www.googleapis.com/auth/youtube.readonly`. En "Usuarios de prueba" agregar las cuentas que van a entrar.
4. Crear un **ID de cliente OAuth de tipo Android** con el nombre de paquete (`com.example.musicplayer`) y la huella SHA-1 de la llave que firma el APK:
   ```
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
   ```
   Para la versión de release, usar la SHA-1 de la llave de `android/key.properties`.
5. Crear un **ID de cliente OAuth de tipo Aplicación web**. No se usa su secreto: solo su ID, que Credential Manager pide como `serverClientId`.
6. Copiar `config/google.example.json` a `config/google.json` (está en `.gitignore`) y poner el ID del cliente web:
   ```json
   { "GOOGLE_SERVER_CLIENT_ID": "1234567890-abc.apps.googleusercontent.com" }
   ```
7. Ejecutar o compilar con ese archivo:
   ```
   flutter run --dart-define-from-file=config/google.json
   flutter build apk --release --dart-define-from-file=config/google.json
   ```

Sin este archivo la app compila igual, pero la pantalla de inicio de sesión avisa que la conexión con Google no está configurada. La música del dispositivo funciona sin cuenta.

Antes de publicar conviene cambiar el `applicationId` (`com.example.musicplayer`) por uno propio y registrar ese nombre de paquete en el cliente Android.

## Música del dispositivo

Se abre desde Biblioteca → "En este dispositivo", o desde la pantalla de inicio de sesión. Funciona igual que antes de la integración con YouTube.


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
| `http` / `image` | Letras, sugerencias, portadas y YouTube Data API |
| `google_sign_in` | Inicio de sesión con Google y permiso de YouTube |
| `youtube_player_iframe` | Reproductor oficial de YouTube (IFrame Player API) |

## Requisitos
- Flutter 3 con Dart 3.3 o superior.
- Teléfono o emulador con Android.

## Ejecutar
```
flutter pub get
flutter run --dart-define-from-file=config/google.json
```
(Sin `config/google.json` también corre, sin el inicio de sesión con Google.)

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
├── main.dart                     Arranque y pantalla inicial según la sesión
├── models/                       Canción local, listas, letras; MusicTrack, MusicPlaylist, MusicArtist, YouTubeUser
├── services/
│   ├── app_error.dart            Errores y sus mensajes en español
│   ├── app_services.dart         Instancias de los servicios de YouTube
│   ├── authentication/           Inicio de sesión con Google y tokens
│   ├── youtube_music/            Cliente de la Data API, conversión a modelos y sincronización
│   ├── storage/                  Caché por cuenta
│   ├── playback/                 Cola del reproductor de YouTube
│   └── …                         Biblioteca local, reproductor local, letras, etiquetas, Android Auto
├── screens/
│   ├── authentication/           Inicio de sesión
│   ├── youtube/                  Inicio, biblioteca, lista, canal, buscar y reproduciendo
│   └── …                         Pantallas de la música del dispositivo
├── utils/                        Tema (app_theme.dart), colores y formatos
└── widgets/                      Reproductor incrustado, filas, tarjetas, hojas y controles
test/                             Pruebas de modelos, servicios y pantallas (test/youtube: integración)
```

Archivos clave de YouTube:
- `lib/services/authentication/auth_service.dart` y `google_auth_gateway.dart`: sesión, permiso y tokens.
- `lib/services/youtube_music/youtube_data_client.dart`: llamadas HTTP, páginas y errores.
- `lib/services/youtube_music/youtube_music_service.dart`: respuestas de la API → modelos.
- `lib/services/youtube_music/library_sync_service.dart`: caché y sincronización.
- `lib/widgets/player/youtube_embedded_player.dart`: reproductor oficial incrustado.

Archivos clave de la música del dispositivo:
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
