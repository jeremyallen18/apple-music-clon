import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lo que suena en otra app (Brave con music.youtube.com, o YouTube Music).
@immutable
class ExternalSession {
  const ExternalSession({
    required this.packageName,
    required this.appName,
    this.title,
    this.artist,
    this.duration,
    this.position = Duration.zero,
    this.speed = 1,
    this.playing = false,
    this.canNext = true,
    this.canPrevious = true,
    this.canSeek = true,
    this.artwork,
    required this.receivedAt,
  });

  final String packageName;
  final String appName;
  final String? title;
  final String? artist;

  /// Null si la app no la informa.
  final Duration? duration;

  /// Posición al momento de [receivedAt].
  final Duration position;
  final double speed;
  final bool playing;
  final bool canNext;
  final bool canPrevious;
  final bool canSeek;
  final Uint8List? artwork;
  final DateTime receivedAt;

  /// Posición estimada en [now]: la app solo avisa al cambiar de estado.
  Duration positionAt(DateTime now) {
    if (!playing) return position;
    final elapsed = now.difference(receivedAt).inMilliseconds * speed;
    final estimate = position + Duration(milliseconds: elapsed.round());
    final d = duration;
    return d != null && estimate > d ? d : estimate;
  }

  ExternalSession copyWith({bool? playing, Duration? position, DateTime? receivedAt}) => ExternalSession(
        packageName: packageName,
        appName: appName,
        title: title,
        artist: artist,
        duration: duration,
        position: position ?? this.position,
        speed: speed,
        playing: playing ?? this.playing,
        canNext: canNext,
        canPrevious: canPrevious,
        canSeek: canSeek,
        artwork: artwork,
        receivedAt: receivedAt ?? this.receivedAt,
      );

  /// Desde el mapa que envía la parte nativa. Null si no sirve.
  static ExternalSession? fromMap(Map<Object?, Object?> map, DateTime now) {
    final pkg = map['package'];
    if (pkg is! String) return null;
    final durationMs = (map['durationMs'] as num?)?.toInt() ?? 0;
    return ExternalSession(
      packageName: pkg,
      appName: map['app'] as String? ?? pkg,
      title: _text(map['title']),
      artist: _text(map['artist']),
      duration: durationMs > 0 ? Duration(milliseconds: durationMs) : null,
      position: Duration(milliseconds: (map['positionMs'] as num?)?.toInt() ?? 0),
      speed: (map['speed'] as num?)?.toDouble() ?? 1,
      playing: map['playing'] == true,
      canNext: map['canNext'] != false,
      canPrevious: map['canPrevious'] != false,
      canSeek: map['canSeek'] != false,
      artwork: map['artwork'] as Uint8List?,
      receivedAt: now,
    );
  }

  static String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;
}

/// Controla desde la app lo que suena en Brave o en YouTube Music, con la
/// sesión multimedia de Android (la de la notificación y la pantalla de
/// bloqueo). Android lo permite solo con "acceso a notificaciones", que el
/// usuario activa en Ajustes; la app no lee notificaciones.
class ExternalPlayback extends ChangeNotifier with WidgetsBindingObserver {
  ExternalPlayback({
    MethodChannel methods = const MethodChannel('musicplayer/external_media'),
    EventChannel events = const EventChannel('musicplayer/external_media/events'),
    DateTime Function()? clock,
  })  : _methods = methods,
        _events = events,
        _clock = clock ?? DateTime.now;

  final MethodChannel _methods;
  final EventChannel _events;
  final DateTime Function() _clock;
  StreamSubscription<Object?>? _subscription;
  bool _started = false;

  /// Si el usuario dio el permiso que Android exige para controlar otras apps.
  bool get hasAccess => _hasAccess;
  bool _hasAccess = false;

  /// Lo que suena en Brave o YouTube Music; null si nada.
  ExternalSession? get session => _session;
  ExternalSession? _session;

  /// App a la que se pasó la última canción ("Brave", "YouTube Music"), para
  /// ofrecer el permiso mientras no lo haya. Null si no se pasó ninguna.
  String? get handedOffTo => _handedOffTo;
  String? _handedOffTo;

  /// Empieza a escuchar. Al volver a la app (por ejemplo, desde Ajustes) se
  /// vuelve a revisar el permiso.
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  void _listen() {
    _subscription?.cancel();
    _subscription = _events.receiveBroadcastStream().listen(_onEvent, onError: (Object e) {
      debugPrint('Reproducción externa no disponible: ${e.runtimeType}');
    });
  }

  @visibleForTesting
  void onEventForTest(Object? event) => _onEvent(event);

  void _onEvent(Object? event) {
    if (event is! Map) return;
    _hasAccess = event['access'] == true;
    final raw = event['session'];
    _session = raw is Map ? ExternalSession.fromMap(raw.cast<Object?, Object?>(), _clock()) : null;
    if (_session != null) _handedOffTo = null;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _started) _listen();
  }

  /// Se pasó la canción a [appName]: si falta el permiso, se ofrece.
  void handedOff(String appName) {
    _handedOffTo = appName;
    notifyListeners();
  }

  void dismissHandOff() {
    _handedOffTo = null;
    notifyListeners();
  }

  Future<bool> openAccessSettings() => _call('openAccessSettings');

  /// Vuelve a la app donde suena (Brave o YouTube Music).
  Future<bool> openApp() => _call('openApp', {'package': _session?.packageName});

  Future<void> togglePlay() => (_session?.playing ?? false) ? pause() : play();

  Future<void> play() => _command('play', playing: true);

  Future<void> pause() => _command('pause', playing: false);

  /// Para que no suenen dos cosas a la vez al empezar un video en la app.
  void pauseIfPlaying() {
    if (_session?.playing ?? false) unawaited(pause());
  }

  Future<void> next() => _command('next');

  Future<void> previous() => _command('previous');

  Future<void> seekTo(Duration position) async {
    final s = _session;
    if (s == null || !s.canSeek) return;
    _session = s.copyWith(position: position, receivedAt: _clock());
    notifyListeners();
    await _call('seekTo', {'ms': position.inMilliseconds});
  }

  /// Muestra el cambio de inmediato; la app externa lo confirma después.
  Future<void> _command(String method, {bool? playing}) async {
    final s = _session;
    if (s == null) return;
    if (playing != null) {
      final now = _clock();
      _session = s.copyWith(playing: playing, position: s.positionAt(now), receivedAt: now);
      notifyListeners();
    }
    await _call(method);
  }

  Future<bool> _call(String method, [Map<String, Object?>? args]) async {
    try {
      return await _methods.invokeMethod<bool>(method, args) ?? false;
    } catch (e) {
      debugPrint('Reproducción externa: $method falló (${e.runtimeType})');
      return false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
