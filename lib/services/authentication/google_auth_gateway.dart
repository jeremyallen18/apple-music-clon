import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../models/youtube_user.dart';
import '../app_error.dart';

/// Permiso de solo lectura sobre la cuenta de YouTube: listas, "Me gusta" y suscripciones.
const kYouTubeScopes = ['https://www.googleapis.com/auth/youtube.readonly'];

/// ID del cliente OAuth de tipo "Aplicación web" del proyecto de Google Cloud.
/// En Android, Credential Manager lo exige como `serverClientId`. No es un
/// secreto, pero se entrega al compilar para no dejarlo en el repositorio:
/// `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` (ver README).
const kGoogleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// Lo que la app necesita del inicio de sesión de Google. Separado de
/// [AuthService] para poder probarlo sin los servicios de Google.
abstract class GoogleAuthGateway {
  /// Prepara el SDK. Lanza [AppError] si falta configuración.
  Future<void> initialize();

  /// Recupera la sesión guardada sin mostrar nada. Null si no hay.
  Future<YouTubeUser?> restore();

  /// Muestra el selector de cuentas de Google.
  Future<YouTubeUser> signIn();

  /// Token de acceso para [kYouTubeScopes]. Con [interactive] puede mostrar la
  /// pantalla de permisos; sin él devuelve null si haría falta mostrarla.
  Future<String?> accessToken({required bool interactive});

  /// Descarta un token que YouTube rechazó, para que el próximo sea nuevo.
  Future<void> invalidateToken(String token);

  Future<void> signOut();

  /// Cierra la sesión y revoca los permisos otorgados a la app.
  Future<void> disconnect();
}

/// [GoogleAuthGateway] con el paquete google_sign_in (Credential Manager en Android).
/// Los tokens los guarda y renueva Google Play Services; la app no los almacena.
class GoogleSignInGateway implements GoogleAuthGateway {
  GoogleSignInGateway({this.serverClientId = kGoogleServerClientId});

  final String serverClientId;
  final _signIn = GoogleSignIn.instance;
  GoogleSignInAccount? _account;

  @override
  Future<void> initialize() async {
    if (serverClientId.isEmpty) throw const AppError(AppErrorKind.authNotConfigured);
    try {
      await _signIn.initialize(serverClientId: serverClientId);
    } on GoogleSignInException catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<YouTubeUser?> restore() async {
    try {
      final account = await _signIn.attemptLightweightAuthentication();
      _account = account;
      return account == null ? null : _user(account);
    } on GoogleSignInException catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<YouTubeUser> signIn() async {
    try {
      final account = await _signIn.authenticate(scopeHint: kYouTubeScopes);
      _account = account;
      return _user(account);
    } on GoogleSignInException catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<String?> accessToken({required bool interactive}) async {
    final client = (_account ?? (throw const AppError(AppErrorKind.sessionExpired))).authorizationClient;
    try {
      final authz = interactive
          ? await client.authorizeScopes(kYouTubeScopes)
          : await client.authorizationForScopes(kYouTubeScopes);
      return authz?.accessToken;
    } on GoogleSignInException catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<void> invalidateToken(String token) async {
    await _account?.authorizationClient.clearAuthorizationToken(accessToken: token);
  }

  @override
  Future<void> signOut() async {
    _account = null;
    await _signIn.signOut();
  }

  @override
  Future<void> disconnect() async {
    _account = null;
    await _signIn.disconnect();
  }

  static YouTubeUser _user(GoogleSignInAccount a) =>
      YouTubeUser(id: a.id, email: a.email, displayName: a.displayName, photoUrl: a.photoUrl);

  static AppError _map(GoogleSignInException e) {
    // Solo el código: la descripción puede traer datos de la cuenta.
    debugPrint('Google Sign-In: ${e.code.name}');
    return switch (e.code) {
      GoogleSignInExceptionCode.canceled => const AppError(AppErrorKind.signInCancelled),
      GoogleSignInExceptionCode.interrupted ||
      GoogleSignInExceptionCode.uiUnavailable ||
      GoogleSignInExceptionCode.userMismatch =>
        AppError(AppErrorKind.signInFailed, detail: e.code.name),
      GoogleSignInExceptionCode.clientConfigurationError =>
        AppError(AppErrorKind.authNotConfigured, detail: e.code.name),
      GoogleSignInExceptionCode.providerConfigurationError =>
        AppError(AppErrorKind.authUnavailable, detail: e.code.name),
      _ => AppError(AppErrorKind.signInFailed, detail: e.code.name),
    };
  }
}
