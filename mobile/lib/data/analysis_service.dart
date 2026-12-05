import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import 'auth_service.dart' show ApiException;

class WeekAnalysis {
  WeekAnalysis({this.summary, required this.risk, required this.keywords});

  final String? summary; // texto del LLM (null si no hubo)
  final String risk; // none | low | medium | high
  final List<String> keywords;

  bool get needsSupport => risk == 'medium' || risk == 'high';

  factory WeekAnalysis.fromJson(Map<String, dynamic> j) {
    final s = (j['summary'] as String?)?.trim();
    return WeekAnalysis(
      summary: (s == null || s.isEmpty) ? null : s,
      risk: (j['risk'] ?? 'none').toString(),
      keywords: ((j['keywords'] ?? []) as List).map((e) => e.toString()).toList(),
    );
  }
}

class AnalysisService {
  final String _base = '${ApiConfig.baseUrl}/api/analysis';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const _tokenKey = 'mindflow_token';

  Future<WeekAnalysis> week() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      throw ApiException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    try {
      final res = await http
          .get(Uri.parse('$_base/week'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 25)); // el LLM puede tardar unos segundos
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException('No se pudo cargar el análisis');
      }
      return WeekAnalysis.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('El análisis tardó demasiado');
    } catch (e) {
      debugPrint('API ERROR -> $_base : $e');
      throw ApiException('No se pudo conectar con el servidor');
    }
  }
}