# Informe técnico: integración con YouTube Music

Fases 1 (auditoría) y 2 (factibilidad de autenticación) de la especificación.
Fecha: 21 de diciembre de 2026. No se modificó código de producción.

## Resumen

- La app actual es un reproductor de **archivos locales**. Todo gira en torno a `Song.path` (ruta de archivo) y a `just_audio` + `audio_service` (segundo plano, notificación, Android Auto).
- Con un método de autenticación **soportado** no se puede leer la biblioteca personal de YouTube Music completa (álbumes, canciones y artistas guardados). Se activa la puerta de la sección 4.3: se detiene la implementación y se reporta.
- La API oficial (YouTube Data API v3) sí da acceso a una parte: listas propias, videos con "Me gusta", suscripciones y búsqueda. Es una alternativa que cumple las políticas, pero no es "la biblioteca de YouTube Music".
- Línea base de pruebas: `flutter test`, **125 pruebas, todas pasan**.

## 1. Auditoría del proyecto

### Estado actual

| Área | Contenido |
|---|---|
| Dependencias | `just_audio`, `audio_service`, `audio_session`, `audio_metadata_reader`, `file_picker`, `permission_handler`, `shared_preferences`, `path_provider`, `http`, `image` |
| Persistencia | Archivos JSON en el directorio de la app (`playlists.json`, `play_stats.json`, caché de biblioteca) con escritura atómica; `shared_preferences` para ajustes. No hay SQLite. |
| Navegación | `HomeShell` con `IndexedStack`: Inicio y Biblioteca, mini reproductor encima de la barra inferior; barra lateral en horizontal. |
| Idioma | La interfaz ya está en español. |
| Android | `applicationId = com.example.musicplayer`, `MainActivity` hereda de `AudioServiceActivity`, canal nativo para el ecualizador del sistema, servicio de Android Auto. |
| Acoplamiento | 27 archivos usan `Song`; 18 usan el `player` global; 15 dependen de `libraryIndex`/`LibraryService` (mapa ruta → canción). |

### Clasificación de componentes

**Se reutilizan sin cambios**
- `utils/`: `app_theme`, `theme_colors`, `layout`, `format`.
- Widgets de presentación: `frosted_bar`, `pressable`, `app_sheet`, `empty_state`, `grouped_list`, `list_rows`, `media_card`, `app_settings_sheet`.
- `ui_settings`, `animation_settings`, `animation_settings_screen`.

**Se adaptan**
- `home_shell`: agregar la pestaña "Buscar"; el mini reproductor solo informa y abre "Reproduciendo".
- `home_screen`, `library_screen`, `playlist_screen`, `album_screen`, `artist_screen`, `song_list_screen`: misma estética, datos remotos.
- `song_tile`, `album_card`, `playlist_cover`, `artwork`: hoy leen portadas desde los bytes del archivo; deben aceptar miniaturas por URL.
- `artwork_colors`: calcula colores desde bytes; sirve con la imagen descargada.
- `play_stats`, `playlist_store`, `home_picks`: hoy usan la ruta como clave; deben usar `videoId`/`playlistId`.
- `collections.dart`: agrupa álbumes y artistas a partir de canciones locales. Con datos remotos, los álbumes y artistas llegan ya armados.
- `online_lyrics`, `lyrics_screen`: la búsqueda por título y artista sigue sirviendo. La sincronía tendría que leer el tiempo del reproductor incrustado.

**Se reemplazan o quedan fuera para el contenido de YouTube**
- `player_controller` (`just_audio`, dos reproductores para transición suave, `audio_service`): no puede reproducir YouTube. Se necesita un controlador nuevo sobre el reproductor IFrame.
- `media_browser` (Android Auto), `system_audio_effects` + canal en `MainActivity` (ecualizador), `sound_screen` (velocidad, transición): incompatibles. La política prohíbe la reproducción en segundo plano y no hay sesión de audio propia.
- `player_screen`, `transport`, `now_playing_bars`: diseño de reproductor solo de audio con controles propios. La pantalla "Reproduciendo" debe mostrar el reproductor de YouTube visible y con sus controles.
- `library_service`, `library_index`, `tag_editor`, `cover_writer`, `metadata_search`, `edit_tags_screen`, `song_picker_screen`: exclusivos de archivos locales.

### Dependencias

| Acción | Paquete | Motivo |
|---|---|---|
| Agregar | `google_sign_in` | OAuth nativo de Android (Credential Manager + AuthorizationClient), sin secreto de cliente en la app |
| Agregar | `youtube_player_iframe` (o `webview_flutter` + IFrame API) | Reproductor oficial incrustado; hay que comparar ambos en la fase 5 |
| Evaluar | `flutter_secure_storage` | Con `google_sign_in` en Android, el sistema emite el token de acceso a pedido y no hace falta guardar un token de actualización. Solo se agrega si un flujo lo exige. |
| Evaluar | `sqflite` | La caché JSON por cuenta (como `playlist_store`) puede bastar para cientos de listas. Se decide al medir. |
| Quitar (si se elimina el modo local) | `just_audio`, `audio_service`, `audio_session`, `audio_metadata_reader`, `file_picker`, `permission_handler`, `image` | Solo sirven para archivos locales |

## 2. Factibilidad de autenticación

### 2.1 Google OAuth nativo + YouTube Data API v3 (oficial)

- Flujo: `google_sign_in` en Android con un cliente OAuth de tipo **Android** (nombre de paquete + SHA-1). No usa secreto de cliente.
- Alcance: `https://www.googleapis.com/auth/youtube.readonly`.
- Datos privados disponibles:
  - `playlists.list?mine=true`: listas **creadas** por el usuario.
  - `playlistItems.list`: canciones de esas listas, incluidas las privadas.
  - Lista de "Me gusta" del canal (`channels.list` → `contentDetails.relatedPlaylists.likes`). Mezcla videos y canciones, y falta confirmarlo en la prueba de concepto.
  - `subscriptions.list?mine=true`: canales suscritos. Es una aproximación a "Artistas", no la lista de artistas de YouTube Music.
  - `search.list`: búsqueda. Cuesta 100 unidades de cuota de las 10 000 diarias, unas 100 búsquedas al día por proyecto.
- **No disponible**: álbumes guardados, "canciones de la biblioteca", artistas de la biblioteca, listas de otros guardadas en la biblioteca. La Data API no tiene ningún recurso de YouTube Music.
- Configuración en Google Cloud: proyecto, YouTube Data API v3 activada, pantalla de consentimiento y cliente OAuth Android.
- Limitaciones de Google:
  - `youtube.readonly` es un alcance sensible. Sin la verificación de Google, la app queda en modo de prueba: hasta 100 usuarios de prueba agregados a mano, y la autorización vence a los 7 días.
  - El `applicationId` `com.example.musicplayer` se debe cambiar por uno propio antes de registrar el cliente.
- Renovación de tokens: la maneja Google Play Services; la app no guarda tokens.
- Cumple las políticas: sí.

### 2.2 ytmusicapi (no oficial)

- Usa la API interna de YouTube Music, que no está documentada. Requiere Python, así que en Flutter obliga a un backend (opción B) o a reescribirla en Dart.
- **OAuth**: usa el flujo para TV y dispositivos de entrada limitada, con un cliente propio (id + secreto, obligatorios desde noviembre de 2024).
  - El token sirve para la Data API oficial, pero hay reportes de que la API interna de YouTube Music lo rechaza con **HTTP 400**. Esos reportes vienen de noviembre de 2024 (issue #676/#682) y siguen hasta julio de 2026, "sin solución en la versión 1.12.1".
  - Las notas de las versiones 1.12.2 a 1.12.4 (la última es del 17 de noviembre) no mencionan ninguna corrección.
  - El mantenedor no se pronunció sobre OAuth después de enero de 2025.
  - No se probó aquí. Python 3.10 sí está instalado (lanzador `py`), pero faltan las credenciales de Google Cloud y el inicio de sesión del usuario. Tras elegir la vía oficial, la prueba dejó de ser necesaria.
  - Además, el flujo para TV está pensado para dispositivos sin teclado, no para un teléfono.
- **Autenticación por navegador** (la única que, según reportes de 2026, funciona):
  - El usuario copia las cabeceras `Cookie` y `Authorization` de una sesión iniciada en music.youtube.com.
  - Esas cookies equivalen a la sesión completa de la cuenta de Google. Pedirlas, guardarlas o enviarlas a un backend va contra la sección 3.4 de la especificación ("no pedir ni guardar credenciales") y contra las políticas de YouTube.
  - Según los reportes, la sesión puede vencer en horas si el navegador de origen sigue activo.
- Políticas de YouTube para desarrolladores: prohíben usar APIs no documentadas sin permiso (III.D.7), hacer scraping (III.E.6) y obtener datos de YouTube por otra vía que no sean los servicios de la API.
- Conclusión: **no es un método soportado** para una app que se distribuye.

### 2.3 Resultado de la puerta 4.3

| Pregunta | Respuesta |
|---|---|
| Flujo soportado | OAuth nativo de Android con la YouTube Data API v3 |
| Configuración de Google Cloud | Proyecto, API activada, pantalla de consentimiento, cliente Android con SHA-1; verificación para más de 100 usuarios |
| Datos privados accesibles | Listas propias y sus canciones, "Me gusta" (falta confirmarlo), suscripciones. Sin álbumes, canciones ni artistas de la biblioteca de YouTube Music. |
| Compatible con Android | Sí |
| Renovación segura de tokens | Sí, la hace el sistema |
| Cumple las políticas | Sí, la vía oficial. ytmusicapi, no. |
| Mecanismo adicional necesario | Para la biblioteca completa de YouTube Music, uno que no sea soportado (cookies). No se propone. |

**La biblioteca completa de YouTube Music no se puede obtener con un flujo soportado.** Según la especificación, aquí se detiene la implementación hasta que se decida el alcance.

## 3. Consecuencias de la reproducción incrustada

Esto vale para cualquier opción:

- Políticas del reproductor:
  - Debe medir al menos 200 × 200 px y mostrar sus controles completos (se recomienda 480 × 270 en 16:9).
  - No se puede tapar ni modificar.
  - No se puede separar el audio del video.
  - No se puede reproducir en segundo plano.
- Al salir de "Reproduciendo", el reproductor deja de verse y la reproducción tiene que pausarse. El mini reproductor solo puede mostrar qué sonaba y volver a la pantalla.
- Para el contenido de YouTube se pierden: segundo plano, notificación con controles, pantalla de bloqueo, Android Auto, ecualizador, transición suave, velocidad y temporizador con la pantalla apagada.
- Lo que sí se puede hacer: pasar al siguiente video cuando termina el actual (evento `ended` de la IFrame API) y mantener una cola propia.

## 4. Opciones

1. **Vía oficial (recomendada).** Data API v3 con OAuth nativo y sin backend.
   - Secciones: "Listas de reproducción" (propias), "Me gusta", "Suscripciones" y "Buscar".
   - Las secciones "Álbumes" y "Artistas" de YouTube Music no se muestran. Se documenta como limitación.
   - Cumple la especificación salvo los criterios 5, 7 y 8 en lo que la API no ofrece.
2. **ytmusicapi con cookies del navegador.** Da la biblioteca completa, pero:
   - Viola las reglas 3.4 y 13 de la especificación y las políticas de YouTube.
   - Requiere un backend en Python que guarde sesiones de Google.
   - Es frágil. No se recomienda.
3. **ytmusicapi con OAuth para TV.** Solo si una prueba con credenciales reales demuestra que funciona. Hoy está reportado como roto y sigue siendo una API no documentada.

Decisión pendiente aparte: conservar o no el modo de archivos locales, aislado (sección 9: "mantener aislada la funcionalidad incompatible"), junto al modo YouTube.

## 5. Decisión e implementación

- Decisión del usuario (21 de diciembre de 2026): **vía oficial**, YouTube Data API v3 con OAuth nativo y sin backend.
- El modo de archivos locales se conserva aislado en "En este dispositivo". Funciona igual que antes.
- Lo implementado, su configuración y sus limitaciones están en el README (sección "YouTube (cuenta de Google)").
- Pruebas: 201 en total (125 previas y 76 nuevas). Pasan todas.
- Pendiente de verificar en un teléfono, con un proyecto de Google Cloud configurado:
  - el inicio de sesión real;
  - el acceso a "Me gusta" (`relatedPlaylists.likes`);
  - la reproducción en el WebView.
