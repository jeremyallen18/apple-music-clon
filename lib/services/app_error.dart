import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Tipos de error que la app distingue. Cada uno tiene un mensaje en español
/// para el usuario; los detalles técnicos nunca se muestran.
enum AppErrorKind {
  // Autenticación
  signInCancelled,
  signInFailed,
  sessionExpired,
  missingPermissions,
  authUnavailable,
  authNotConfigured,

  // Biblioteca y API
  network,
  quotaExceeded,
  notFound,
  libraryUnavailable,
  partialSync,
  server,

  // Reproducción
  invalidVideo,
  videoUnavailable,
  embeddingDisabled,
  playerFailed,

  unknown,
}

/// Error con un mensaje listo para mostrar. [detail] queda solo para el
/// registro de depuración y no debe contener tokens ni respuestas completas.
class AppError implements Exception {
  const AppError(this.kind, {this.detail});

  final AppErrorKind kind;
  final String? detail;

  /// Mensaje en español para el usuario.
  String get message => switch (kind) {
        AppErrorKind.signInCancelled => 'Cancelaste el inicio de sesión.',
        AppErrorKind.signInFailed => 'No se pudo iniciar sesión con Google. Inténtalo de nuevo.',
        AppErrorKind.sessionExpired => 'Tu sesión ha expirado. Inicia sesión nuevamente.',
        AppErrorKind.missingPermissions =>
          'Falta autorizar el acceso a tu cuenta de YouTube. Inicia sesión y acepta los permisos.',
        AppErrorKind.authUnavailable =>
          'El servicio de inicio de sesión de Google no está disponible en este teléfono.',
        AppErrorKind.authNotConfigured => 'Esta versión de la app no tiene configurada la conexión con Google.',
        AppErrorKind.network => 'No se pudo conectar con YouTube. Revisa tu conexión a internet.',
        AppErrorKind.quotaExceeded => 'Se alcanzó el límite diario de consultas a YouTube. Inténtalo más tarde.',
        AppErrorKind.notFound => 'No se encontró el contenido solicitado.',
        AppErrorKind.libraryUnavailable => 'No se pudo cargar tu biblioteca.',
        AppErrorKind.partialSync => 'Solo se pudo actualizar una parte de tu biblioteca.',
        AppErrorKind.server => 'YouTube no respondió correctamente. Inténtalo más tarde.',
        AppErrorKind.invalidVideo => 'Esta canción no tiene un video válido.',
        AppErrorKind.videoUnavailable => 'Esta canción no está disponible para reproducirse.',
        AppErrorKind.embeddingDisabled => 'El dueño de este video no permite reproducirlo fuera de YouTube.',
        AppErrorKind.playerFailed => 'No se pudo iniciar el reproductor de YouTube.',
        AppErrorKind.unknown => 'Ocurrió un error inesperado.',
      };

  /// La sesión ya no sirve y hay que volver a iniciar sesión.
  bool get requiresSignIn => kind == AppErrorKind.sessionExpired || kind == AppErrorKind.missingPermissions;

  /// Convierte cualquier excepción en un [AppError].
  static AppError from(Object error) => switch (error) {
        AppError() => error,
        SocketException() ||
        TimeoutException() ||
        HttpException() ||
        http.ClientException() =>
          AppError(AppErrorKind.network, detail: '${error.runtimeType}'),
        _ => AppError(AppErrorKind.unknown, detail: '${error.runtimeType}'),
      };

  @override
  String toString() => 'AppError($kind${detail == null ? '' : ': $detail'})';
}
