import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Tipo de consultorio o profesional de salud mental encontrado.
enum SpecialistKind {
  psychologist('Psicología'),
  psychiatrist('Psiquiatría'),
  psychotherapist('Psicoterapia'),
  clinic('Consultorio'),
  hospital('Hospital'),
  support('Apoyo mental'),
  other('Especialista');

  const SpecialistKind(this.label);

  final String label;
}

/// Un consultorio o profesional de salud mental cercano al usuario.
class SpecialistPlace {
  const SpecialistPlace({
    required this.id,
    required this.name,
    required this.point,
    required this.kind,
    required this.distanceMeters,
    this.address,
    this.phone,
    this.website,
    this.openingHours,
  });

  final String id;
  final String name;
  final LatLng point;
  final SpecialistKind kind;
  final double distanceMeters;
  final String? address;
  final String? phone;
  final String? website;
  final String? openingHours;

  String get distanceLabel {
    if (distanceMeters < 950) {
      return '${distanceMeters.round()} m';
    }
    final km = distanceMeters / 1000;
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
  }
}

/// Busca consultorios de salud mental en OpenStreetMap.
///
/// Se usa Overpass (etiquetas de salud mental) y, si el servicio no responde,
/// la API Photon como respaldo. Ambas son gratuitas y no requieren API key.
/// Los resultados se guardan en memoria para no repetir consultas al mover
/// ligeramente el mapa o volver a abrir la pantalla.
class SpecialistService {
  SpecialistService._();

  static final SpecialistService instance = SpecialistService._();

  static const _userAgent =
      'MindFlow/1.0 (com.example.mobile; app de bienestar emocional)';
  static const _timeout = Duration(seconds: 12);
  static const _cacheTtl = Duration(minutes: 15);

  static const _overpassEndpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  final Map<String, _CacheEntry> _cache = {};
  Future<List<SpecialistPlace>>? _inFlight;
  String? _inFlightKey;
  DateTime? _overpassRetryAfter;

  /// Devuelve solo los consultorios dentro de [radiusMeters] del centro.
  Future<List<SpecialistPlace>> nearby({
    required LatLng center,
    required double radiusMeters,
  }) async {
    final key =
        '${center.latitude.toStringAsFixed(3)},'
        '${center.longitude.toStringAsFixed(3)},'
        '${radiusMeters.round()}';

    final cached = _cache[key];
    if (cached != null && cached.isFresh) return cached.places;

    if (_inFlight != null && _inFlightKey == key) return _inFlight!;

    final future = _fetch(center, radiusMeters);
    _inFlight = future;
    _inFlightKey = key;

    try {
      final places = await future;
      _cache[key] = _CacheEntry(places, DateTime.now());
      // Se conservan solo las últimas búsquedas para no crecer sin límite.
      if (_cache.length > 12) {
        _cache.remove(_cache.keys.first);
      }
      return places;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightKey = null;
      }
    }
  }

  Future<List<SpecialistPlace>> _fetch(
    LatLng center,
    double radiusMeters,
  ) async {
    var overpassWorked = false;
    final skipOverpass =
        _overpassRetryAfter != null &&
        DateTime.now().isBefore(_overpassRetryAfter!);

    if (!skipOverpass) {
      try {
        final places = await _fetchOverpass(center, radiusMeters);
        _overpassRetryAfter = null;
        overpassWorked = true;
        if (places.isNotEmpty) return places;
      } catch (e) {
        // Si Overpass está saturado, no se reintenta en cada apertura.
        _overpassRetryAfter = DateTime.now().add(const Duration(minutes: 5));
        debugPrint('Overpass no respondió: $e');
      }
    }

    // Respaldo: Photon también se alimenta de OpenStreetMap.
    try {
      return await _fetchPhoton(center, radiusMeters);
    } on SpecialistException {
      rethrow;
    } catch (e) {
      debugPrint('Photon no respondió: $e');
      if (overpassWorked) return const [];
      throw const SpecialistException(
        'No pudimos consultar el mapa de consultorios. Revisa tu conexión e intenta de nuevo.',
      );
    }
  }

  // ------------------------------ Overpass ------------------------------

  Future<List<SpecialistPlace>> _fetchOverpass(
    LatLng center,
    double radiusMeters,
  ) async {
    final lat = center.latitude;
    final lon = center.longitude;
    final r = radiusMeters.round();

    // Se usan coincidencias exactas en las etiquetas principales porque las
    // expresiones regulares amplias hacen que Overpass agote el tiempo.
    final query =
        '[out:json][timeout:25];'
        '('
        'nwr["healthcare"~"^(psychotherapist|psychiatrist|psychologist|'
        'mental_health|addiction)\$"](around:$r,$lat,$lon);'
        'nwr["office"~"^(psychologist|psychiatrist|therapist|counselling)\$"]'
        '(around:$r,$lat,$lon);'
        'nwr["healthcare:speciality"~"psychiatry|psychology|psychotherapy|'
        'mental",i](around:$r,$lat,$lon);'
        ')'
        ';out center tags;';

    Object? lastError;
    final stopwatch = Stopwatch()..start();
    for (final endpoint in _overpassEndpoints) {
      final remaining = const Duration(seconds: 20) - stopwatch.elapsed;
      if (remaining <= Duration.zero) break;
      final attemptTimeout = remaining < _timeout ? remaining : _timeout;
      try {
        final res = await http
            .post(
              Uri.parse(endpoint),
              headers: {
                'User-Agent': _userAgent,
                'Accept': 'application/json',
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: {'data': query},
            )
            .timeout(attemptTimeout);

        if (res.statusCode != 200) {
          lastError = 'HTTP ${res.statusCode}';
          continue;
        }

        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is! Map<String, dynamic>) {
          lastError = 'Respuesta inesperada';
          continue;
        }

        final places = _parseOverpass(decoded, center, radiusMeters);
        // Una respuesta vacía es válida: la zona no tiene datos mapeados.
        return places;
      } catch (e) {
        lastError = e;
      }
    }

    throw SpecialistException('Overpass no disponible ($lastError)');
  }

  List<SpecialistPlace> _parseOverpass(
    Map<String, dynamic> json,
    LatLng center,
    double radiusMeters,
  ) {
    final raw = json['elements'];
    if (raw is! List) return const [];

    const distance = Distance();
    final places = <SpecialistPlace>[];

    for (final element in raw) {
      if (element is! Map) continue;
      final tags = element['tags'];
      if (tags is! Map) continue;

      final t = <String, String>{};
      tags.forEach((key, value) {
        if (key is String && value != null) t[key] = value.toString();
      });

      final name = _firstNonEmpty([
        t['name'],
        t['operator'],
        t['brand'],
      ]);
      if (name == null || name.length < 3) continue;

      final point = _pointOf(element);
      if (point == null) continue;

      final meters = distance.as(LengthUnit.Meter, center, point);
      if (meters > radiusMeters * 1.02) continue;

      final kind = _kindFromTags(t, name);
      if (kind == null) continue;

      places.add(
        SpecialistPlace(
          id:
              '${element['type'] ?? 'osm'}-${element['id'] ?? point.latitude}-'
              '${point.longitude}',
          name: _cleanName(name),
          point: point,
          kind: kind,
          distanceMeters: meters,
          address: _addressFromTags(t),
          phone: _firstNonEmpty([t['phone'], t['contact:phone']]),
          website: _firstNonEmpty([
            t['website'],
            t['contact:website'],
            t['url'],
          ]),
          openingHours: _firstNonEmpty([t['opening_hours']]),
        ),
      );
    }

    return _dedupeAndSort(places, radiusMeters);
  }

  LatLng? _pointOf(Map<dynamic, dynamic> element) {
    final center = element['center'];
    if (center is Map) {
      final lat = _toDouble(center['lat']);
      final lon = _toDouble(center['lon']);
      if (lat != null && lon != null) return LatLng(lat, lon);
    }
    final lat = _toDouble(element['lat']);
    final lon = _toDouble(element['lon']);
    if (lat != null && lon != null) return LatLng(lat, lon);
    return null;
  }

  SpecialistKind? _kindFromTags(Map<String, String> tags, String name) {
    final healthcare = (tags['healthcare'] ?? '').toLowerCase();
    final office = (tags['office'] ?? '').toLowerCase();
    final amenity = (tags['amenity'] ?? '').toLowerCase();
    final speciality =
        '${tags['healthcare:speciality'] ?? ''} ${tags['medical_system:western'] ?? ''}'
            .toLowerCase();
    final social = (tags['social_facility'] ?? '').toLowerCase();
    final lowerName = name.toLowerCase();

    if (healthcare == 'psychiatrist' ||
        speciality.contains('psychiatr') ||
        lowerName.contains('psiquiat')) {
      return SpecialistKind.psychiatrist;
    }
    if (healthcare == 'psychotherapist' ||
        office.contains('psychotherap') ||
        speciality.contains('psychotherap') ||
        lowerName.contains('psicoterap') ||
        lowerName.contains('terapia')) {
      return SpecialistKind.psychotherapist;
    }
    if (healthcare == 'psychologist' ||
        office.contains('psycholog') ||
        speciality.contains('psycholog') ||
        lowerName.contains('psicólog') ||
        lowerName.contains('psicolog')) {
      return SpecialistKind.psychologist;
    }
    if (amenity == 'hospital' ||
        healthcare == 'hospital' ||
        lowerName.contains('hospital')) {
      return SpecialistKind.hospital;
    }
    if (social.contains('mental') ||
        healthcare == 'mental_health' ||
        healthcare == 'addiction' ||
        lowerName.contains('salud mental') ||
        lowerName.contains('conducta')) {
      return SpecialistKind.support;
    }
    if (amenity == 'clinic' ||
        amenity == 'doctors' ||
        healthcare == 'clinic' ||
        office.contains('therapist') ||
        office.contains('counselling')) {
      return SpecialistKind.clinic;
    }
    // La consulta de respaldo pudo traer resultados por nombre, pero solo se
    // aceptan si realmente parecen de salud mental.
    if (lowerName.contains('psic') ||
        lowerName.contains('psiqu') ||
        lowerName.contains('mental') ||
        lowerName.contains('terap')) {
      return SpecialistKind.other;
    }
    return null;
  }

  String? _addressFromTags(Map<String, String> t) {
    // Overpass usa `addr:*`; Photon entrega `street`, `housenumber`, etc.
    final street = _firstNonEmpty([t['addr:street'], t['street']]);
    final number = _firstNonEmpty([t['addr:housenumber'], t['housenumber']]);
    final city = _firstNonEmpty([
      t['addr:city'],
      t['addr:suburb'],
      t['city'],
      t['district'],
    ]);
    final postcode = _firstNonEmpty([t['addr:postcode'], t['postcode']]);

    final parts = <String>[];
    if (street != null) {
      parts.add(number == null ? street : '$street $number');
    }
    if (city != null) parts.add(city);
    if (postcode != null) parts.add(postcode);
    return parts.isEmpty ? null : parts.join(', ');
  }

  // ------------------------------- Photon -------------------------------

  Future<List<SpecialistPlace>> _fetchPhoton(
    LatLng center,
    double radiusMeters,
  ) async {
    final latDelta = radiusMeters / 111320.0;
    final lonDelta =
        radiusMeters /
        (111320.0 * math.max(0.2, math.cos(center.latitude * math.pi / 180)));
    final bbox =
        '${center.longitude - lonDelta},${center.latitude - latDelta},'
        '${center.longitude + lonDelta},${center.latitude + latDelta}';

    const terms = [
      'psicólogo',
      'psicóloga',
      'psiquiatra',
      'psicoterapia',
      'salud mental',
    ];

    const distance = Distance();
    final found = <SpecialistPlace>[];
    var failures = 0;

    for (final term in terms) {
      try {
        final uri = Uri.https('photon.komoot.io', '/api/', {
          'q': term,
          'limit': '30',
          'bbox': bbox,
        });
        final res = await http
            .get(uri, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 8));

        if (res.statusCode != 200) continue;
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is! Map) continue;
        final features = decoded['features'];
        if (features is! List) continue;

        for (final feature in features) {
          if (feature is! Map) continue;
          final properties = feature['properties'];
          final geometry = feature['geometry'];
          if (properties is! Map || geometry is! Map) continue;

          final coords = geometry['coordinates'];
          if (coords is! List || coords.length < 2) continue;
          final lon = _toDouble(coords[0]);
          final lat = _toDouble(coords[1]);
          if (lat == null || lon == null) continue;

          final point = LatLng(lat, lon);
          final meters = distance.as(LengthUnit.Meter, center, point);
          if (meters > radiusMeters * 1.02) continue;

          final t = <String, String>{};
          properties.forEach((key, value) {
            if (key is String && value != null) t[key] = value.toString();
          });

          final name = _firstNonEmpty([t['name']]);
          if (name == null || name.length < 3) continue;

          final osmKey = (t['osm_key'] ?? '').toLowerCase();
          final osmValue = (t['osm_value'] ?? '').toLowerCase();
          // Se descartan calles, paradas o edificios: solo interesan fichas
          // de salud (consultorios, doctores, hospitales, oficinas).
          if (osmKey != 'amenity' &&
              osmKey != 'healthcare' &&
              osmKey != 'office') {
            continue;
          }
          final kind = _kindFromTags({
            if (osmKey == 'amenity') 'amenity': osmValue,
            if (osmKey == 'healthcare') 'healthcare': osmValue,
            if (osmKey == 'office') 'office': osmValue,
          }, name);
          if (kind == null) continue;

          found.add(
            SpecialistPlace(
              id: 'photon-${t['osm_type'] ?? ''}-${t['osm_id'] ?? '$lat,$lon'}',
              name: _cleanName(name),
              point: point,
              kind: kind,
              distanceMeters: meters,
              address: _addressFromTags(t),
              phone: _firstNonEmpty([t['phone']]),
              website: _firstNonEmpty([t['website']]),
            ),
          );
        }
      } catch (e) {
        failures++;
        debugPrint('Photon ($term): $e');
        if (failures >= 2) break;
      }
    }

    if (found.isEmpty) {
      // Un resultado vacío es válido: la zona no tiene consultorios mapeados.
      return const [];
    }
    return _dedupeAndSort(found, radiusMeters);
  }

  // ------------------------------ Utilidades ------------------------------

  List<SpecialistPlace> _dedupeAndSort(
    List<SpecialistPlace> places,
    double radiusMeters,
  ) {
    final sorted = [...places]
      ..sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));

    final result = <SpecialistPlace>[];
    for (final place in sorted) {
      if (place.distanceMeters > radiusMeters * 1.02) continue;
      final duplicate = result.any((other) {
        final a = _normalize(other.name);
        final b = _normalize(place.name);
        final sameName =
            a == b ||
            (a.isNotEmpty &&
                b.isNotEmpty &&
                (a.contains(b) || b.contains(a)));
        final near = (other.distanceMeters - place.distanceMeters).abs() < 120;
        return sameName && near;
      });
      if (!duplicate) result.add(place);
      if (result.length >= 60) break;
    }
    return result;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[áàäâ]'), 'a')
      .replaceAll(RegExp(r'[éèëê]'), 'e')
      .replaceAll(RegExp(r'[íìïî]'), 'i')
      .replaceAll(RegExp(r'[óòöô]'), 'o')
      .replaceAll(RegExp(r'[úùüû]'), 'u')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _cleanName(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String? _firstNonEmpty(List<String?> values) {
    for (final value in values) {
      if (value != null && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  static double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}

class SpecialistException implements Exception {
  const SpecialistException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _CacheEntry {
  _CacheEntry(this.places, this.savedAt);

  final List<SpecialistPlace> places;
  final DateTime savedAt;

  bool get isFresh =>
      DateTime.now().difference(savedAt) < SpecialistService._cacheTtl;
}
