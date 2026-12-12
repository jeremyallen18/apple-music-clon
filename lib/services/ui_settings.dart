import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias de la interfaz que no son animaciones. Se guardan entre sesiones.
class UiSettings extends ChangeNotifier {
  UiSettings({SharedPreferences? prefs}) : _prefs = prefs;

  static const _playerLyricsKey = 'player_lyrics';
  static const _themeKey = 'theme_mode';
  static const _nameKey = 'user_name';

  SharedPreferences? _prefs;
  bool _playerLyrics = true;
  ThemeMode _themeMode = ThemeMode.system;
  String _name = '';

  /// Mostrar la letra sincronizada en el reproductor, entre la portada y el título.
  bool get playerLyrics => _playerLyrics;

  /// Claro, oscuro o el del sistema. El reproductor y la letra siempre son oscuros.
  ThemeMode get themeMode => _themeMode;

  /// Nombre para el saludo de Inicio; vacío si el usuario no lo escribió.
  String get name => _name;

  Future<void> load() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    _playerLyrics = prefs.getBool(_playerLyricsKey) ?? true;
    _themeMode = ThemeMode.values.where((m) => m.name == prefs.getString(_themeKey)).firstOrNull ?? ThemeMode.system;
    _name = prefs.getString(_nameKey) ?? '';
    notifyListeners();
  }

  void setPlayerLyrics(bool value) {
    _playerLyrics = value;
    _prefs?.setBool(_playerLyricsKey, value);
    notifyListeners();
  }

  void setThemeMode(ThemeMode value) {
    _themeMode = value;
    _prefs?.setString(_themeKey, value.name);
    notifyListeners();
  }

  void setName(String value) {
    _name = value.trim();
    _prefs?.setString(_nameKey, _name);
    notifyListeners();
  }
}

/// Instancia única para toda la app. Se carga en main().
final uiSettings = UiSettings();
