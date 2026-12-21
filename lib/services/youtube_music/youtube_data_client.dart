import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app_error.dart';
import '../authentication/auth_service.dart';

/// Cliente HTTP de la YouTube Data API v3 (la API oficial). Agrega el token,
/// recorre las páginas y traduce los errores a [AppError]. No sabe nada de
/// modelos: devuelve el JSON tal cual (eso lo hace YouTubeMusicService).
///
/// Nunca registra tokens ni respuestas completas.
class YouTubeDataClient {
  YouTubeDataClient(this._tokens, {http.Client? httpClient, this.onSessionRejected})
      : _http = httpClient ?? http.Client();

  final AccessTokenProvider _tokens;
  final http.Client _http;

  /// YouTube rechazó también un token recién pedido: la sesión ya no sirve.
  final Future<void> Function()? onSessionRejected;

  static const _host = 'www.googleapis.com';
  static const _timeout = Duration(seconds: 20);

  /// Página más grande que permite la API.
  static const maxPageSize = 50;

  /// GET a `youtube/v3/[resource]`. Si el token vencido es rechazado, lo
  /// descarta y reintenta una vez con uno nuevo.
  Future<Map<String, dynamic>> get(String resource, Map<String, String> params) async {
    final uri = Uri.https(_host, '/youtube/v3/$resource', params);
    var token = await _tokens.accessToken();
    var response = await _send(uri, token);
    if (response.statusCode == 401) {
      await _tokens.invalidate(token);
      token = await _tokens.accessToken();
      response = await _send(uri, token);
      if (response.statusCode == 401) {
        await onSessionRejected?.call();
        throw const AppError(AppErrorKind.sessionExpired, detail: 'HTTP 401');
      }
    }
    if (response.statusCode != 200) throw _errorFor(resource, response);
    try {
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      throw const AppError(AppErrorKind.server, detail: 'JSON inválido');
    }
  }

  /// Todos los `items` de un recurso paginado, hasta [maxItems].
  /// Si falla una página, lanza el error: no se devuelven listas a medias como si estuvieran completas.
  Future<List<Map<String, dynamic>>> getAll(
    String resource,
    Map<String, String> params, {
    int maxItems = 5000,
  }) async {
    final items = <Map<String, dynamic>>[];
    String? pageToken;
    do {
      final page = await get(resource, {
        ...params,
        'maxResults': '$maxPageSize',
        if (pageToken != null) 'pageToken': pageToken,
      });
      for (final item in page['items'] as List? ?? const []) {
        items.add(item as Map<String, dynamic>);
      }
      pageToken = page['nextPageToken'] as String?;
    } while (pageToken != null && items.length < maxItems);
    return items.length > maxItems ? items.sublist(0, maxItems) : items;
  }

  Future<http.Response> _send(Uri uri, String token) async {
    try {
      return await _http.get(uri, headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      }).timeout(_timeout);
    } catch (e) {
      throw AppError.from(e);
    }
  }

  static AppError _errorFor(String resource, http.Response response) {
    final reason = _reason(response);
    // Solo el recurso, el código y el motivo: nada de la respuesta ni del token.
    debugPrint('YouTube Data API $resource: HTTP ${response.statusCode} ${reason ?? ''}');
    final detail = 'HTTP ${response.statusCode} ${reason ?? ''}'.trim();
    return switch ((response.statusCode, reason)) {
      (403, 'quotaExceeded' || 'dailyLimitExceeded' || 'rateLimitExceeded' || 'userRateLimitExceeded') =>
        AppError(AppErrorKind.quotaExceeded, detail: detail),
      (403, 'insufficientPermissions' || 'accessNotConfigured' || 'forbidden') =>
        AppError(AppErrorKind.missingPermissions, detail: detail),
      (404, _) => AppError(AppErrorKind.notFound, detail: detail),
      (403, _) => AppError(AppErrorKind.missingPermissions, detail: detail),
      (>= 500, _) => AppError(AppErrorKind.server, detail: detail),
      _ => AppError(AppErrorKind.server, detail: detail),
    };
  }

  /// El motivo (`error.errors[0].reason`) que da la API, si lo hay.
  static String? _reason(http.Response response) {
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final errors = (json['error'] as Map?)?['errors'] as List?;
      if (errors != null && errors.isNotEmpty) return (errors.first as Map)['reason'] as String?;
      return ((json['error'] as Map?)?['status']) as String?;
    } catch (_) {
      return null;
    }
  }

  void close() => _http.close();
}
