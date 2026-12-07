import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Controla el tema claro/oscuro de toda la aplicación.
///
/// Se usa una única instancia para que las paletas de las pantallas puedan
/// consultar el modo actual sin reconstruir manualmente cada color.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  factory ThemeController() => instance;

  static const _key = 'mindflow_theme_dark';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  bool _isDark = false;

  bool get isDark => _isDark;

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key);
      final dark = raw == 'true';
      if (dark != _isDark) {
        _isDark = dark;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('No se pudo cargar el tema: $e');
    }
  }

  Future<void> setDark(bool value) async {
    if (_isDark == value) return;
    _isDark = value;
    notifyListeners();
    try {
      await _storage.write(key: _key, value: value.toString());
    } catch (e) {
      debugPrint('No se pudo guardar el tema: $e');
    }
  }
}
