import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/youtube_user.dart';
import '../app_error.dart';
import 'google_auth_gateway.dart';

/// Entrega tokens de acceso al cliente de la API sin que este sepa cómo se obtienen.
abstract class AccessTokenProvider {
  /// Token vigente. Lanza [AppError] si la sesión ya no sirve.
  Future<String> accessToken();

  /// YouTube rechazó [token]: se descarta para pedir uno nuevo.
  Future<void> invalidate(String token);
}

enum AuthStatus {
  /// Revisando si hay una sesión guardada.
  starting,
  signedOut,

  /// El selector de cuentas o la pantalla de permisos está abierta.
  signingIn,
  signedIn,
}

/// Estado de la sesión con Google. Solo identifica al usuario y entrega
/// tokens; la biblioteca la sincroniza LibrarySyncService.
class AuthService extends ChangeNotifier implements AccessTokenProvider {
  AuthService(this._gateway);

  final GoogleAuthGateway _gateway;

  static const _lastUserKey = 'youtube_last_user';

  AuthStatus get status => _status;
  AuthStatus _status = AuthStatus.starting;

  YouTubeUser? get user => _user;
  YouTubeUser? _user;

  /// Último error para mostrar en la pantalla de inicio de sesión.
  AppError? get error => _error;
  AppError? _error;

  /// La sesión se recuperó de lo guardado sin poder hablar con Google (sin
  /// conexión): se muestran los datos guardados hasta que vuelva la red.
  bool get offline => _offline;
  bool _offline = false;

  bool _initialized = false;

  /// Al quitar la cuenta, se borran sus datos guardados (lo asigna main).
  Future<void> Function(String accountId)? onAccountRemoved;

  /// Prepara el SDK y recupera la sesión anterior, si la hay.
  Future<void> start() async {
    try {
      await _gateway.initialize();
      _initialized = true;
    } catch (e) {
      _setSignedOut(AppError.from(e));
      return;
    }
    final saved = await _loadLastUser();
    try {
      final user = await _gateway.restore();
      if (user == null) {
        _setSignedOut(saved == null ? null : const AppError(AppErrorKind.sessionExpired));
        return;
      }
      final token = await _gateway.accessToken(interactive: false);
      if (token == null) {
        // La cuenta ya está elegida (Android a veces muestra el selector al abrir la app),
        // pero falta aceptar el permiso de YouTube: se muestra esa pantalla.
        await _authorize(user);
        return;
      }
      await _setSignedIn(user);
    } catch (e) {
      final error = AppError.from(e);
      // Sin conexión, pero con una cuenta conocida: se entra con los datos guardados.
      if (saved != null && error.kind != AppErrorKind.authNotConfigured) {
        _user = saved;
        _offline = true;
        _status = AuthStatus.signedIn;
        notifyListeners();
      } else {
        _setSignedOut(error);
      }
    }
  }

  /// Inicia sesión con el selector de cuentas y pide el permiso de YouTube.
  Future<void> signIn() async {
    if (_status == AuthStatus.signingIn) return;
    _status = AuthStatus.signingIn;
    _error = null;
    notifyListeners();
    try {
      if (!_initialized) {
        await _gateway.initialize();
        _initialized = true;
      }
      final user = await _gateway.signIn();
      await _authorize(user);
    } catch (e) {
      _setSignedOut(AppError.from(e));
    }
  }

  /// Pide el permiso de YouTube, mostrando la pantalla de Google si hace falta.
  /// Un rechazo deja la sesión cerrada con su mensaje; no lanza.
  Future<void> _authorize(YouTubeUser user) async {
    if (_status != AuthStatus.signingIn) {
      _status = AuthStatus.signingIn;
      notifyListeners();
    }
    try {
      final token = await _gateway.accessToken(interactive: true);
      if (token == null) throw const AppError(AppErrorKind.missingPermissions);
      await _setSignedIn(user);
    } catch (e) {
      _setSignedOut(AppError.from(e));
    }
  }

  @override
  Future<String> accessToken() async {
    if (_status != AuthStatus.signedIn) throw const AppError(AppErrorKind.sessionExpired);
    final AppError? failure = await _ensureOnline();
    if (failure != null) {
      if (failure.requiresSignIn) _setSignedOut(failure);
      throw failure;
    }
    String? token;
    try {
      token = await _gateway.accessToken(interactive: false);
    } catch (e) {
      final error = AppError.from(e);
      if (error.requiresSignIn) _setSignedOut(error);
      throw error;
    }
    if (token == null) {
      const error = AppError(AppErrorKind.sessionExpired);
      _setSignedOut(error);
      throw error;
    }
    return token;
  }

  /// Si la sesión se recuperó sin conexión, intenta recuperarla de verdad
  /// ahora que hace falta la red. Devuelve el error, o null si ya está en línea.
  Future<AppError?> _ensureOnline() async {
    if (!_offline) return null;
    final YouTubeUser? user;
    try {
      user = await _gateway.restore();
    } catch (e) {
      final error = AppError.from(e);
      if (error.requiresSignIn) return error;
      // Sigue sin conexión: se conservan la sesión y los datos guardados.
      return AppError(AppErrorKind.network, detail: error.kind.name);
    }
    if (user == null) return const AppError(AppErrorKind.sessionExpired);
    _offline = false;
    notifyListeners();
    return null;
  }

  @override
  Future<void> invalidate(String token) => _gateway.invalidateToken(token);

  /// Llamado cuando YouTube rechaza también un token nuevo.
  Future<void> expireSession() async => _setSignedOut(const AppError(AppErrorKind.sessionExpired));

  /// Cierra la sesión. Los datos guardados de la cuenta se conservan en el
  /// teléfono, separados por cuenta, para la próxima vez.
  Future<void> signOut() async {
    try {
      await _gateway.signOut();
    } catch (e) {
      debugPrint('No se pudo cerrar la sesión de Google: $e');
    }
    await _clearLastUser();
    _setSignedOut(null);
  }

  /// Revoca los permisos y borra los datos guardados de la cuenta.
  Future<void> removeAccount() async {
    final id = _user?.id;
    try {
      await _gateway.disconnect();
    } catch (e) {
      debugPrint('No se pudieron revocar los permisos: $e');
    }
    if (id != null) await onAccountRemoved?.call(id);
    await _clearLastUser();
    _setSignedOut(null);
  }

  Future<void> _setSignedIn(YouTubeUser user) async {
    _user = user;
    _error = null;
    _offline = false;
    _status = AuthStatus.signedIn;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastUserKey, jsonEncode(user.toJson()));
    } catch (e) {
      debugPrint('No se pudo guardar la cuenta: $e');
    }
  }

  void _setSignedOut(AppError? error) {
    _user = null;
    _offline = false;
    _error = error;
    _status = AuthStatus.signedOut;
    notifyListeners();
  }

  Future<YouTubeUser?> _loadLastUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastUserKey);
      return raw == null ? null : YouTubeUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearLastUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastUserKey);
    } catch (_) {}
  }
}
