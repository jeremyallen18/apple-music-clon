import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Grupos de animaciones que el usuario puede apagar por separado.
enum AnimationKind {
  background('Fondo animado', 'Colores de la portada que se mueven detrás del reproductor y la letra'),
  artwork('Portada', 'Se encoge en pausa, rebota al cambiar y se inclina al deslizarla'),
  controls('Botones y textos', 'Botones que se encogen al tocarlos, íconos que cambian de forma, títulos que entran'),
  lyrics('Letra', 'La línea que suena crece, las demás se atenúan y la letra se desplaza suave'),
  screens('Pantallas', 'Abrir y cerrar el reproductor, mini reproductor, opciones que se despliegan');

  const AnimationKind(this.label, this.description);
  final String label;
  final String description;
}

/// Qué animaciones están activas. Se guardan entre sesiones.
class AnimationSettings extends ChangeNotifier {
  AnimationSettings({SharedPreferences? prefs}) : _prefs = prefs;

  static const _allKey = 'anim_enabled';
  static String _key(AnimationKind k) => 'anim_${k.name}';

  SharedPreferences? _prefs;
  bool _enabled = true;
  final _kinds = {for (final k in AnimationKind.values) k: true};

  /// Interruptor general: apagado, no se anima nada.
  bool get enabled => _enabled;

  /// Lo que eligió el usuario para [kind], sin tener en cuenta el general.
  bool chosen(AnimationKind kind) => _kinds[kind]!;

  /// Si [kind] se debe animar ahora.
  bool allows(AnimationKind kind) => _enabled && _kinds[kind]!;

  /// [d] si [kind] está activa; si no, cero (el cambio es inmediato).
  Duration duration(AnimationKind kind, Duration d) => allows(kind) ? d : Duration.zero;

  Future<void> load() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_allKey) ?? true;
    for (final k in AnimationKind.values) {
      _kinds[k] = prefs.getBool(_key(k)) ?? true;
    }
    notifyListeners();
  }

  void setEnabled(bool value) {
    _enabled = value;
    _prefs?.setBool(_allKey, value);
    notifyListeners();
  }

  void setKind(AnimationKind kind, bool value) {
    _kinds[kind] = value;
    _prefs?.setBool(_key(kind), value);
    notifyListeners();
  }
}

/// Instancia única para toda la app. Se carga en main().
final animations = AnimationSettings();
