import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/models/music_playlist.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/storage/library_cache_store.dart';
import 'package:musicplayer/services/youtube_music/library_sync_service.dart';

import 'fakes.dart';

void main() {
  late Directory root;
  late FakeMusicService music;
  late DateTime now;

  LibrarySyncService newService() => LibrarySyncService(
        music,
        storeFor: (id) => LibraryCacheStore(id, root: () async => root),
        clock: () => now,
      );

  setUp(() {
    root = Directory.systemTemp.createTempSync('yt_sync_test');
    music = FakeMusicService();
    now = DateTime(2026, 12, 21, 10, 30);
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// Abre la cuenta y espera la sincronización automática.
  Future<LibrarySyncService> opened() async {
    final s = newService();
    await s.openAccount(testUser.id);
    await s.sync();
    return s;
  }

  test('sincroniza listas, suscripciones y "Me gusta" y lo guarda', () async {
    final s = await opened();
    expect(s.library.playlists.map((p) => p.playlistId), ['PL1', 'PL2']);
    expect(s.library.subscriptions, hasLength(2));
    expect(s.library.likedPlaylist!.playlistId, 'LL');
    expect(s.library.lastSyncedAt, now);
    expect(s.tracksState('LL').cached!.tracks, hasLength(2));
    expect(s.syncError, isNull);

    // Otra instancia (la app reabierta) lee lo mismo de la caché sin pedir nada.
    music.playlistsError = const AppError(AppErrorKind.network);
    final reopened = newService();
    await reopened.openAccount(testUser.id);
    expect(reopened.library.playlists.map((p) => p.playlistId), ['PL1', 'PL2']);
    expect(reopened.tracksState('LL').cached!.tracks, hasLength(2));
    expect(reopened.syncing, isFalse, reason: 'La caché es reciente: no se sincroniza sola');
  });

  test('sincronizar dos veces no duplica nada', () async {
    final s = await opened();
    await s.sync();
    await s.sync();
    expect(s.library.playlists, hasLength(2));
    expect(s.library.subscriptions, hasLength(2));
    expect(s.tracksState('LL').cached!.tracks, hasLength(2));
  });

  test('una respuesta con repetidos se guarda sin repetir', () async {
    music.playlists = [playlist('PL1'), playlist('PL1'), playlist('PL2')];
    music.subs = [artist('UC1'), artist('UC1')];
    final s = await opened();
    expect(s.library.playlists.map((p) => p.playlistId), ['PL1', 'PL2']);
    expect(s.library.subscriptions, hasLength(1));
  });

  test('agrega lo nuevo, actualiza lo cambiado y quita lo eliminado con sus canciones', () async {
    final s = await opened();
    await s.loadTracks(s.library.playlists.firstWhere((p) => p.playlistId == 'PL2'));
    final cachedFile = File('${root.path}/${testUser.id}/tracks/PL2.json');
    expect(cachedFile.existsSync(), isTrue);

    music.playlists = [playlist('PL1', title: 'Renombrada'), playlist('PL3')];
    now = now.add(const Duration(hours: 1));
    await s.sync();
    expect(s.library.playlists.map((p) => p.title), ['Renombrada', 'Lista PL3']);
    expect(cachedFile.existsSync(), isFalse, reason: 'Las canciones de la lista eliminada se borran');
    expect(s.tracksState('PL2').cached, isNull);
  });

  test('si falla todo, la caché queda como estaba', () async {
    final s = await opened();
    music
      ..channelError = const AppError(AppErrorKind.network)
      ..playlistsError = const AppError(AppErrorKind.network)
      ..subsError = const AppError(AppErrorKind.network)
      ..tracksError = const AppError(AppErrorKind.network);
    now = now.add(const Duration(hours: 1));
    final outcome = await s.sync();
    expect(outcome, SyncOutcome.failed);
    expect(s.syncError!.kind, AppErrorKind.network);
    expect(s.library.playlists, hasLength(2));
    expect(s.library.lastSyncedAt, DateTime(2026, 12, 21, 10, 30), reason: 'Sigue la fecha de la última buena');

    final reopened = newService();
    await reopened.openAccount(testUser.id);
    expect(reopened.library.playlists, hasLength(2));
  });

  test('sin "Me gusta" en la cuenta, si falla todo es un fallo y no una sincronización parcial', () async {
    music.ownChannelValue = null;
    final s = await opened();
    music
      ..channelError = const AppError(AppErrorKind.network)
      ..playlistsError = const AppError(AppErrorKind.network)
      ..subsError = const AppError(AppErrorKind.network);
    expect(await s.sync(), SyncOutcome.failed);
    expect(s.syncError!.kind, AppErrorKind.network);
  });

  test('si falla una parte, se actualiza el resto y se conserva lo guardado de esa parte', () async {
    final s = await opened();
    music
      ..subsError = const AppError(AppErrorKind.server)
      ..playlists = [playlist('PL9')];
    now = now.add(const Duration(hours: 1));
    final outcome = await s.sync();
    expect(outcome, SyncOutcome.partial);
    expect(s.syncError!.kind, AppErrorKind.partialSync);
    expect(s.library.playlists.single.playlistId, 'PL9');
    expect(s.library.subscriptions, hasLength(2), reason: 'Las suscripciones guardadas siguen');
    expect(s.library.lastSyncedAt, DateTime(2026, 12, 21, 10, 30), reason: 'No fue una sincronización completa');
  });

  test('una sesión vencida corta la sincronización sin tocar la caché', () async {
    final s = await opened();
    music.channelError = const AppError(AppErrorKind.sessionExpired);
    music.playlists = [];
    expect(await s.sync(), SyncOutcome.failed);
    expect(s.syncError!.kind, AppErrorKind.sessionExpired);
    expect(s.library.playlists, hasLength(2));
  });

  test('la caché vieja se sincroniza sola al abrir la cuenta', () async {
    await opened();
    now = now.add(LibrarySyncService.staleAfter + const Duration(minutes: 1));
    music.playlists = [playlist('NUEVA')];
    final s = newService();
    await s.openAccount(testUser.id);
    expect(s.syncing, isTrue);
    await s.sync();
    expect(s.library.playlists.single.playlistId, 'NUEVA');
  });

  test('cada cuenta tiene su propia caché', () async {
    await opened();
    music.playlists = [playlist('DE_LUIS')];
    final s = newService();
    await s.openAccount(otherUser.id);
    expect(s.library.playlists, isEmpty, reason: 'Una cuenta nunca ve la caché de otra');
    await s.sync();
    expect(s.library.playlists.single.playlistId, 'DE_LUIS');

    final ana = newService();
    await ana.openAccount(testUser.id);
    expect(ana.library.playlists.map((p) => p.playlistId), ['PL1', 'PL2']);
  });

  test('quitar la cuenta borra sus datos y no los de otras', () async {
    final s = await opened();
    final other = newService();
    await other.openAccount(otherUser.id);
    await other.sync();
    await s.deleteAccountData(testUser.id);
    expect(Directory('${root.path}/${testUser.id}').existsSync(), isFalse);
    expect(Directory('${root.path}/${otherUser.id}').existsSync(), isTrue);
    expect(s.accountId, isNull);
  });

  test('canciones de una lista: se guardan las propias y no las de otros canales', () async {
    final s = await opened();
    await s.loadTracks(playlist('PL1'));
    expect(s.tracksState('PL1').cached!.tracks, hasLength(2));
    expect(File('${root.path}/${testUser.id}/tracks/PL1.json').existsSync(), isTrue);

    music.tracks['PLx'] = [track(vid(7))];
    await s.loadTracks(const MusicPlaylist(playlistId: 'PLx', title: 'Ajena', kind: PlaylistKind.external));
    expect(s.tracksState('PLx').cached!.tracks, hasLength(1));
    expect(File('${root.path}/${testUser.id}/tracks/PLx.json').existsSync(), isFalse);
  });

  test('si falla al actualizar una lista, se conservan sus canciones guardadas', () async {
    final s = await opened();
    await s.loadTracks(playlist('PL1'));
    music.tracksError = const AppError(AppErrorKind.network);
    await s.loadTracks(playlist('PL1'));
    final state = s.tracksState('PL1');
    expect(state.error!.kind, AppErrorKind.network);
    expect(state.cached!.tracks, hasLength(2));
    expect(state.loading, isFalse);
  });

  test('una lista con el mismo video dos veces conserva las dos entradas', () async {
    music.tracks['PL1'] = [track(vid(3), item: 'a'), track(vid(3), item: 'b'), track(vid(3), item: 'b')];
    final s = await opened();
    await s.loadTracks(playlist('PL1'));
    expect(s.tracksState('PL1').cached!.tracks.map((t) => t.key), ['a', 'b']);
  });

  test('historial: la más reciente primero, sin repetir y guardado por cuenta', () async {
    final s = await opened();
    s.recordPlayed(track(vid(1)));
    s.recordPlayed(track(vid(2)));
    s.recordPlayed(track(vid(1)));
    expect(s.recentTracks.map((t) => t.videoId), [vid(1), vid(2)]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final reopened = newService();
    await reopened.openAccount(testUser.id);
    expect(reopened.recentTracks.map((t) => t.videoId), [vid(1), vid(2)]);
  });

  test('una caché dañada se ignora sin romper nada', () async {
    File('${root.path}/${testUser.id}/library.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{esto no es json');
    final s = newService();
    await s.openAccount(testUser.id);
    expect(s.loaded, isTrue);
    expect(s.library.isEmpty, isTrue);
    await s.sync();
    expect(s.library.playlists, hasLength(2));
  });

  test('los identificadores no pueden salir de la carpeta de la cuenta', () {
    expect(LibraryCacheStore.safeName('../../etc/passwd'), '______etc_passwd');
    expect(LibraryCacheStore.safeName('PLabc-_123'), 'PLabc-_123');
  });
}
