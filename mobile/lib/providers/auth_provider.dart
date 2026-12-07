import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../data/auth_service.dart';
import '../data/google_auth.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthProvider extends ChangeNotifier {
  final AuthService _service = AuthService();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'mindflow_token';

  AuthStatus status = AuthStatus.unknown;
  AppUser? user;
  bool isLoading = false;
  String? error;

  /// Se llama al abrir la app: si hay token guardado, lo valida con el backend.
  Future<void> init() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      status = AuthStatus.unauthenticated;
      notifyListeners();
      return;
    }
    try {
      user = await _service.me(token);
      status = AuthStatus.authenticated;
    } catch (_) {
      await _storage.delete(key: _tokenKey);
      status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<bool> login(String email, String password) {
    return _run(() => _service.login(email: email, password: password));
  }

    /// Entrar o crear cuenta con Google. false = canceló o hubo error (ver `error`).
  Future<bool> signInWithGoogle() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final idToken = await GoogleAuth.getIdToken();
      if (idToken == null) return false; // cerró la ventana de Google
      final result = await _service.googleLogin(idToken);
      await _storage.write(key: _tokenKey, value: result.token);
      user = result.user;
      status = AuthStatus.authenticated;
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String displayName,
    required String email,
    required String password,
    required String phone,
    required bool allowAiAnalysis,
    required String contactName,
    required String contactPhone,
    required String contactRelation,
  }) {
    return _run(() => _service.register(
          email: email,
          password: password,
          phone: phone,
          displayName: displayName,
          allowAiAnalysis: allowAiAnalysis,
          contactName: contactName,
          contactPhone: contactPhone,
          contactRelation: contactRelation,
        ));
  }

  Future<void> logout() async {
    await _storage.delete(key: _tokenKey);
    await GoogleAuth.signOut(); // para que la próxima vez te deje elegir cuenta
    user = null;
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }

    /// Vuelve a pedir tus datos al servidor (por ejemplo, tras cambiar tu nombre)
  /// y avisa a todas las pantallas que muestran al usuario.
  Future<void> refreshUser() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) return;
    try {
      user = await _service.me(token);
      notifyListeners();
    } catch (_) {
      // Si falla, nos quedamos con los datos que ya teníamos.
    }
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  Future<bool> _run(Future<AuthResult> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final result = await action();
      await _storage.write(key: _tokenKey, value: result.token);
      user = result.user;
      status = AuthStatus.authenticated;
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

    /// true = libre, false = ya existe, null = no se pudo comprobar (error de red).
  Future<bool?> isEmailAvailable(String email) async {
    error = null;
    try {
      return await _service.isEmailAvailable(email);
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    }
  }

    Future<bool> requestPasswordReset(String email) {
    return _runSimple(() => _service.requestPasswordReset(email));
  }

  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _runSimple(() => _service.resetPassword(
          email: email,
          code: code,
          newPassword: newPassword,
        ));
  }

  /// Como _run, pero para acciones que no inician sesión.
  Future<bool> _runSimple(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
