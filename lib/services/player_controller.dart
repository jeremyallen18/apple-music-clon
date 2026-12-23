import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart' hide LoopMode;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import 'library_index.dart';
import 'library_service.dart';
import 'media_browser.dart';
import 'play_stats.dart';
import 'system_audio_effects.dart';
import 'tag_editor.dart';

enum LoopMode { off, all, one }

/// Inicia el servicio de audio de Android y crea el controlador global.
Future<void> initPlayer() async {
  player = await AudioService.init(
    builder: PlayerController.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.musicplayer.playback',
      androidNotificationChannelName: 'Reproducción',
      androidNotificationIcon: 'drawable/ic_stat_music',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      // Android Auto: mostrar las carpetas de la biblioteca como lista.
      androidBrowsableRootExtras: {
        'android.media.browse.CONTENT_STYLE_SUPPORTED': true,
        'android.media.browse.CONTENT_STYLE_BROWSABLE_HINT': 1,
        'android.media.browse.CONTENT_STYLE_PLAYABLE_HINT': 1,
      },
    ),
  );
}

/// Instancia única para toda la app. Se asigna en [initPlayer].
late final PlayerController player;

/// Una canción dentro de la cola. El [id] distingue dos entradas de la misma canción.
class QueueEntry {
  QueueEntry(this.song) : id = _nextId++;

  static int _nextId = 0;
  final int id;

  /// Cambia si se editan los datos de la canción mientras está en la cola.
  Song song;
}

/// Uno de los dos reproductores internos. Con transición suave, uno se apaga
/// mientras el otro empieza la canción siguiente.
class _Deck {
  _Deck()
      : player = AudioPlayer(
          // Foco de audio, llamadas y audífonos los maneja el controlador.
          handleInterruptions: false,
          handleAudioSessionActivation: false,
        );

  final AudioPlayer player;

  /// Volumen de la transición (0 a 1).
  double fade = 1;

  /// Sesión de audio de Android registrada ante los efectos del sistema.
  int? session;

  void setSession(int? value) {
    if (value == session) return;
    final old = session;
    session = value;
    if (old != null) SystemAudioEffects.closeSession(old);
    if (value != null) SystemAudioEffects.openSession(value);
  }
}

/// Estado de reproducción: cola editable, aleatorio, repetición y sesión guardada.
///
/// Es a la vez el [AudioHandler] de audio_service, así que la notificación,
/// la pantalla de bloqueo, Android Auto y los botones de audífonos llaman a
/// estos métodos, y la interfaz lo escucha como [ChangeNotifier].
class PlayerController extends BaseAudioHandler with ChangeNotifier {
  PlayerController() {
    for (final deck in _decks) {
      final p = deck.player;
      // Solo cuenta lo que dice el reproductor activo.
      p.playerStateStream.listen((s) {
        if (identical(deck, _deck)) _onPlayerState(s);
      }, onError: _ignore);
      p.durationStream.listen((d) {
        if (identical(deck, _deck) && d != null) _onDuration(d);
      }, onError: _ignore);
      p.positionStream.listen((pos) {
        if (identical(deck, _deck)) _onPosition(pos);
      }, onError: _ignore);
      // Cada sesión de audio se registra para que el teléfono le aplique sus
      // efectos de sonido (ecualizador del sistema, SoundAlive en Samsung).
      p.androidAudioSessionIdStream.distinct().listen(deck.setSession, onError: _ignore);
    }
    // Guarda el minuto exacto cuando la app pasa a segundo plano o se cierra.
    AppLifecycleListener(onHide: _persistNow, onDetach: _persistNow);
    _initSession();
    _restoreSettings();
  }

  static void _ignore(Object _) {}

  final List<_Deck> _decks = [_Deck(), _Deck()];
  int _active = 0;
  _Deck get _deck => _decks[_active];

  AudioSession? _session;

  /// Se publican aparte para no reconstruir toda la interfaz varias veces por segundo.
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> duration = ValueNotifier(Duration.zero);

  /// Ruta de la canción actual y si está sonando. Solo avisa cuando cambia
  /// alguno de los dos: las filas de las listas lo escuchan para resaltar la
  /// actual sin reconstruir la lista entera con cada cambio del reproductor.
  final ValueNotifier<({String? path, bool playing})> nowPlaying = ValueNotifier((path: null, playing: false));

  @override
  void notifyListeners() {
    nowPlaying.value = (path: current?.path, playing: isPlaying);
    super.notifyListeners();
  }

  /// La cola en el orden en que suena. Con aleatorio está mezclada.
  List<QueueEntry> _items = [];

  /// La misma cola en su orden original, para volver a él al quitar el aleatorio.
  List<QueueEntry> _original = [];
  int _index = -1;

  /// Lo que se pidió: música sonando o en pausa. No copia lo que hacen los
  /// reproductores por dentro, que se detienen un instante al cargar una canción,
  /// al mezclar dos o al saltar un archivo dañado. El servicio sale de primer
  /// plano en cuanto se avisa una pausa y, con la app en segundo plano, Android ya
  /// no lo deja volver (12+). Sin él, Android 17 puede silenciar la música, y
  /// cualquier versión cierra la app, aunque esté sonando, si necesita memoria.
  bool _playing = false;

  /// Otra app tiene el audio un momento (una llamada, una nota de voz, un estado
  /// de WhatsApp): la música espera callada y sigue sola cuando se lo devuelven.
  /// Mientras tanto a Android no se le avisa una pausa, por lo mismo de arriba.
  Timer? _interruption;

  /// Si la interrupción dura más, la música queda en pausa y no vuelve sola.
  static const _maxInterruption = Duration(minutes: 30);

  /// El reproductor activo llegó al final y ya se decidió qué sigue.
  bool _completed = false;
  bool _shuffle = false;
  LoopMode _loop = LoopMode.off;

  /// Baja el volumen mientras otra app habla (navegación, avisos).
  double _duck = 1;

  double _speed = 1;
  Duration _crossfade = Duration.zero;

  /// Transición en curso: el reproductor que se apaga y el temporizador del volumen.
  _Deck? _fadingOut;
  Timer? _fadeTimer;

  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _stopAfterCurrent = false;

  Duration _lastSavedPosition = Duration.zero;

  /// Entrada cuya reproducción ya se contó (para contarla una sola vez).
  int? _countedEntryId;

  /// Sesión de audio del reproductor que suena (para el ecualizador del sistema).
  int? get audioSessionId => _deck.session ?? _decks.map((d) => d.session).whereType<int>().firstOrNull;

  QueueEntry? get currentEntry => _index < 0 ? null : _items[_index];
  Song? get current => currentEntry?.song;
  bool get isPlaying => _playing && _interruption == null;
  bool get shuffle => _shuffle;
  LoopMode get loop => _loop;
  double get speed => _speed;

  /// Duración de la transición suave entre canciones (cero = desactivada).
  Duration get crossfade => _crossfade;

  /// Hora a la que se pausará por el temporizador, o null.
  DateTime? get sleepAt => _sleepAt;

  /// Si el temporizador pausará al terminar la canción actual.
  bool get stopAfterCurrent => _stopAfterCurrent;
  bool get sleepTimerActive => _sleepAt != null || _stopAfterCurrent;

  bool get hasNext => _index >= 0 && (_index < _items.length - 1 || _loop == LoopMode.all);

  /// Las canciones que siguen a la actual.
  List<QueueEntry> get upNext => _index < 0 ? const [] : _items.sublist(_index + 1);

  // ---------- Eventos del reproductor activo ----------

  void _onPlayerState(PlayerState s) {
    if (s.processingState == ProcessingState.completed && !_completed) {
      _completed = true;
      _onComplete();
    } else if (s.playing && s.processingState == ProcessingState.idle && _loadingDepth == 0) {
      // "En play" pero detenido solo pasa tras un error: el archivo se dañó a
      // mitad de la canción. (Si no se pudo abrir, lo atiende [_playCurrent].)
      unawaited(_skipUnplayable());
    }
    if (_pendingSeek != null &&
        (s.processingState == ProcessingState.ready || s.processingState == ProcessingState.buffering)) {
      final to = _pendingSeek!;
      _pendingSeek = null;
      unawaited(_deck.player.seek(to));
    }
    _broadcastState();
  }

  /// Cambia entre sonando y en pausa, y lo avisa a Android y a la interfaz.
  void _setPlaying(bool value) {
    if (value == _playing && _interruption == null) return;
    _interruption?.cancel();
    _interruption = null;
    _playing = value;
    if (!value) _savePosition();
    _broadcastState();
    notifyListeners();
  }

  void _onDuration(Duration d) {
    duration.value = d;
    final item = mediaItem.value;
    if (item != null && item.duration != d) mediaItem.add(item.copyWith(duration: d));
  }

  void _onPosition(Duration p) {
    position.value = p;
    _maybeCountPlay(p);
    if ((p - _lastSavedPosition).abs() > const Duration(seconds: 10)) _savePosition();
    _maybeStartCrossfade(p);
  }

  // ---------- Sesión de audio: llamadas, otras apps, audífonos ----------

  Future<void> _initSession() async {
    final session = _session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    // Al desconectar audífonos o Bluetooth, pausar.
    session.becomingNoisyEventStream.listen((_) => pause());

    session.interruptionEventStream.listen(onInterruption);
  }

  /// Otra app pide el audio o lo devuelve.
  @visibleForTesting
  void onInterruption(AudioInterruptionEvent event) {
    if (!event.begin) {
      _duck = 1;
      _applyVolumes();
      if (_interruption != null) play();
    } else if (event.type == AudioInterruptionType.duck) {
      _duck = 0.3;
      _applyVolumes();
    } else if (event.type == AudioInterruptionType.unknown) {
      // Se lo quedó (un video, otra música): es una pausa de verdad.
      pause();
    } else if (isPlaying) {
      _finishFade();
      _interruption = Timer(_maxInterruption, pause);
      _savePosition();
      _deck.player.pause();
      _broadcastState();
      notifyListeners();
    }
  }

  /// Pide el audio a Android; lo niega, por ejemplo, durante una llamada.
  Future<bool> _activateSession() async {
    final session = _session;
    if (session == null || await session.setActive(true)) return true;
    // El paquete guarda la petición negada y daría por buena la siguiente: la
    // música sonaría encima de la llamada y no se enteraría de otras apps.
    await session.setActive(false);
    return false;
  }

  void _applyVolumes() {
    for (final d in _decks) {
      d.player.setVolume(d.fade * _duck);
    }
  }

  // ---------- Reproducción (interfaz, notificación y pantalla de bloqueo) ----------

  /// Reemplaza la cola y empieza a reproducir desde [startIndex].
  Future<void> playQueue(List<Song> songs, int startIndex, {bool? shuffle}) async {
    if (songs.isEmpty) return;
    if (shuffle != null) _shuffle = shuffle;
    _original = [for (final s in songs) QueueEntry(s)];
    final start = _original[startIndex.clamp(0, songs.length - 1)];
    if (_shuffle) {
      _items = _shuffledAround(start);
      _index = 0;
    } else {
      _items = List.of(_original);
      _index = _items.indexOf(start);
    }
    await _playCurrent();
  }

  Future<void> togglePlay() => isPlaying ? pause() : play();

  @override
  Future<void> play() async {
    // Botón de play del auto o de los audífonos con la app cerrada.
    if (current == null) await prepare();
    if (current == null) return;
    final state = _deck.player.processingState;
    if (state == ProcessingState.ready || state == ProcessingState.buffering) {
      _setPlaying(true);
      if (!await _activateSession()) {
        await pause(); // Por ejemplo, durante una llamada.
      } else if (isPlaying) {
        unawaited(_deck.player.play());
      }
    } else {
      await _playCurrent();
    }
  }

  /// Deja lista la última sesión sin reproducir (Android Auto lo pide al conectar).
  @override
  Future<void> prepare() async {
    if (current == null) await restoreSession(await _library());
  }

  @override
  Future<void> pause() async {
    _finishFade();
    _setPlaying(false);
    await _deck.player.pause();
  }

  @override
  Future<void> stop() async {
    _finishFade();
    _interruption?.cancel();
    _interruption = null;
    // Se guarda la sesión antes de vaciar la cola, y se vacía antes de detener
    // los reproductores (que avisan el minuto 0): al volver a abrir la app se
    // reanuda donde estaba, aunque se haya cerrado desde Recientes.
    if (_index >= 0) await _saveQueue();
    _items = [];
    _original = [];
    _index = -1;
    _pendingSeek = null;
    _playing = false;
    for (final d in _decks) {
      await d.player.stop();
    }
    cancelSleepTimer(notify: false);
    await _session?.setActive(false);
    position.value = Duration.zero;
    mediaItem.add(null);
    notifyListeners();
    await super.stop(); // Estado "idle": Android quita la notificación.
  }

  @override
  Future<void> onTaskRemoved() => stop();

  @override
  Future<void> seek(Duration position) async {
    _finishFade();
    _completed = false;
    if (_deck.player.processingState == ProcessingState.loading) {
      // Mientras carga, el reproductor ignora los saltos: se hace al terminar de cargar.
      _pendingSeek = position;
    } else {
      _pendingSeek = null;
      await _deck.player.seek(position);
    }
    this.position.value = position;
    _savePosition();
    _broadcastState();
  }

  @override
  Future<void> skipToNext() async {
    if (_index < 0) return;
    if (_index < _items.length - 1) {
      _index++;
    } else if (_loop == LoopMode.all) {
      _index = 0;
    } else {
      return;
    }
    await _playCurrent();
  }

  /// Si la canción lleva más de 3 s, reinicia; si no, va a la anterior.
  @override
  Future<void> skipToPrevious() async {
    if (_index < 0) return;
    if (position.value > const Duration(seconds: 3) || _index == 0) {
      await seek(Duration.zero);
      if (!isPlaying) await play();
      return;
    }
    _index--;
    await _playCurrent();
  }

  /// Hay una canción anterior a la que ir (o se puede dar la vuelta con "repetir todas").
  bool get hasPrevious => _index > 0 || (_index == 0 && _loop == LoopMode.all && _items.length > 1);

  /// Va siempre a la canción anterior, sin reiniciar la actual (gesto del mini reproductor).
  Future<void> previousTrack() async {
    if (!hasPrevious) return;
    _index = _index > 0 ? _index - 1 : _items.length - 1;
    await _playCurrent();
  }

  void toggleShuffle() => _setShuffle(!_shuffle);

  void cycleLoop() => _setLoop(LoopMode.values[(_loop.index + 1) % LoopMode.values.length]);

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async =>
      _setShuffle(shuffleMode != AudioServiceShuffleMode.none);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async => _setLoop(switch (repeatMode) {
        AudioServiceRepeatMode.none => LoopMode.off,
        AudioServiceRepeatMode.one => LoopMode.one,
        _ => LoopMode.all,
      });

  // ---------- Contador de reproducciones ----------

  /// Cuenta una reproducción al escuchar 30 s o la mitad de la canción (lo que
  /// ocurra antes). Saltar una canción al empezar no la cuenta.
  void _maybeCountPlay(Duration p) {
    final entry = currentEntry;
    if (entry == null || entry.id == _countedEntryId) return;
    final total = duration.value;
    const cap = Duration(seconds: 30);
    final threshold = total > Duration.zero && total * 0.5 < cap ? total * 0.5 : cap;
    if (p >= threshold) {
      _countedEntryId = entry.id;
      playStats.record(entry.song.path);
    }
  }

  void _persistNow() {
    // Si quedaba un guardado de la cola pendiente, se hace ya (también guarda la posición).
    if (_saveQueueTimer?.isActive ?? false) {
      _saveQueue();
    } else {
      _savePosition();
    }
    playStats.flush();
  }

  // ---------- Velocidad y transición ----------

  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  /// Cambia la velocidad (0.5x a 2x). Se mantiene entre canciones y sesiones.
  @override
  Future<void> setSpeed(double value) async {
    _speed = value.clamp(0.5, 2.0);
    for (final d in _decks) {
      await d.player.setSpeed(_speed);
    }
    _broadcastState();
    notifyListeners();
    await (await _prefs).setDouble(_kSpeed, _speed);
  }

  static const crossfadeOptions = [0, 2, 4, 6, 8, 10, 12];

  /// Mezcla el final de una canción con el inicio de la siguiente.
  Future<void> setCrossfade(Duration value) async {
    _crossfade = value;
    if (value == Duration.zero) _finishFade();
    notifyListeners();
    await (await _prefs).setInt(_kCrossfade, value.inSeconds);
  }

  Future<void> _restoreSettings() async {
    final prefs = await _prefs;
    // Ajustes del ecualizador propio que tuvo la app antes: ya no se usan.
    for (final key in const ['eq_enabled', 'eq_gains', 'eq_preset', 'eq_bluetooth']) {
      if (prefs.containsKey(key)) unawaited(prefs.remove(key));
    }
    _crossfade = Duration(seconds: prefs.getInt(_kCrossfade) ?? 0);
    final saved = prefs.getDouble(_kSpeed);
    if (saved != null && saved != 1) {
      _speed = saved.clamp(0.5, 2.0);
      for (final d in _decks) {
        await d.player.setSpeed(_speed);
      }
    }
    notifyListeners();
  }

  /// Empieza la transición cuando a la canción le queda la duración elegida.
  /// No se usa con "repetir una", con el temporizador de "al terminar la
  /// canción" ni en canciones demasiado cortas.
  void _maybeStartCrossfade(Duration p) {
    if (_crossfade == Duration.zero || _fadingOut != null || !isPlaying) return;
    if (_stopAfterCurrent || _loop == LoopMode.one || !hasNext) return;
    final total = duration.value;
    if (total < _crossfade * 3) return;
    final remaining = (total - p) * (1 / _speed);
    if (remaining <= _crossfade) _startCrossfade();
  }

  Future<void> _startCrossfade() async {
    final from = _deck;
    _fadingOut = from;
    _active = 1 - _active;
    final to = _deck;
    _index = _index < _items.length - 1 ? _index + 1 : 0;
    final entry = currentEntry!;
    final song = entry.song;
    _countedEntryId = null;
    _completed = false;
    _pendingSeek = null;
    position.value = Duration.zero;
    duration.value = song.duration ?? Duration.zero;
    _publishMediaItem(song);
    _queueChanged();

    to.fade = 0;
    _applyVolumes();
    try {
      await _setSource(to.player, song.path);
    } on PlayerInterruptedException {
      return; // Se pidió otra canción mientras esta cargaba.
    } catch (e) {
      debugPrint('No se pudo preparar la transición a ${song.path}: $e');
      // Sin transición: corta y prueba de nuevo.
      if (isPlaying && identical(currentEntry, entry)) await _playCurrent();
      return;
    }
    // Mientras cargaba se pausó o se pasó a otra canción.
    if (!isPlaying || !identical(currentEntry, entry)) return;
    unawaited(to.player.play());
    // Se canceló solo la transición (al adelantar la canción): suena sin ella.
    if (!identical(_fadingOut, from)) return;
    final start = DateTime.now();
    final length = _crossfade.inMilliseconds / _speed;
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final t = (DateTime.now().difference(start).inMilliseconds / length).clamp(0.0, 1.0);
      // Curva de igual potencia: el volumen total se mantiene parejo.
      to.fade = sin(t * pi / 2);
      from.fade = cos(t * pi / 2);
      _applyVolumes();
      if (t >= 1) _finishFade();
    });
  }

  /// Termina la transición al instante: detiene la canción que se apagaba.
  void _finishFade() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final out = _fadingOut;
    _fadingOut = null;
    // Se pausa en vez de detenerlo: detenerlo destruye el reproductor de Android,
    // que se vuelve a crear en la transición siguiente con otra sesión de audio
    // (y el ecualizador del teléfono tendría que engancharse de nuevo).
    if (out != null) out.player.pause();
    for (final d in _decks) {
      d.fade = 1;
    }
    _applyVolumes();
  }

  // ---------- Temporizador para dormir ----------

  /// Pausa la reproducción dentro de [after].
  void setSleepTimer(Duration after) {
    cancelSleepTimer(notify: false);
    _sleepAt = DateTime.now().add(after);
    _sleepTimer = Timer(after, () {
      _sleepTimer = null;
      _sleepAt = null;
      pause();
      notifyListeners();
    });
    notifyListeners();
  }

  /// Pausa cuando termine la canción actual.
  void setStopAfterCurrent() {
    cancelSleepTimer(notify: false);
    _stopAfterCurrent = true;
    notifyListeners();
  }

  void cancelSleepTimer({bool notify = true}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = null;
    _stopAfterCurrent = false;
    if (notify) notifyListeners();
  }

  // ---------- Edición de la cola ----------

  /// Inserta [songs] justo después de la canción actual.
  Future<void> playNext(List<Song> songs) async {
    if (songs.isEmpty) return;
    final cur = currentEntry;
    if (cur == null) return playQueue(songs, 0);
    final entries = [for (final s in songs) QueueEntry(s)];
    _items.insertAll(_index + 1, entries);
    _original.insertAll(_original.indexOf(cur) + 1, entries);
    _queueChanged();
  }

  /// Agrega [songs] al final de la cola.
  Future<void> addToQueue(List<Song> songs) async {
    if (songs.isEmpty) return;
    if (currentEntry == null) return playQueue(songs, 0);
    final entries = [for (final s in songs) QueueEntry(s)];
    _items.addAll(entries);
    _original.addAll(entries);
    _queueChanged();
  }

  /// Salta a una entrada de la cola.
  Future<void> skipToEntry(QueueEntry entry) async {
    final i = _items.indexOf(entry);
    if (i < 0) return;
    _index = i;
    await _playCurrent();
  }

  /// Quita una entrada de "A continuación". La canción actual no se puede quitar.
  void removeEntry(QueueEntry entry) {
    final i = _items.indexOf(entry);
    if (i < 0 || i == _index) return;
    _items.removeAt(i);
    if (i < _index) _index--;
    _original.remove(entry);
    _queueChanged();
  }

  /// Mueve una canción dentro de "A continuación". Los índices son relativos
  /// a [upNext]; [newIndex] es la posición final, ya sin el elemento movido.
  void moveUpNext(int oldIndex, int newIndex) {
    final base = _index + 1;
    final entry = _items.removeAt(base + oldIndex);
    _items.insert(base + newIndex, entry);
    _queueChanged();
  }

  /// Vacía "A continuación", dejando solo lo que ya sonó y la canción actual.
  void clearUpNext() {
    if (_index < 0) return;
    final removed = _items.sublist(_index + 1).toSet();
    _items = _items.sublist(0, _index + 1);
    _original.removeWhere(removed.contains);
    _queueChanged();
  }

  // ---------- Edición de etiquetas ----------

  /// Ejecuta [write] sobre el archivo [path]. Si es la canción actual, la
  /// suelta antes (no se puede reescribir mientras se lee) y después la
  /// vuelve a cargar en el mismo punto.
  Future<T> withFileReleased<T>(String path, Future<T> Function() write) async {
    if (current?.path != path) return write();
    _finishFade();
    final at = position.value;
    await _deck.player.stop();
    try {
      return await write();
    } finally {
      await _prepare(current!, at);
      if (isPlaying) await play();
    }
  }

  /// Reemplaza los datos de una canción editada en la cola y en la notificación.
  void songUpdated(Song song) {
    for (final e in {..._items, ..._original}) {
      if (e.song.path == song.path) e.song = song;
    }
    if (current?.path == song.path) {
      _artworkFiles.remove(song.path);
      _publishMediaItem(song);
    }
    notifyListeners();
  }

  // ---------- Interno ----------

  void _queueChanged() {
    _broadcastState();
    _scheduleSaveQueue();
    notifyListeners();
  }

  /// [first] seguida del resto de la cola original en orden aleatorio.
  List<QueueEntry> _shuffledAround(QueueEntry first) => [
        first,
        ...(List.of(_original)
          ..remove(first)
          ..shuffle(Random()))
      ];

  void _setShuffle(bool value) {
    _shuffle = value;
    final cur = currentEntry;
    if (cur != null) {
      if (value) {
        _items = _shuffledAround(cur);
        _index = 0;
      } else {
        _items = List.of(_original);
        _index = _items.indexOf(cur);
      }
    }
    _queueChanged();
  }

  void _setLoop(LoopMode value) {
    _loop = value;
    _queueChanged();
  }

  Future<void> _playCurrent() async {
    _loadingDepth++;
    try {
      await _loadAndPlayCurrent();
    } finally {
      _loadingDepth--;
    }
  }

  Future<void> _loadAndPlayCurrent() async {
    final song = current;
    if (song == null) return;
    _finishFade();
    _countedEntryId = null;
    _completed = false;
    _pendingSeek = null;
    position.value = Duration.zero;
    duration.value = song.duration ?? Duration.zero;
    _publishMediaItem(song);
    _setPlaying(true);
    _queueChanged();
    if (!await _activateSession()) {
      await pause(); // Por ejemplo, durante una llamada.
      return;
    }
    try {
      await _setSource(_deck.player, song.path);
      _failedInARow = 0;
      // Pudo pausarse, o llegar una llamada, mientras cargaba.
      if (isPlaying) unawaited(_deck.player.play());
    } on PlayerInterruptedException {
      // Se pidió otra canción mientras esta cargaba.
    } catch (e) {
      debugPrint('No se pudo reproducir ${song.path}: $e');
      if (isPlaying) await _skipUnplayable();
    }
  }

  /// Canciones seguidas que no se pudieron abrir (para no dar vueltas sin fin).
  int _failedInARow = 0;

  /// Cargas de [_playCurrent] en curso: sus errores los atiende ella misma.
  int _loadingDepth = 0;

  /// Salto pedido mientras la canción cargaba; se hace cuando esté lista.
  Duration? _pendingSeek;

  /// Archivo borrado o dañado: se salta. Si fallan todas, queda en pausa; sin
  /// esto seguiría "en play" sin sonido y sin pasar a la siguiente.
  Future<void> _skipUnplayable() async {
    if (hasNext && _failedInARow + 1 < _items.length) {
      _failedInARow++;
      await skipToNext();
    } else {
      _failedInARow = 0;
      await pause();
    }
  }

  /// Carga un archivo. Si Android no lo reconoce, puede ser un M4A/FLAC al que
  /// una versión anterior del editor le agregó una etiqueta ID3: se repara una
  /// vez y se intenta de nuevo.
  Future<void> _setSource(AudioPlayer p, String path, {Duration? initialPosition}) async {
    try {
      await p.setFilePath(path, initialPosition: initialPosition);
    } on PlayerException {
      if (!await TagEditor.repair(path)) rethrow;
      debugPrint('Archivo reparado: $path');
      await p.setFilePath(path, initialPosition: initialPosition);
    }
  }

  Future<void> _onComplete() async {
    if (_stopAfterCurrent) {
      // Temporizador "al terminar la canción": se detiene y deja lista la siguiente.
      _stopAfterCurrent = false;
      _setPlaying(false);
      if (_loop != LoopMode.one && hasNext) {
        _index = _index < _items.length - 1 ? _index + 1 : 0;
      }
      await _prepare(current!, Duration.zero);
      _queueChanged();
      return;
    }
    if (_loop == LoopMode.one) {
      _countedEntryId = null;
      _completed = false;
      await _deck.player.seek(Duration.zero);
      if (isPlaying) unawaited(_deck.player.play());
    } else if (hasNext) {
      await skipToNext();
    } else {
      // Fin de la cola: queda en pausa al inicio de la última canción.
      await pause();
      await _deck.player.seek(Duration.zero);
      _completed = false;
      position.value = Duration.zero;
      _savePosition();
      _broadcastState();
      notifyListeners();
    }
  }

  // ---------- Sesión guardada (reanudar donde te quedaste) ----------

  static const _kPaths = 'session_paths';
  static const _kOriginal = 'session_original';
  static const _kIndex = 'session_index';
  static const _kPosition = 'session_position_ms';
  static const _kShuffle = 'session_shuffle';
  static const _kLoop = 'session_loop';
  static const _kSpeed = 'playback_speed';
  static const _kCrossfade = 'crossfade_seconds';

  final Future<SharedPreferences> _prefs = SharedPreferences.getInstance();

  /// La cola (que puede tener miles de rutas) va en un archivo aparte: en las
  /// preferencias, cada guardado de la posición reescribía también la lista.
  static Future<File> _queueFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/session_queue.json');

  /// Lo último escrito en el archivo, para no reescribirlo si no cambió.
  List<String>? _savedPaths;
  List<int>? _savedOriginal;
  Future<void> _queueWrite = Future.value();
  Timer? _saveQueueTimer;

  /// Agrupa los cambios seguidos de la cola (saltar varias canciones, editar
  /// "A continuación") en un solo guardado.
  void _scheduleSaveQueue() {
    _saveQueueTimer?.cancel();
    _saveQueueTimer = Timer(const Duration(milliseconds: 600), _saveQueue);
  }

  Future<void> _saveQueue() async {
    _saveQueueTimer?.cancel();
    _saveQueueTimer = null;
    if (_index < 0) {
      // Sin cola (tras detener) no se pisa la sesión guardada.
      final prefs = await _prefs;
      await Future.wait([prefs.setBool(_kShuffle, _shuffle), prefs.setInt(_kLoop, _loop.index)]);
      return;
    }
    final indexOf = {for (var i = 0; i < _items.length; i++) _items[i]: i};
    final paths = [for (final e in _items) e.song.path];
    // El orden original se guarda como posiciones dentro de la cola.
    final original = [for (final e in _original) indexOf[e] ?? -1];
    if (!listEquals(paths, _savedPaths) || !listEquals(original, _savedOriginal)) {
      _savedPaths = paths;
      _savedOriginal = original;
      final data = jsonEncode({'paths': paths, 'original': original});
      _queueWrite = _queueWrite.then((_) => _writeQueueFile(data));
    }
    final prefs = await _prefs;
    await Future.wait([
      prefs.setInt(_kIndex, _index),
      prefs.setBool(_kShuffle, _shuffle),
      prefs.setInt(_kLoop, _loop.index),
    ]);
    await _savePosition();
    await _queueWrite;
  }

  Future<void> _writeQueueFile(String data) async {
    try {
      final file = await _queueFile();
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(data, flush: true);
      await tmp.rename(file.path); // Reemplazo atómico: nunca queda a medias.
      // La cola ya vive en el archivo: se borra la copia de versiones anteriores.
      final prefs = await _prefs;
      if (prefs.containsKey(_kPaths)) {
        await Future.wait([prefs.remove(_kPaths), prefs.remove(_kOriginal)]);
      }
    } catch (e) {
      debugPrint('No se pudo guardar la cola: $e');
    }
  }

  /// Rutas de la cola guardada y su orden original (o null si no se guardó).
  /// Lee el archivo y, si no existe, el formato antiguo de las preferencias.
  Future<(List<String>, List<int?>?)?> _loadSavedQueue(SharedPreferences prefs) async {
    try {
      final file = await _queueFile();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final paths = [for (final p in data['paths'] as List) p as String];
        final original = [for (final i in data['original'] as List? ?? const []) i as int?];
        _savedPaths = paths;
        _savedOriginal = original.whereType<int>().toList();
        return (paths, original);
      }
    } catch (e) {
      debugPrint('No se pudo leer la cola guardada: $e');
    }
    final paths = prefs.getStringList(_kPaths);
    if (paths == null) return null;
    return (paths, prefs.getStringList(_kOriginal)?.map(int.tryParse).toList());
  }

  Future<void> _savePosition() async {
    if (_index < 0) return; // Cola vacía (tras detener): se conserva la sesión guardada.
    _lastSavedPosition = position.value;
    final prefs = await _prefs;
    await prefs.setInt(_kPosition, position.value.inMilliseconds);
  }

  /// Restaura la última sesión en pausa. Las canciones que ya no están en
  /// [library] se descartan. No hace nada si ya hay algo en reproducción.
  Future<void> restoreSession(List<Song> library) async {
    if (current != null) return;
    final prefs = await _prefs;
    final stored = await _loadSavedQueue(prefs);
    if (stored == null) return;
    final (paths, originalIdx) = stored;
    if (paths.isEmpty || current != null) return;

    final byPath = {for (final s in library) s.path: s};
    final saved = [
      for (final p in paths) byPath[p] == null ? null : QueueEntry(byPath[p]!),
    ];
    final items = saved.whereType<QueueEntry>().toList();
    if (items.isEmpty || current != null) return;

    // Si la canción guardada ya no existe, se sigue con la siguiente disponible.
    final savedIndex = (prefs.getInt(_kIndex) ?? 0).clamp(0, saved.length - 1);
    final cur = saved.skip(savedIndex).whereType<QueueEntry>().firstOrNull ?? items.last;
    final sameSong = identical(cur, saved[savedIndex]);

    _original = originalIdx != null && originalIdx.length == saved.length
        ? [
            for (final i in originalIdx)
              if (i != null && i >= 0 && i < saved.length && saved[i] != null) saved[i]!,
          ]
        : List.of(items);
    if (_original.length != items.length) _original = List.of(items);

    _items = items;
    _index = items.indexOf(cur);
    _shuffle = prefs.getBool(_kShuffle) ?? false;
    _loop = LoopMode.values[(prefs.getInt(_kLoop) ?? 0).clamp(0, LoopMode.values.length - 1)];

    final song = cur.song;
    final pos = sameSong ? Duration(milliseconds: prefs.getInt(_kPosition) ?? 0) : Duration.zero;
    // Ya empezada en la sesión anterior: no se cuenta otra vez al reanudar.
    if (pos > Duration.zero) _countedEntryId = cur.id;
    await _prepare(song, pos);
    _queueChanged();
  }

  /// Deja [song] cargada en [pos], en pausa y lista para "play".
  Future<void> _prepare(Song song, Duration pos) async {
    position.value = pos;
    duration.value = song.duration ?? Duration.zero;
    _publishMediaItem(song);
    _pendingSeek = null;
    try {
      // Tras terminar una canción el reproductor sigue "en play": se pausa
      // para que la nueva no arranque sola. La marca de "terminada" se quita
      // después: la pausa vuelve a avisar "terminada" y, sin la marca, se
      // tomaría como otro final (el temporizador saltaba una canción y seguía).
      await _deck.player.pause();
      _completed = false;
      await _setSource(_deck.player, song.path, initialPosition: pos);
    } catch (e) {
      debugPrint('No se pudo preparar ${song.path}: $e');
    }
  }

  // ---------- Android Auto y asistentes de voz ----------

  /// La biblioteca, aunque la app se haya abierto desde el auto sin pasar
  /// por la pantalla principal.
  Future<List<Song>> _library() async {
    if (libraryIndex.value.isEmpty) {
      final cached = await LibraryService.loadCache();
      if (cached.isNotEmpty && libraryIndex.value.isEmpty) {
        libraryIndex.value = {for (final s in cached) s.path: s};
      }
    }
    return libraryIndex.value.values.toList();
  }

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async =>
      MediaBrowser(await _library()).children(parentMediaId);

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async => MediaBrowser(await _library()).item(mediaId);

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async =>
      MediaBrowser(await _library()).children(MediaBrowser.searchId(query));

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    final browser = MediaBrowser(await _library());
    final (songs, index) = browser.queueFor(mediaId);
    if (songs.isNotEmpty) await playQueue(songs, index, shuffle: false);
  }

  /// "Ok Google, pon … en Reproductor". Sin texto, mezcla toda la biblioteca.
  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    final library = await _library();
    if (library.isEmpty) return;
    if (query.trim().isEmpty) {
      await playQueue(library, Random().nextInt(library.length), shuffle: true);
      return;
    }
    final songs = MediaBrowser(library).songsFor(MediaBrowser.searchId(query));
    if (songs.isNotEmpty) await playQueue(songs, 0, shuffle: false);
  }

  // ---------- Datos para la notificación y la pantalla de bloqueo ----------

  MediaItem _mediaItemFor(Song song) => MediaItem(
        id: song.path,
        title: song.title,
        artist: song.artist,
        album: song.album,
        duration: song.duration,
      );

  void _publishMediaItem(Song song) {
    mediaItem.add(_mediaItemFor(song));
    // La portada debe ser un archivo: se extrae a la caché y se agrega después.
    _artworkFile(song.path).then((uri) {
      final now = mediaItem.value;
      if (uri != null && now?.id == song.path) mediaItem.add(now!.copyWith(artUri: uri));
    });
  }

  /// Archivos de portada ya escritos en esta sesión.
  final Map<String, Uri> _artworkFiles = {};

  Future<Uri?> _artworkFile(String path) async {
    final known = _artworkFiles[path];
    if (known != null) return known;
    final bytes = await LibraryService.artwork(path);
    if (bytes == null) return null;
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/artwork');
      await dir.create(recursive: true);
      // Se reescribe una vez por sesión: la portada pudo cambiar al editar la canción.
      final file = File('${dir.path}/${path.hashCode.toUnsigned(32)}-${bytes.length}.img');
      if (!await file.exists()) await file.writeAsBytes(bytes, flush: true);
      return _artworkFiles[path] = file.uri;
    } catch (_) {
      return null;
    }
  }

  void _broadcastState() {
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        _playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.setShuffleMode,
        MediaAction.setRepeatMode,
        MediaAction.setSpeed,
        MediaAction.playFromMediaId,
        MediaAction.playFromSearch,
        MediaAction.prepare,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: current == null ? AudioProcessingState.idle : AudioProcessingState.ready,
      playing: _playing,
      // En una interrupción, la barra de progreso de Android se queda quieta.
      speed: _interruption == null ? _speed : 0,
      updatePosition: position.value,
      queueIndex: _index < 0 ? null : _index,
      shuffleMode: _shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
      repeatMode: switch (_loop) {
        LoopMode.off => AudioServiceRepeatMode.none,
        LoopMode.all => AudioServiceRepeatMode.all,
        LoopMode.one => AudioServiceRepeatMode.one,
      },
    ));
  }
}
