import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:http/http.dart' as http;

import 'resource.dart';

/// Contenido clínico de MyHealthfinder (ODPHP).
///
/// La API v4 no tiene un endpoint de "artículos": cada tema se consulta con
/// `topicsearch.json?TopicId=...`. Se consumen 15 temas relacionados con salud
/// mental, estrés, sueño, consumo de sustancias y apoyo a cuidadores.
class OdphpService {
  static const String logoUrl =
      'https://odphp.health.gov/themes/custom/healthfinder/images/MyHF.svg';
  static const String siteUrl = 'https://odphp.health.gov/myhealthfinder';

  static const String _base = 'https://odphp.health.gov/myhealthfinder/api/v4';
  static const Duration _timeout = Duration(seconds: 15);

  /// Temas de MyHealthfinder seleccionados por su relación con la salud mental.
  /// El orden define cómo aparecen en "Lecturas Clínicas".
  static const List<String> _mentalHealthTopicIds = [
    '540', // Hable con su médico sobre la depresión
    '34692', // Habla con tu doctor sobre la ansiedad
    '30560', // Controle el estrés
    '30533', // Duerma lo suficiente
    '30534', // Busque apoyo si es cuidador
    '30558', // Limite su consumo de bebidas alcohólicas
    '33303', // Consumo indebido de drogas y trastorno por consumo
    '30604', // La depresión: cómo iniciar la conversación
    '34691', // Ansiedad: cómo iniciar la conversación
    '33304', // Drogas: cómo iniciar la conversación
    '30606', // El consumo de alcohol: cómo iniciar la conversación
    '30610', // Deje de fumar
    '30760', // Apoye a un ser querido cuando visita al doctor
    '539', // Prueba de depresión en adolescentes
    '34321', // Prueba de ansiedad en niños y adolescentes
  ];

  List<Resource>? _cache;

  /// Devuelve hasta 15 lecturas clínicas. Si un tema falla, continúa con el
  /// resto para no dejar la sección vacía por un error puntual.
  Future<List<Resource>> fetchMentalHealthArticles({String lang = 'es'}) async {
    final cached = _cache;
    if (cached != null && cached.isNotEmpty) return cached;

    final results = await Future.wait(
      _mentalHealthTopicIds.map((id) => _fetchTopic(id, lang)),
    );

    final seen = <String>{};
    final resources = <Resource>[];
    for (final resource in results) {
      if (resource == null) continue;
      if (!seen.add(resource.id)) continue;
      resources.add(resource);
      if (resources.length == 15) break;
    }

    if (resources.isNotEmpty) _cache = resources;
    return resources;
  }

  Future<Resource?> _fetchTopic(String id, String lang) async {
    try {
      final uri = Uri.parse('$_base/topicsearch.json')
          .replace(queryParameters: {'TopicId': id, 'Lang': lang});
      final res = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(_timeout);

      if (res.statusCode < 200 || res.statusCode >= 300) {
        debugPrint('ODPHP API -> tema $id respondió ${res.statusCode}');
        return null;
      }

      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map) return null;

      final result = decoded['Result'];
      if (result is! Map) return null;

      final resources = result['Resources'];
      if (resources is! Map) return null;

      final raw = resources['Resource'];
      final map = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
      if (map is! Map) return null;

      return _toResource(Map<String, dynamic>.from(map));
    } catch (e) {
      debugPrint('ODPHP API -> no se pudo cargar el tema $id: $e');
      return null;
    }
  }

  Resource _toResource(Map<String, dynamic> json) {
    final title = _text(json['Title']);
    final categories = _text(json['Categories']);
    final sections = _sections(json['Sections']);

    final content = sections
        .map((section) {
          final body = _htmlToText(section.content);
          if (body.isEmpty) return '';
          return section.title.isEmpty ? body : '${section.title}\n\n$body';
        })
        .where((section) => section.isNotEmpty)
        .join('\n\n');

    final description = _firstParagraph(
      sections.isEmpty ? '' : _htmlToText(sections.first.content),
    );

    final imageUrl = _text(json['ImageUrl']);
    final accessibleUrl = _text(json['AccessibleVersion']);
    final sourceUrl = accessibleUrl.isNotEmpty
        ? accessibleUrl
        : _text(json['HealthfinderUrl']);
    final logo = _text(json['HealthfinderLogo']);
    final id = _text(json['Id']);

    return Resource(
      id: 'odphp-$id',
      title: title,
      description: description.isEmpty ? title : description,
      category: _categoryFor(title, categories),
      readMinutes: _readMinutes(content),
      imageUrl: imageUrl.isEmpty ? null : imageUrl,
      author: _author(json),
      lastUpdated: _parseUnix(json['LastUpdate']),
      sourceName: 'MyHealthfinder · ODPHP',
      sourceUrl: sourceUrl.isEmpty ? siteUrl : sourceUrl,
      sourceLogoUrl: logo.isEmpty ? logoUrl : logo,
      kind: ResourceKind.article,
      tags: _tags(categories),
      content: content,
      imageCaption: 'MyHealthfinder',
      clinical: true,
    );
  }

  List<_Section> _sections(dynamic raw) {
    if (raw is! Map) return const [];
    final list = raw['section'];
    final items = list is List ? list : (list is Map ? [list] : const []);
    return items.whereType<Map>().map((item) {
      final map = Map<String, dynamic>.from(item);
      return _Section(_text(map['Title']), (map['Content'] ?? '').toString());
    }).toList();
  }

  String? _author(Map<String, dynamic> json) {
    const keys = [
      'Author',
      'author',
      'Byline',
      'byline',
      'ReviewedBy',
      'reviewedBy',
      'Credits',
      'credits',
    ];
    for (final key in keys) {
      final value = _text(json[key]);
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  String _categoryFor(String title, String categories) {
    final t = title.toLowerCase();
    final c = categories.toLowerCase();

    if (t.contains('ansiedad')) return 'Ansiedad & Pánico';
    if (t.contains('depresión') || t.contains('depresion')) return 'Depresión';
    if (t.contains('estrés') || t.contains('estres')) return 'Estrés';
    if (t.contains('duerma') || t.contains('sueño') || t.contains('sueno')) {
      return 'Sueño & Descanso';
    }
    if (t.contains('cuidador') ||
        t.contains('apoye') ||
        c.contains('cómo ayudar')) {
      return 'Vínculos';
    }
    if (c.contains('consumo indebido') ||
        c.contains('alcohol') ||
        t.contains('alcoh') ||
        t.contains('drogas') ||
        t.contains('fumar')) {
      return 'Consumo de sustancias';
    }
    return 'Salud mental';
  }

  List<String> _tags(String categories) {
    final tags = categories
        .split(',')
        .map((tag) => tag.trim().toLowerCase())
        .where((tag) => tag.isNotEmpty);
    return {...tags, 'salud mental', 'myhealthfinder', 'odphp'}.toList();
  }

  int _readMinutes(String text) {
    final words = text
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
    return (words / 200).ceil().clamp(3, 15).toInt();
  }

  String _firstParagraph(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return '';
    final first = clean.split(RegExp(r'\n\s*\n')).first.trim();
    if (first.length <= 240) return first;
    return '${first.substring(0, 237).trimRight()}…';
  }

  DateTime? _parseUnix(dynamic value) {
    final seconds = int.tryParse(_text(value));
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  String _text(dynamic value) {
    if (value == null) return '';
    return value.toString().trim();
  }

  /// Convierte el HTML de las secciones en texto legible conservando títulos,
  /// párrafos y viñetas.
  String _htmlToText(String html) {
    if (html.trim().isEmpty) return '';
    final document = parse(html);
    final buffer = StringBuffer();

    void walk(Node node) {
      if (node is Text) {
        buffer.write(node.text);
        return;
      }
      if (node is Element) {
        final tag = node.localName;
        if (tag == 'script' || tag == 'style') return;

        final isBlock = const {
          'p',
          'div',
          'h1',
          'h2',
          'h3',
          'h4',
          'h5',
          'h6',
          'ul',
          'ol',
          'section',
        }.contains(tag);

        if (isBlock) buffer.write('\n\n');
        if (tag == 'li') buffer.write('\n• ');
        if (tag == 'br') buffer.write('\n');

        for (final child in node.nodes) {
          walk(child);
        }

        if (isBlock) buffer.write('\n\n');
        return;
      }

      for (final child in node.nodes) {
        walk(child);
      }
    }

    walk(document);
    return buffer
        .toString()
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}

class _Section {
  const _Section(this.title, this.content);

  final String title;
  final String content;
}
