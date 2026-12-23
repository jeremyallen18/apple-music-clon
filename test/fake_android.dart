import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android de mentira para probar la reproducción en segundo plano, sin teléfono.
///
/// Imita las dos piezas nativas de las que depende que la música se oiga:
/// - los reproductores de just_audio (`AudioPlayer.java`), por sus canales;
/// - el servicio de audio_service (`AudioService.java`): entra en primer plano
///   cuando la app avisa que suena y sale cuando avisa una pausa. Con la app en
///   segundo plano, Android 12+ no lo deja volver a entrar.
///
/// El tiempo es el real, así que las canciones duran menos de medio segundo.
class FakeAndroid {
  /// La app guarda sus archivos en [files].
  FakeAndroid(Directory files) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('com.ryanheise.just_audio.methods'), (call) async {
      if (call.method == 'init') {
        final id = (call.arguments as Map)['id'] as String;
        _decks[id] = FakeDeck(this, id);
      } else if (call.method == 'disposePlayer') {
        _decks.remove((call.arguments as Map)['id'])?.release();
      }
      return <dynamic, dynamic>{};
    });
    for (final name in ['com.ryanheise.audio_session', 'com.ryanheise.android_audio_manager']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => files.path,
    );
    SharedPreferences.setMockInitialValues({});
  }

  final Map<String, FakeDeck> _decks = {};
  StreamSubscription<PlaybackState>? _states;

  /// Cuánto dura cada archivo y cuánto tarda en abrirse.
  Duration songLength = const Duration(milliseconds: 350);
  Duration loadTime = const Duration(milliseconds: 30);

  /// Archivos dañados o borrados: no se pueden abrir.
  final broken = <String>{};

  /// La app está en pantalla. Con la pantalla apagada (o en otra app), no.
  bool visible = true;

  /// El servicio está en primer plano, con el wake lock.
  bool foreground = false;

  /// Veces que el servicio salió de primer plano, y veces que Android no lo
  /// dejó volver a entrar (ForegroundServiceStartNotAllowedException).
  int exits = 0;
  int denied = 0;

  PlaybackState _last = PlaybackState();

  /// Conecta el servicio con [handler], igual que `AudioService.init`.
  void attach(AudioHandler handler) => _states = handler.playbackState.listen(_setState);

  // AudioService.setState: solo cuentan los cambios de "playing". Si Android
  // niega la entrada, el servicio ya quedó como "sonando" y no lo reintenta.
  void _setState(PlaybackState s) {
    final old = _last;
    _last = s;
    if (!old.playing && s.playing) {
      if (visible) {
        foreground = true;
      } else {
        denied++;
      }
    }
    final stopped = old.processingState != AudioProcessingState.idle && s.processingState == AudioProcessingState.idle;
    if (stopped || (old.playing && !s.playing)) {
      if (foreground) exits++;
      foreground = false;
    }
  }

  /// Los archivos que están sonando de verdad, aunque no se oigan.
  List<String> get playing => [
        for (final d in _decks.values)
          if (d.sounding) d.path!,
      ];

  /// Lo que se oye. Android 17 puede silenciar a una app que no se ve y no tiene
  /// el servicio en primer plano; aquí se silencia siempre.
  List<String> get audible => [
        for (final d in _decks.values)
          if (d.sounding && d.volume > 0.5 && (visible || foreground)) d.path!,
      ];

  Future<void> dispose() async {
    await _states?.cancel();
    for (final d in _decks.values) {
      d.release();
    }
    _decks.clear();
  }
}

/// Un reproductor nativo de just_audio.
class FakeDeck {
  FakeDeck(this._android, String id) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(MethodChannel('com.ryanheise.just_audio.methods.$id'), _onCall);
    messenger.setMockStreamHandler(
      EventChannel('com.ryanheise.just_audio.events.$id'),
      MockStreamHandler.inline(
        onListen: (_, events) {
          _events = events;
        },
        onCancel: (_) {
          _events = null;
        },
      ),
    );
    messenger.setMockStreamHandler(
      EventChannel('com.ryanheise.just_audio.data.$id'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
  }

  // Los estados, en el orden de ProcessingState.
  static const _idle = 0, _loading = 1, _ready = 3, _completed = 4;

  final FakeAndroid _android;
  MockStreamHandlerEventSink? _events;

  int _state = _idle;
  bool _playWhenReady = false;
  Duration _position = Duration.zero;
  DateTime _since = DateTime.now();
  double volume = 1;
  String? path;

  Timer? _timer;
  Completer<Object?>? _loadResult;
  Completer<Object?>? _playResult;

  bool get sounding => _state == _ready && _playWhenReady;

  Future<Object?> _onCall(MethodCall call) async {
    final args = call.arguments as Map;
    switch (call.method) {
      case 'load':
        return _load(args);
      case 'play':
        return _play();
      case 'pause':
        _freezePosition();
        _playWhenReady = false;
        _schedule();
        _send();
        _finishPlay();
      case 'seek':
        if (_state == _idle || _state == _loading) break; // Igual que el real: ignora el salto.
        _position = Duration(microseconds: args['position'] as int? ?? 0);
        _since = DateTime.now();
        _state = _ready;
        _schedule();
        _send();
      case 'setVolume':
        volume = args['volume'] as double;
    }
    return <dynamic, dynamic>{};
  }

  Future<Object?> _load(Map<dynamic, dynamic> args) {
    final source = ((args['audioSource'] as Map)['children'] as List).single as Map;
    path = Uri.decodeFull(Uri.parse(source['uri'] as String).path);
    // Otra carga a medias se cancela con el código 10000000.
    _loadResult?.completeError(PlatformException(code: '10000000', message: 'Connection aborted'));
    final result = _loadResult = Completer<Object?>();
    _state = _loading;
    _position = Duration(microseconds: args['initialPosition'] as int? ?? 0);
    _timer?.cancel();
    _send();
    _timer = Timer(_android.loadTime, () {
      _loadResult = null;
      if (_android.broken.contains(path)) {
        _state = _idle;
        _send();
        result.completeError(PlatformException(code: '0', message: 'Source error'));
        return;
      }
      _state = _ready;
      _since = DateTime.now();
      _schedule();
      _send();
      result.complete({'duration': _android.songLength.inMicroseconds});
    });
    return result.future;
  }

  Future<Object?> _play() {
    if (_playWhenReady) return Future.value(<dynamic, dynamic>{});
    _finishPlay();
    _playWhenReady = true;
    _since = DateTime.now();
    _schedule();
    return (_playResult = Completer<Object?>()).future;
  }

  void _finishPlay() {
    _playResult?.complete(<dynamic, dynamic>{});
    _playResult = null;
  }

  void _freezePosition() {
    if (sounding) _position += DateTime.now().difference(_since);
    _since = DateTime.now();
  }

  /// Programa el final de la canción si está sonando.
  void _schedule() {
    if (_state != _ready) return;
    _timer?.cancel();
    if (!sounding) return;
    _timer = Timer(_android.songLength - _position, () {
      _position = _android.songLength;
      _state = _completed;
      _send();
      _finishPlay();
    });
  }

  void _send() => _events?.success({
        'processingState': _state,
        'updatePosition': _position.inMicroseconds,
        'updateTime': DateTime.now().millisecondsSinceEpoch,
        'bufferedPosition': _position.inMicroseconds,
        'duration': _state == _idle || _state == _loading ? null : _android.songLength.inMicroseconds,
        'currentIndex': 0,
        'androidAudioSessionId': 7,
        if (_state == _idle) ...{'errorCode': 0, 'errorMessage': 'Source error'},
      });

  void release() {
    _timer?.cancel();
    _state = _idle;
    _playWhenReady = false;
    _events = null;
    _finishPlay();
  }
}
