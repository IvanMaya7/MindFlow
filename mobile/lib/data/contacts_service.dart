import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import 'auth_service.dart' show ApiException;

class TrustedContact {
  TrustedContact({
    required this.id,
    required this.name,
    required this.phone,
    required this.relation,
  });

  final String id;
  final String name;
  final String phone;
  final String relation;

  factory TrustedContact.fromJson(Map<String, dynamic> j) => TrustedContact(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        relation: (j['relation'] ?? '').toString(),
      );
}

class ContactsService {
  final String _base = '${ApiConfig.baseUrl}/api/contacts';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'mindflow_token';
  static const _timeout = Duration(seconds: 15);

  Future<List<TrustedContact>> list() => _send('GET');

  Future<List<TrustedContact>> add(
          {required String name, required String phone, required String relation}) =>
      _send('POST', body: {'name': name, 'phone': phone, 'relation': relation});

  Future<List<TrustedContact>> update(String id,
          {required String name, required String phone, required String relation}) =>
      _send('PATCH',
          path: '/$id', body: {'name': name, 'phone': phone, 'relation': relation});

  Future<List<TrustedContact>> remove(String id) => _send('DELETE', path: '/$id');

  // Intenta sacar el mensaje de error que mandó el servidor
  String? _messageFrom(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) {
        final m = j['message'] ?? j['error'];
        if (m is String) return m;
        if (m is Map && m['message'] is String) return m['message'] as String;
      }
    } catch (_) {}
    return null;
  }

  Future<List<TrustedContact>> _send(String method,
      {String path = '', Map<String, String>? body}) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      throw ApiException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    final uri = Uri.parse('$_base$path');
    final headers = {
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    try {
      final http.Response res;
      switch (method) {
        case 'POST':
          res = await http.post(uri, headers: headers, body: jsonEncode(body)).timeout(_timeout);
        case 'PATCH':
          res = await http.patch(uri, headers: headers, body: jsonEncode(body)).timeout(_timeout);
        case 'DELETE':
          res = await http.delete(uri, headers: headers).timeout(_timeout);
        default:
          res = await http.get(uri, headers: headers).timeout(_timeout);
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(_messageFrom(res.body) ?? 'No se pudo completar la acción');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return (json['contacts'] as List)
          .map((e) => TrustedContact.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('El servidor tardó demasiado en responder');
    } catch (e) {
      debugPrint('API ERROR -> $uri : $e');
      throw ApiException('No se pudo conectar con el servidor');
    }
  }
}