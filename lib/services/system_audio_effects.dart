import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Efectos de sonido del sistema (en Samsung, SoundAlive): se registran las
/// sesiones de audio de la app para que el teléfono les aplique sus efectos, y
/// se puede abrir su panel. En algunos teléfonos el ecualizador estándar de
/// Android deja mudo el Bluetooth, pero el del sistema funciona ahí.
class SystemAudioEffects {
  SystemAudioEffects._();

  static const _channel = MethodChannel('musicplayer/audio_effects');

  /// Las llamadas pueden llegar antes de que la pantalla registre el canal
  /// (al arrancar) o sin pantalla (Android Auto): se reintenta unas veces.
  static Future<T?> _call<T>(String method, [Map<String, Object?>? args, int retries = 0]) async {
    if (!Platform.isAndroid) return null;
    for (var attempt = 0;; attempt++) {
      try {
        return await _channel.invokeMethod<T>(method, args);
      } on MissingPluginException {
        if (attempt >= retries) return null;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      } on PlatformException catch (e) {
        debugPrint('Efectos del sistema ($method): $e');
        return null;
      }
    }
  }

  /// Si el teléfono tiene un panel de efectos de sonido que se pueda abrir.
  static Future<bool> hasPanel() async => await _call<bool>('hasPanel', null, 4) ?? false;

  /// Avisa al sistema que [session] reproduce música (para aplicarle sus efectos).
  static Future<void> openSession(int session) => _call<bool>('openSession', {'session': session}, 10);

  static Future<void> closeSession(int session) => _call<bool>('closeSession', {'session': session});

  /// Abre el ecualizador del sistema para [session]. Devuelve false si no hay.
  static Future<bool> openPanel(int? session) async =>
      await _call<bool>('openPanel', {'session': session ?? 0}) ?? false;
}
