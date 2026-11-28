import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import 'auth_service.dart' show ApiException;

class ProfileService {
  final String _base = '${ApiConfig.baseUrl}/api/profile';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'mindflow_token';

  /// Guarda el nuevo nombre y devuelve el que quedó en el servidor.
  Future<String> updateDisplayName(String name) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      throw ApiException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    try {
      final res = await http
          .patch(
            Uri.parse(_base),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'displayName': name}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException('No se pudo actualizar tu perfil');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return (json['user']['displayName'] ?? name).toString();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('El servidor tardó demasiado en responder');
    } catch (e) {
      debugPrint('API ERROR -> $_base : $e');
      throw ApiException('No se pudo conectar con el servidor');
    }
  }
}