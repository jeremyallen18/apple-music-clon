import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/screens/edit_tags_screen.dart';
import 'package:musicplayer/services/library_index.dart';
import 'package:musicplayer/services/library_service.dart';
import 'package:musicplayer/services/metadata_search.dart';
import 'package:musicplayer/widgets/artwork.dart';

import 'audio_fixtures.dart';
import 'fake_player.dart';

/// Selector de archivos simulado: devuelve siempre [photo] (null = cancelado) o lanza [error].
class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.photo, {this.error});

  final PlatformFile? photo;
  final Object? error;
  final types = <FileType>[];

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    types.add(type);
    if (error != null) throw error!;
    return photo;
  }
}

/// Foto de la galería tal como la entrega el selector de Android.
final class _GalleryPhoto extends PlatformFile {
  _GalleryPhoto(this.bytes);

  final Uint8List bytes;

  @override
  String get name => 'IMG_20261212_101500.jpg';

  @override
  Uri get uri => Uri.parse('content://media/picker/0/com.android.providers.media.photopicker/media/1000');

  @override
  get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

void main() {
  late Directory dir;
  late Directory tmp;
  late List<String> searches;

  setUpAll(() {
    installFakePlayer(); // Guardar avisa al reproductor.
    // Carpeta temporal de la app, donde se preparan las copias antes de guardar.
    tmp = Directory.systemTemp.createTempSync('edit_screen_tmp');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edit_screen_test');
    searches = [];
  });
  tearDown(() {
    libraryIndex.value = const {};
    dir.deleteSync(recursive: true);
  });

  MetadataSearch fakeSearch() => MetadataSearch(
        coverDir: () async => dir,
        client: MockClient((r) async {
          if (r.url.host == 'itunes.apple.com') {
            searches.add(r.url.queryParameters['term']!);
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'trackName': 'Clocks (Remastered 2023)',
                    'artistName': 'Coldplay',
                    'collectionName': 'A Rush of Blood to the Head',
                    'releaseDate': '2002-08-26T07:00:00Z',
                    'trackNumber': 5,
                    'primaryGenreName': 'Alternativa',
                    'artworkUrl100': 'https://img.example/a/100x100bb.jpg',
                  },
                ],
              }),
              200,
            );
          }
          if (r.url.host == 'img.example') {
            return http.Response.bytes(img.encodePng(img.Image(width: 1400, height: 1400)), 200);
          }
          return http.Response('', 503); // MusicBrainz no disponible.
        }),
      );

  String field(WidgetTester tester, String label) =>
      tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;

  /// Vista previa de una portada elegida y aún sin guardar.
  final newCover = find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage && w.width == 116);

  /// Usa [picker] como selector de archivos solo durante la prueba.
  void usePicker(_FakePicker picker) {
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = previous);
  }

  /// MP3 de verdad, con letra y portada, que queda en la biblioteca.
  Song track(String title, {String album = 'A Rush of Blood to the Head'}) {
    final file = File('${dir.path}/$title.mp3')
      ..writeAsBytesSync([
        ...id3Tag(3, [
          id3Frame(3, 'TIT2', id3Text(title)),
          id3Frame(3, 'TPE1', id3Text('Coldplay')),
          id3Frame(3, 'TALB', id3Text(album)),
          id3Frame(3, 'USLT', id3LangText(lyrics)),
          id3Frame(3, 'APIC', id3Picture(fakeJpeg(1))),
        ]),
        ...silentMp3(),
      ]);
    final stat = file.statSync();
    final song = LibraryService.readSong(file, stat.modified.millisecondsSinceEpoch, stat.size);
    libraryIndex.value = {...libraryIndex.value, song.path: song};
    return song;
  }

  AudioMetadata tags(Song song) => readMetadata(File(song.path), getImage: true);

  /// Abre la pantalla sobre otra, como en la app: al guardar se cierra sola.
  Future<void> openOver(WidgetTester tester, Song song) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => EditTagsScreen(song: song, search: fakeSearch())),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // Transición.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }

  /// Elige una foto de la galería y espera a que se prepare.
  Future<void> pickPhoto(WidgetTester tester) async {
    usePicker(_FakePicker(_GalleryPhoto(img.encodeJpg(img.Image(width: 1200, height: 800)))));
    await tester.tap(find.text('Cambiar portada'));
    for (var i = 0; i < 100 && newCover.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(newCover, findsOneWidget);
  }

  /// Toca "Guardar" y espera a que la pantalla se cierre (los archivos se escriben en otros isolates).
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Guardar'));
    for (var i = 0; i < 300 && find.byType(EditTagsScreen).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(EditTagsScreen), findsNothing);
  }

  /// Deja que se cierre el aviso y se vacíen los temporizadores de las portadas.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('aplicar una sugerencia cambia todo menos el título', (tester) async {
    const song = Song(path: '/m/clocks.mp3', title: 'Clocks', artist: kUnknownArtist, album: kUnknownAlbum);
    await tester.pumpWidget(MaterialApp(home: EditTagsScreen(song: song, search: fakeSearch())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(searches, ['Clocks']); // Búsqueda automática al abrir.

    await tester.ensureVisible(find.text('Clocks (Remastered 2023)'));
    await tester.pump();
    await tester.tap(find.text('Clocks (Remastered 2023)'));
    // La portada se descarga y se prepara en otro isolate: se alterna tiempo real y pump.
    for (var i = 0; i < 100 && find.byIcon(Icons.check_circle_rounded).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    expect(field(tester, 'Título'), 'Clocks');
    expect(field(tester, 'Artista'), 'Coldplay');
    expect(field(tester, 'Álbum'), 'A Rush of Blood to the Head');
    expect(field(tester, 'Año'), '2002');
    expect(field(tester, 'N.º de pista'), '5');
    expect(field(tester, 'Género'), 'Alternativa');
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    // Lo que puso la sugerencia no pide actualizar.
    expect(find.text('Cambiaste los datos del formulario.'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1)); // Vacía temporizadores de las portadas.
  });

  testWidgets('al editar el formulario ofrece actualizar y busca con los datos nuevos', (tester) async {
    const song = Song(path: '/m/x.mp3', title: 'Clocks', artist: kUnknownArtist, album: kUnknownAlbum);
    await tester.pumpWidget(MaterialApp(home: EditTagsScreen(song: song, search: fakeSearch())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    await tester.enterText(find.widgetWithText(TextField, 'Artista'), 'Coldplay');
    await tester.pump();
    expect(find.text('Cambiaste los datos del formulario.'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(TextButton, 'Actualizar'));
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Actualizar'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(searches, ['Clocks', 'Coldplay Clocks']);
    expect(find.text('Cambiaste los datos del formulario.'), findsNothing);

    // El botón de refrescar del encabezado también busca con el formulario.
    await tester.ensureVisible(find.byTooltip('Actualizar con los datos del formulario'));
    await tester.pump();
    await tester.tap(find.byTooltip('Actualizar con los datos del formulario'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(searches.last, 'Coldplay Clocks');
  });

  testWidgets('una foto de la galería se recorta y queda como portada nueva', (tester) async {
    // Foto de cámara apaisada: se debe recortar al centro en un cuadrado.
    final photo = img.Image(width: 1200, height: 800)..clear(img.ColorRgb8(200, 40, 40));
    final picker = _FakePicker(_GalleryPhoto(img.encodeJpg(photo)));
    usePicker(picker);

    const song = Song(path: '/m/x.mp3', title: 'Clocks', artist: kUnknownArtist, album: kUnknownAlbum);
    libraryIndex.value = {
      song.path: song,
      '/m/y.mp3': const Song(path: '/m/y.mp3', title: 'Yellow', artist: kUnknownArtist, album: kUnknownAlbum),
    };
    await tester.pumpWidget(MaterialApp(home: EditTagsScreen(song: song, search: fakeSearch())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    expect(newCover, findsNothing);
    await tester.tap(find.text('Cambiar portada'));
    // La foto se prepara en otro isolate: se alterna tiempo real y pump.
    for (var i = 0; i < 100 && newCover.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    expect(picker.types, [FileType.image]);
    expect(newCover, findsOneWidget);
    final saved = img.decodeImage((tester.widget<Image>(newCover).image as MemoryImage).bytes)!;
    expect([saved.width, saved.height], [800, 800]);
    // "Álbum desconocido" junta sencillos sueltos: no se ofrece aplicarla a todos.
    expect(find.text('Aplicar a todo el álbum'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1)); // Vacía temporizadores de las portadas.
  });

  testWidgets('si la foto no se puede abrir, avisa y la portada queda igual', (tester) async {
    const song = Song(path: '/m/x.mp3', title: 'Clocks', artist: kUnknownArtist, album: kUnknownAlbum);
    await tester.pumpWidget(MaterialApp(home: EditTagsScreen(song: song, search: fakeSearch())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    Future<void> pick(_FakePicker picker, String message) async {
      usePicker(picker);
      await tester.tap(find.text('Cambiar portada'));
      for (var i = 0; i < 50 && find.text(message).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      expect(find.text(message), findsOneWidget);
      expect(newCover, findsNothing);
    }

    // Un archivo que no es una imagen, o un formato que no se sabe leer.
    await pick(
      _FakePicker(_GalleryPhoto(Uint8List.fromList(utf8.encode('no soy una foto')))),
      'No se pudo leer esa imagen. Prueba con una foto JPG o PNG.',
    );
    // El selector falla (por ejemplo, porque ya había uno abierto).
    await pick(_FakePicker(null, error: PlatformException(code: 'already_active')), 'No se pudo abrir esa imagen.');
    await tester.pump(const Duration(seconds: 3)); // Se cierra el aviso.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('en un WAV no se ofrece cambiar la portada, tampoco desde una sugerencia', (tester) async {
    final picker = _FakePicker(_GalleryPhoto(img.encodeJpg(img.Image(width: 10, height: 10))));
    usePicker(picker);
    // Basta la cabecera: el formato se decide por el contenido, no por la extensión.
    final wav = File('${dir.path}/pista.mp3')..writeAsBytesSync([...'RIFF'.codeUnits, 4, 0, 0, 0, ...'WAVE'.codeUnits]);
    final song = Song(path: wav.path, title: 'Clocks', artist: kUnknownArtist, album: kUnknownAlbum);
    await tester.pumpWidget(MaterialApp(home: EditTagsScreen(song: song, search: fakeSearch())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    expect(find.text('Los archivos WAV no guardan portada.'), findsOneWidget);
    expect(find.text('Quitar'), findsNothing);
    final button = find.ancestor(of: find.text('Cambiar portada'), matching: find.bySubtype<ButtonStyleButton>());
    expect(tester.widget<ButtonStyleButton>(button).enabled, isFalse);
    await tester.tap(find.byType(Artwork));
    await tester.pump();
    expect(picker.types, isEmpty);

    // Una sugerencia con portada llena los datos, pero no cambia la portada.
    await tester.ensureVisible(find.text('Clocks (Remastered 2023)'));
    await tester.pump();
    await tester.tap(find.text('Clocks (Remastered 2023)'));
    for (var i = 0; i < 100 && find.byIcon(Icons.check_circle_rounded).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(field(tester, 'Artista'), 'Coldplay');
    expect(newCover, findsNothing);
    await tester.pump(const Duration(milliseconds: 1)); // Vacía temporizadores de las portadas.
  });

  testWidgets('la portada nueva se aplica a todo el álbum y las demás canciones conservan su letra', (tester) async {
    final clocks = track('Clocks');
    final others = [track('Politik'), track('Daylight')];
    final single = track('Yellow', album: 'Parachutes');
    final singleBytes = File(single.path).readAsBytesSync();
    // Un WAV del mismo álbum no guarda portada: se deja fuera y se dice.
    final wav = Song(path: '${dir.path}/Demo.wav', title: 'Demo', artist: 'Coldplay', album: clocks.album);
    libraryIndex.value = {...libraryIndex.value, wav.path: wav};

    await openOver(tester, clocks);
    expect(find.text('Aplicar a todo el álbum'), findsNothing); // Aún no cambió la portada.
    await pickPhoto(tester);
    expect(find.text('Aplicar a todo el álbum'), findsOneWidget);
    expect(
      find.text('Las otras 2 canciones del álbum también tendrán esta portada. 1 canción no admite portada.'),
      findsOneWidget,
    );

    await save(tester);
    expect(find.text('Portada aplicada a todo el álbum'), findsOneWidget);
    final cover = tags(clocks).pictures.single.bytes;
    for (final s in others) {
      final meta = tags(s);
      expect(meta.pictures.single.bytes, cover);
      expect(meta.lyrics, lyrics); // Solo cambió la imagen.
      expect(libraryIndex.value[s.path], isNot(same(s))); // La biblioteca tiene los datos nuevos.
    }
    expect(File(single.path).readAsBytesSync(), singleBytes); // Otro álbum: intacto.
    expect(tmp.listSync(), isEmpty); // No quedan copias temporales.
    await settle(tester);
  });

  testWidgets('con el interruptor apagado, quitar la portada solo cambia esta canción', (tester) async {
    final clocks = track('Clocks');
    final politik = track('Politik');
    final politikBytes = File(politik.path).readAsBytesSync();

    await openOver(tester, clocks);
    await tester.tap(find.text('Quitar'));
    await tester.pump();
    expect(find.text('La otra canción del álbum también quedará sin portada.'), findsOneWidget);
    await tester.tap(find.text('Aplicar a todo el álbum'));
    await tester.pump();
    expect(find.text('Solo cambia esta canción.'), findsOneWidget);

    await save(tester);
    expect(find.text('Datos guardados'), findsOneWidget);
    expect(tags(clocks).pictures, isEmpty);
    expect(File(politik.path).readAsBytesSync(), politikBytes);
    await settle(tester);
  });

  testWidgets('si una canción del álbum no se puede cambiar, queda intacta y se avisa', (tester) async {
    final clocks = track('Clocks');
    final politik = track('Politik');
    // Un M4A sin etiquetas donde poner la portada.
    final broken = File('${dir.path}/Daylight.m4a')..writeAsBytesSync(m4aFile(moovFirst: true, withTags: false));
    final brokenBytes = broken.readAsBytesSync();
    final brokenSong = Song(path: broken.path, title: 'Daylight', artist: 'Coldplay', album: clocks.album);
    libraryIndex.value = {...libraryIndex.value, broken.path: brokenSong};

    await openOver(tester, clocks);
    await tester.tap(find.text('Quitar'));
    await tester.pump();
    expect(find.text('Las otras 2 canciones del álbum también quedarán sin portada.'), findsOneWidget);

    await save(tester);
    expect(find.text('Datos guardados. 1 canción del álbum no se pudo cambiar.'), findsOneWidget);
    expect(tags(clocks).pictures, isEmpty);
    expect(tags(politik).pictures, isEmpty);
    expect(tags(politik).lyrics, lyrics);
    expect(broken.readAsBytesSync(), brokenBytes);
    expect(libraryIndex.value[broken.path], same(brokenSong));
    expect(tmp.listSync(), isEmpty);
    await settle(tester);
  });
}
