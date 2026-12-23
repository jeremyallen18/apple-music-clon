import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/services/playback/youtube_music_handoff.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('musicplayer/browser');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) reply) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  }

  setUp(calls.clear);
  tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  test('abre la canción con su lista en el navegador', () async {
    answer((_) => 'com.brave.browser');
    expect(await openInBrowser(track(vid(1)), playlistId: 'PL1'), isTrue);
    expect(calls.single.method, 'open');
    expect((calls.single.arguments as Map)['url'], 'https://music.youtube.com/watch?v=${vid(1)}&list=PL1');
  });

  test('detecta si Brave está instalado', () async {
    answer((call) => call.method == 'hasBrave');
    expect(await isBraveInstalled(), isTrue);
  });

  test('sin el canal nativo, Brave cuenta como no instalado', () async {
    expect(await isBraveInstalled(), isFalse);
  });
}
