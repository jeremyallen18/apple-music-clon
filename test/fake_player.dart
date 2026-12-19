import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/song.dart';
import 'package:musicplayer/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reproductor de mentira: guarda el estado en memoria y avisa a la interfaz
/// igual que el real, para comprobar que los botones lo cambian y se actualizan.
class FakePlayer extends PlayerController {
  static const songs = [
    Song(path: '/m/uno.mp3', title: 'Uno', artist: 'Ana', album: 'Sol'),
    Song(path: '/m/dos.mp3', title: 'Dos', artist: 'Ana', album: 'Sol'),
    Song(path: '/m/tres.mp3', title: 'Tres', artist: 'Ana', album: 'Sol'),
  ];

  final List<QueueEntry> _queue = [];
  int index = 0;
  bool playing = true;
  bool shuffleOn = false;
  LoopMode loopMode = LoopMode.off;

  void reset() {
    _queue
      ..clear()
      ..addAll([for (final s in songs) QueueEntry(s)]);
    index = 0;
    playing = true;
    shuffleOn = false;
    loopMode = LoopMode.off;
    duration.value = const Duration(minutes: 3);
    position.value = const Duration(seconds: 20);
    notifyListeners();
  }

  @override
  Song? get current => index < _queue.length ? _queue[index].song : null;
  @override
  bool get isPlaying => playing;
  @override
  bool get shuffle => shuffleOn;
  @override
  LoopMode get loop => loopMode;
  @override
  bool get hasNext => index < _queue.length - 1;
  @override
  bool get hasPrevious => index > 0;
  @override
  List<QueueEntry> get upNext => index < _queue.length ? _queue.sublist(index + 1) : const [];

  @override
  Future<void> togglePlay() async {
    playing = !playing;
    notifyListeners();
  }

  @override
  Future<void> skipToNext() async {
    if (hasNext) index++;
    notifyListeners();
  }

  @override
  Future<void> skipToPrevious() async {
    if (hasPrevious) index--;
    notifyListeners();
  }

  @override
  void toggleShuffle() {
    shuffleOn = !shuffleOn;
    notifyListeners();
  }

  @override
  void cycleLoop() {
    loopMode = LoopMode.values[(loopMode.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  @override
  void removeEntry(QueueEntry entry) {
    _queue.remove(entry);
    notifyListeners();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    nowPlaying.value = (path: current?.path, playing: playing);
  }
}

/// Simula los canales de audio y pone un [FakePlayer] como reproductor de la app.
/// Se llama una vez por archivo de pruebas, en `setUpAll`: el reproductor se crea
/// fuera de las pruebas para que sus flujos internos no queden en el tiempo simulado.
FakePlayer installFakePlayer() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in [
    'com.ryanheise.audio_session',
    'com.ryanheise.android_audio_manager',
    'com.ryanheise.just_audio.methods',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
  final fake = FakePlayer();
  player = fake;
  return fake;
}
