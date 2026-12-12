import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicplayer/models/lyrics.dart';
import 'package:musicplayer/services/lyrics_translator.dart';
import 'package:musicplayer/widgets/karaoke_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Respuesta con la forma del traductor: [[["trad","orig"],...],...].
String googleReply(String translated) => jsonEncode([
      [
        for (final part in translated.split(RegExp(r'(?<=\n)')))
          [part, 'x', null, null, 1],
      ],
      null,
      'en',
    ]);

void main() {
  late Directory tmp;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('traducciones');
  });
  tearDown(() => tmp.delete(recursive: true));

  Future<LyricsTranslator> make(http.Client client) async {
    final t = LyricsTranslator(
      prefs: await SharedPreferences.getInstance(),
      client: client,
      cacheDir: () async => tmp,
    );
    await t.load();
    return t;
  }

  final lyrics = parseLyrics(
    '[00:01.00]Take my hand\n[00:05.00]\n[00:08.00]Take my hand\n[00:12.00]You are my car',
    source: 'prueba',
  )!;

  test('traduce cada línea distinta una vez y la reparte en orden', () async {
    final requests = <String>[];
    final client = MockClient((req) async {
      final q = req.bodyFields['q']!;
      requests.add(q);
      expect(req.url.queryParameters['tl'], 'es');
      expect(q, 'Take my hand\nYou are my car');
      return http.Response.bytes(utf8.encode(googleReply('Coge mi mano\nEres mi coche')), 200);
    });
    final translator = await make(client);

    final result = await translator.translate('/música/a.mp3', lyrics);
    expect(result, ['Toma mi mano', '', 'Toma mi mano', 'Eres mi carro']);
    expect(requests, hasLength(1));

    // La segunda vez sale de la memoria, y con otra instancia, del disco.
    expect(translator.cached('/música/a.mp3', lyrics), result);
    final other = await make(MockClient((_) async => fail('no debía ir a internet')));
    expect(await other.translate('/música/a.mp3', lyrics), result);
  });

  test('si el traductor junta renglones, traduce línea por línea', () async {
    final client = MockClient((req) async {
      final q = req.bodyFields['q']!;
      final reply = switch (q) {
        'Take my hand\nYou are my car' => 'Toma mi mano, eres mi carro', // Se perdió un renglón.
        'Take my hand' => 'Toma mi mano',
        _ => 'Eres mi carro',
      };
      return http.Response.bytes(utf8.encode(googleReply(reply)), 200);
    });
    final result = await (await make(client)).translate('/a.mp3', lyrics);
    expect(result, ['Toma mi mano', '', 'Toma mi mano', 'Eres mi carro']);
  });

  test('si Google pide verificación, usa MyMemory en español latino', () async {
    final hosts = <String>[];
    final client = MockClient((req) async {
      hosts.add(req.url.host);
      if (req.url.host.contains('google')) return http.Response('<html>Sorry...</html>', 200);
      expect(req.url.queryParameters['langpair'], 'autodetect|es-MX');
      final q = req.url.queryParameters['q']!;
      expect(q, 'Take my hand\nYou are my car');
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'responseData': {'translatedText': 'Toma mi mano\nEres mi auto &#39;nuevo&#39;'},
            'responseStatus': 200,
            'quotaFinished': false,
          })),
          200);
    });
    final translator = await make(client);
    expect(await translator.translate('/a.mp3', lyrics), ['Toma mi mano', '', 'Toma mi mano', "Eres mi auto 'nuevo'"]);
    expect(hosts, ['translate.googleapis.com', 'api.mymemory.translated.net']);
  });

  test('los errores llegan con un mensaje en español', () async {
    final busy = await make(MockClient((_) async => http.Response('', 429)));
    await expectLater(
      busy.translate('/a.mp3', lyrics),
      throwsA(isA<TranslationException>().having((e) => e.message, 'mensaje', contains('límite diario'))),
    );
    final offline = await make(MockClient((_) async => throw const SocketException('sin red')));
    await expectLater(
      offline.translate('/a.mp3', lyrics),
      throwsA(isA<TranslationException>().having((e) => e.message, 'mensaje', 'Sin conexión a internet.')),
    );
  });

  test('adapta palabras de España al español latino', () {
    expect(LyricsTranslator.adaptToLatam('¿Vosotros estáis bien? Coged el coche'),
        '¿Ustedes están bien? Coged el carro');
    expect(LyricsTranslator.adaptToLatam('Vale la pena'), 'Vale la pena');
    expect(LyricsTranslator.adaptToLatam('¡Vale!'), '¡Está bien!');
    expect(LyricsTranslator.adaptToLatam('Mi tío vino'), 'Mi tío vino');
    expect(LyricsTranslator.adaptToLatam('COGE MI MANO'), 'TOMA MI MANO');
    expect(LyricsTranslator.adaptToLatam('Estoy enfadada con vuestro móvil'), 'Estoy enojada con su celular');
  });

  test('el idioma elegido se guarda', () async {
    final t = await make(MockClient((_) async => http.Response('', 500)));
    expect(t.language, LyricsLanguage.original);
    t.setLanguage(LyricsLanguage.spanish);
    final reloaded = await make(MockClient((_) async => http.Response('', 500)));
    expect(reloaded.language, LyricsLanguage.spanish);
  });

  test('quien tenía la traducción activada pasa a ver ambas', () async {
    SharedPreferences.setMockInitialValues({'lyrics_show_translation': true});
    final t = await make(MockClient((_) async => http.Response('', 500)));
    expect(t.language, LyricsLanguage.both);
  });

  group('karaoke', () {
    test('se llena durante la línea sin estirarse en silencios largos', () {
      const s = Duration(seconds: 10);
      // Línea corta seguida de un silencio largo: termina por la estimación.
      final fill = KaraokeText.fillDuration('Hola', s, const Duration(seconds: 40));
      expect(fill, const Duration(milliseconds: 700 + 4 * 85));
      // Línea larga con poco tiempo: usa el 92 % del hueco.
      expect(KaraokeText.fillDuration('x' * 100, s, const Duration(seconds: 12)), const Duration(milliseconds: 1840));
      expect(KaraokeText.progressAt('Hola', s, null, const Duration(seconds: 9)), 0);
      expect(KaraokeText.progressAt('Hola', s, null, const Duration(seconds: 30)), 1);
      final mid = KaraokeText.progressAt('Hola', s, null, s + const Duration(milliseconds: 520));
      expect(mid, closeTo(0.5, 0.01));
    });

    testWidgets('avanza con el tiempo mientras suena y se detiene en pausa', (tester) async {
      final position = ValueNotifier(const Duration(seconds: 10));
      var playing = true;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: KaraokeText(
            text: 'Hola',
            style: const TextStyle(fontSize: 20),
            start: const Duration(seconds: 10),
            end: const Duration(seconds: 20),
            position: position,
            isPlaying: () => playing,
          ),
        ),
      ));
      double progress() {
        final paint = tester.widget<CustomPaint>(
            find.descendant(of: find.byType(KaraokeText), matching: find.byType(CustomPaint)));
        return ((paint.painter as dynamic).progress as ValueNotifier<double>).value;
      }

      expect(progress(), 0);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 520));
      expect(progress(), closeTo(0.5, 0.05));

      playing = false;
      await tester.pump(const Duration(milliseconds: 16));
      final paused = progress();
      await tester.pump(const Duration(milliseconds: 500));
      expect(progress(), paused);

      // Al llegar una posición nueva, salta a ella.
      position.value = const Duration(seconds: 15);
      await tester.pump();
      expect(progress(), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
