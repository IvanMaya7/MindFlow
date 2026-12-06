import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../core/google_config.dart';
import 'auth_service.dart' show ApiException;

/// Pide a Google la identidad del usuario y devuelve su idToken.
class GoogleAuth {
  static bool _ready = false;

  /// Devuelve null si la persona cerró la ventana de Google sin elegir cuenta.
  static Future<String?> getIdToken() async {
    try {
      if (!_ready) {
        await GoogleSignIn.instance.initialize(serverClientId: kGoogleWebClientId);
        _ready = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw ApiException('Google no devolvió tu identidad. Inténtalo de nuevo.');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      debugPrint('GOOGLE SIGN-IN -> ${e.code} : ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw ApiException(
          'No se pudo iniciar sesión con Google. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  static Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Si falla, no pasa nada: solo se recordaría la cuenta elegida.
    }
  }
}