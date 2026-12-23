import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/services/app_error.dart';
import 'package:musicplayer/services/authentication/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeGateway gateway;
  late AuthService auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    gateway = FakeGateway();
    auth = AuthService(gateway);
  });

  test('sin sesión guardada queda fuera, sin error', () async {
    await auth.start();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error, isNull);
  });

  test('inicio de sesión correcto con el permiso de YouTube', () async {
    await auth.start();
    await auth.signIn();
    expect(auth.status, AuthStatus.signedIn);
    expect(auth.user!.id, testUser.id);
    expect(auth.error, isNull);
  });

  test('cancelar el inicio de sesión vuelve a la pantalla con un aviso', () async {
    gateway.signInError = const AppError(AppErrorKind.signInCancelled);
    await auth.start();
    await auth.signIn();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error!.message, 'Cancelaste el inicio de sesión.');
  });

  test('rechazar el permiso de YouTube no inicia la sesión', () async {
    gateway.interactiveToken = null;
    await auth.start();
    await auth.signIn();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error!.kind, AppErrorKind.missingPermissions);
  });

  test('sin configuración de Google lo dice en lugar de fingir un inicio de sesión', () async {
    gateway.initError = const AppError(AppErrorKind.authNotConfigured);
    await auth.start();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error!.kind, AppErrorKind.authNotConfigured);
    await auth.signIn();
    expect(auth.status, AuthStatus.signedOut);
  });

  test('recupera la sesión guardada', () async {
    gateway.restored = testUser;
    await auth.start();
    expect(auth.status, AuthStatus.signedIn);
    expect(auth.offline, isFalse);
  });

  test('si la sesión guardada ya no sirve, avisa que expiró', () async {
    await auth.start();
    await auth.signIn(); // Queda guardada la cuenta.
    final again = AuthService(gateway..restored = null);
    await again.start();
    expect(again.status, AuthStatus.signedOut);
    expect(again.error!.message, 'Tu sesión ha expirado. Inicia sesión nuevamente.');
  });

  test('cuenta recuperada sin el permiso de YouTube: se pide el permiso y entra', () async {
    gateway
      ..restored = testUser
      ..silentTokens = [null];
    await auth.start();
    expect(auth.status, AuthStatus.signedIn);
    expect(auth.user!.id, testUser.id);
  });

  test('cuenta recuperada y permiso rechazado: queda fuera, sin entrar sin conexión', () async {
    await auth.start();
    await auth.signIn();
    // Hay una cuenta conocida, pero rechazar el permiso no debe abrir el modo sin conexión.
    final again = AuthService(gateway
      ..restored = testUser
      ..silentTokens = [null]
      ..tokenError = null
      ..interactiveToken = null);
    await again.start();
    expect(again.status, AuthStatus.signedOut);
    expect(again.error!.kind, AppErrorKind.missingPermissions);
    expect(again.offline, isFalse);
  });

  test('sin conexión entra con la cuenta conocida y los datos guardados', () async {
    await auth.start();
    await auth.signIn();
    final offline = AuthService(gateway..restoreError = const AppError(AppErrorKind.signInFailed));
    await offline.start();
    expect(offline.status, AuthStatus.signedIn);
    expect(offline.offline, isTrue);
    expect(offline.user!.id, testUser.id);
    // Pedir un token sin red da un error de red, no cierra la sesión.
    await expectLater(
      offline.accessToken(),
      throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.network)),
    );
    expect(offline.status, AuthStatus.signedIn);
    // Al volver la red, se recupera de verdad.
    gateway
      ..restoreError = null
      ..restored = testUser;
    expect(await offline.accessToken(), isNotEmpty);
    expect(offline.offline, isFalse);
  });

  test('renovar el token: se descarta el viejo y llega uno nuevo', () async {
    gateway.silentTokens = ['silencioso', 'viejo', 'nuevo'];
    gateway.restored = testUser;
    await auth.start(); // Usa 'silencioso'.
    final first = await auth.accessToken();
    expect(first, 'viejo');
    await auth.invalidate(first);
    expect(gateway.invalidated, ['viejo']);
    expect(await auth.accessToken(), 'nuevo');
  });

  test('si ya no se puede obtener un token, la sesión expira', () async {
    gateway
      ..restored = testUser
      ..silentTokens = ['silencioso', null];
    await auth.start();
    await expectLater(
      auth.accessToken(),
      throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.sessionExpired)),
    );
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error!.kind, AppErrorKind.sessionExpired);
  });

  test('YouTube rechaza también el token nuevo: la sesión expira', () async {
    gateway.restored = testUser;
    await auth.start();
    await auth.expireSession();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.error!.kind, AppErrorKind.sessionExpired);
  });

  test('cerrar sesión', () async {
    await auth.start();
    await auth.signIn();
    await auth.signOut();
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.user, isNull);
    expect(auth.error, isNull);
    expect(gateway.signedOut, isTrue);
    // Tras cerrar sesión a propósito, al volver no se avisa de una sesión expirada.
    final again = AuthService(gateway);
    await again.start();
    expect(again.error, isNull);
  });

  test('quitar la cuenta revoca el permiso y borra los datos de esa cuenta', () async {
    String? removed;
    auth.onAccountRemoved = (id) async => removed = id;
    await auth.start();
    await auth.signIn();
    await auth.removeAccount();
    expect(gateway.disconnected, isTrue);
    expect(removed, testUser.id);
    expect(auth.status, AuthStatus.signedOut);
  });

  test('sin sesión no entrega tokens', () async {
    await auth.start();
    expect(auth.accessToken(), throwsA(isA<AppError>()));
  });
}
