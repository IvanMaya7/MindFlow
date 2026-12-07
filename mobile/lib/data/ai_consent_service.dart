import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import 'auth_service.dart' show ApiException;

class AiConsentService {
  final String _base = '${ApiConfig.baseUrl}/api/ai-consent';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'mindflow_token';
  static const _timeout = Duration(seconds: 15);

  Future<bool> get() => _call('GET');
  Future<bool> set(bool value) => _call('PUT', value: value);

  Future<bool> _call(String method, {bool? value}) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      throw ApiException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    final headers = {
      'Authorization': 'Bearer $token',
      if (value != null) 'Content-Type': 'application/json',
    };
    try {
      final uri = Uri.parse(_base);
      final res = method == 'PUT'
          ? await http
              .put(uri, headers: headers, body: jsonEncode({'allowAiAnalysis': value}))
              .timeout(_timeout)
          : await http.get(uri, headers: headers).timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException('No se pudo guardar tu preferencia');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return json['allowAiAnalysis'] == true;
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