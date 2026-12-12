import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/screens/edit_tags_screen.dart';
import 'package:musicplayer/services/metadata_search.dart';

void main() {
  late Directory dir;
  late List<String> searches;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('edit_screen_test');
    searches = [];
  });
  tearDown(() => dir.deleteSync(recursive: true));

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
}
