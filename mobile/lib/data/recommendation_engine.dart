import 'journal_entry.dart';
import 'resource.dart';

/// Elige una lectura a partir del último registro del diario.
///
/// No modifica el backend: solo interpreta los campos que ya devuelve
/// `GET /api/journal` (emoción, estrés, sueño, energía, etiquetas,
/// sensaciones corporales y notas).
class RecommendationEngine {
  const RecommendationEngine._();

  static Resource? recommend({
    required JournalEntry? entry,
    required List<Resource> articles,
  }) {
    final pool = articles.where((r) => r.isArticle).toList();
    if (pool.isEmpty) return null;
    if (entry == null) return _generic(pool);

    final ranked = _scoresFor(entry).entries.where((e) => e.value > 0).toList()
      ..sort((a, b) {
        final byScore = b.value.compareTo(a.value);
        if (byScore != 0) return byScore;
        return _priority.indexOf(a.key).compareTo(_priority.indexOf(b.key));
      });

    for (final item in ranked) {
      for (final category in _categoriesFor(item.key)) {
        final matches = pool.where((r) => r.category == category).toList();
        if (matches.isEmpty) continue;
        return _best(matches, entry);
      }
    }

    return _generic(pool);
  }

  static const _priority = [
    _Theme.anxiety,
    _Theme.depression,
    _Theme.stress,
    _Theme.sleep,
    _Theme.relationships,
    _Theme.substances,
    _Theme.general,
  ];

  static List<String> _categoriesFor(_Theme theme) => switch (theme) {
    _Theme.anxiety => const [
      'Ansiedad & Pánico',
      'Respiración',
      'Salud mental',
    ],
    _Theme.depression => const ['Depresión', 'Vínculos', 'Salud mental'],
    _Theme.stress => const ['Estrés', 'Ansiedad & Pánico', 'Salud mental'],
    _Theme.sleep => const ['Sueño & Descanso', 'Estrés', 'Salud mental'],
    _Theme.relationships => const ['Vínculos', 'Depresión', 'Salud mental'],
    _Theme.substances => const ['Consumo de sustancias', 'Salud mental'],
    _Theme.general => const ['Salud mental', 'Estrés'],
  };

  static Resource _generic(List<Resource> pool) {
    for (final category in const [
      'Estrés',
      'Salud mental',
      'Ansiedad & Pánico',
    ]) {
      final matches = pool.where((r) => r.category == category).toList();
      if (matches.isNotEmpty) return matches.first;
    }
    return pool.first;
  }

  static Map<_Theme, double> _scoresFor(JournalEntry entry) {
    final scores = <_Theme, double>{};

    void add(_Theme theme, double value) {
      scores[theme] = (scores[theme] ?? 0) + value;
    }

    final emotion = _norm(entry.primaryEmotion);
    if (emotion.contains('ansios') || emotion.contains('nervios')) {
      add(_Theme.anxiety, 4);
      add(_Theme.stress, 1.5);
    }
    if (emotion.contains('triste') || emotion.contains('sensible')) {
      add(_Theme.depression, 4);
      add(_Theme.relationships, 1.5);
    }
    if (emotion.contains('cansad') || emotion.contains('agotad')) {
      add(_Theme.sleep, 3.5);
      add(_Theme.stress, 1.5);
      add(_Theme.depression, 1);
    }
    if (emotion.contains('calma')) {
      add(_Theme.relationships, 1.5);
      add(_Theme.general, 1);
    }
    if (emotion.contains('esperanz')) {
      add(_Theme.relationships, 1.5);
      add(_Theme.general, 1);
    }
    if (emotion.contains('agradec')) {
      add(_Theme.relationships, 1.5);
      add(_Theme.general, 1);
    }

    final stress = entry.stressLevel;
    if (stress != null) {
      if (stress >= 8) {
        add(_Theme.stress, 4);
        add(_Theme.anxiety, 2);
      } else if (stress >= 6) {
        add(_Theme.stress, 3);
        add(_Theme.anxiety, 1.5);
      } else if (stress >= 4) {
        add(_Theme.stress, 1.5);
        add(_Theme.anxiety, 0.5);
      } else {
        add(_Theme.relationships, 0.5);
        add(_Theme.general, 0.5);
      }
    }

    final sleep = entry.sleepHours;
    if (sleep != null) {
      if (sleep <= 4) {
        add(_Theme.sleep, 4);
        add(_Theme.stress, 1);
        add(_Theme.depression, 1);
      } else if (sleep <= 6) {
        add(_Theme.sleep, 3);
        add(_Theme.stress, 0.5);
      } else if (sleep >= 9) {
        add(_Theme.sleep, 1);
      }
    }

    final energy = entry.energyLevel;
    if (energy != null) {
      if (energy <= 3) {
        add(_Theme.depression, 1.5);
        add(_Theme.sleep, 2);
      } else if (energy <= 5) {
        add(_Theme.sleep, 1);
        add(_Theme.depression, 0.5);
      } else if (energy >= 8) {
        add(_Theme.relationships, 0.5);
        add(_Theme.general, 0.5);
      }
    }

    final calm = entry.emotionIntensity;
    if (calm != null) {
      if (calm <= 3) {
        add(_Theme.anxiety, 1.5);
        add(_Theme.depression, 1);
      } else if (calm >= 8) {
        add(_Theme.relationships, 0.5);
        add(_Theme.general, 0.5);
      }
    }

    for (final tag in entry.tags) {
      switch (_norm(tag)) {
        case 'trabajo':
        case 'estudios':
          add(_Theme.stress, 1.5);
          add(_Theme.anxiety, 0.5);
          break;
        case 'familia':
        case 'vinculos':
          add(_Theme.relationships, 2.5);
          add(_Theme.depression, 0.5);
          break;
        case 'descanso':
          add(_Theme.sleep, 2);
          break;
        case 'salud':
          add(_Theme.general, 1);
          add(_Theme.stress, 0.5);
          break;
        case 'clima':
        case 'alimentacion':
          add(_Theme.general, 0.5);
          break;
      }
    }

    for (final sensation in entry.bodySensations) {
      final value = _norm(sensation);
      if (value.contains('tension') ||
          value.contains('inquietud') ||
          value.contains('pecho')) {
        add(_Theme.anxiety, 2);
        add(_Theme.stress, 1.5);
      } else if (value.contains('respiracion') || value.contains('ligero')) {
        add(_Theme.relationships, 0.5);
        add(_Theme.general, 0.5);
      }
    }

    final text = _norm(
      '${entry.textNotes ?? ''} ${entry.extractedKeywords.join(' ')}',
    );
    if (text.isNotEmpty) {
      if (_any(text, const [
        'ansiedad',
        'ansios',
        'panic',
        'preocup',
        'miedo',
        'nervios',
      ])) {
        add(_Theme.anxiety, 2.5);
        add(_Theme.stress, 1);
      }
      if (_any(text, const [
        'depres',
        'triste',
        'soledad',
        'solo',
        'sola',
        'llorar',
        'desanim',
        'vacio',
      ])) {
        add(_Theme.depression, 2.5);
        add(_Theme.relationships, 1);
      }
      if (_any(text, const [
        'estres',
        'presion',
        'agotad',
        'sobrecarga',
        'burnout',
      ])) {
        add(_Theme.stress, 2.5);
        add(_Theme.anxiety, 0.5);
      }
      if (_any(text, const [
        'dormir',
        'sueno',
        'insomnio',
        'descans',
        'cansad',
        'fatiga',
      ])) {
        add(_Theme.sleep, 2.5);
      }
      if (_any(text, const [
        'alcohol',
        'droga',
        'fumar',
        'tabaco',
        'adiccion',
        'vape',
      ])) {
        add(_Theme.substances, 5);
      }
      if (_any(text, const ['cuidador', 'cuidar'])) {
        add(_Theme.relationships, 5);
      } else if (_any(text, const [
        'familia',
        'pareja',
        'amigo',
        'vinculo',
        'social',
      ])) {
        add(_Theme.relationships, 2.5);
      }
      if (_any(text, const [
        'trabajo',
        'jefe',
        'estudio',
        'examen',
        'universidad',
        'escuela',
      ])) {
        add(_Theme.stress, 1.5);
        add(_Theme.anxiety, 0.5);
      }
    }

    final risk = _norm(entry.riskLevel ?? '');
    if (risk == 'high') {
      add(_Theme.depression, 2.5);
      add(_Theme.relationships, 1.5);
      add(_Theme.anxiety, 1);
    } else if (risk == 'medium') {
      add(_Theme.depression, 1.5);
      add(_Theme.anxiety, 1);
    }

    final sentiment = entry.sentimentScore;
    if (sentiment != null) {
      if (sentiment <= -0.5) {
        add(_Theme.depression, 2);
        add(_Theme.relationships, 1);
      } else if (sentiment <= -0.2) {
        add(_Theme.depression, 1);
      } else if (sentiment >= 0.5) {
        add(_Theme.relationships, 0.5);
        add(_Theme.general, 0.5);
      }
    }

    return scores;
  }

  static Resource _best(List<Resource> matches, JournalEntry entry) {
    final keywords = _keywords(entry);
    final context = _norm(
      '${entry.textNotes ?? ''} ${entry.tags.join(' ')} '
      '${entry.bodySensations.join(' ')} ${entry.extractedKeywords.join(' ')}',
    );
    final caregiver =
        context.contains('cuidador') || context.contains('cuidar');
    final family =
        !caregiver &&
        _any(context, const [
          'familia',
          'familiar',
          'pareja',
          'amigo',
          'ser querido',
          'vinculo',
        ]);
    final mentionsAlcohol = context.contains('alcohol');
    final mentionsDrugs = _any(context, const [
      'droga',
      'sustancia',
      'adiccion',
      'vape',
    ]);
    final mentionsSmoking = _any(context, const ['fumar', 'tabaco']);
    final substance = mentionsAlcohol || mentionsDrugs || mentionsSmoking;
    final depression = _any(context, const [
      'depres',
      'triste',
      'soledad',
      'llorar',
      'desanim',
      'vacio',
    ]);
    final anxiety = _any(context, const [
      'ansiedad',
      'ansios',
      'panic',
      'preocup',
      'miedo',
      'nervios',
    ]);

    var best = matches.first;
    var bestScore = -1;

    for (final resource in matches) {
      final title = _norm(resource.title);
      final haystack = _norm(
        '${resource.title} ${resource.description} '
        '${resource.category} ${resource.tags.join(' ')}',
      );
      var score = 0;
      for (final keyword in keywords) {
        if (keyword.length >= 4 && haystack.contains(keyword)) score += 2;
      }

      if (caregiver && title.contains('cuidador')) score += 5;
      if (!caregiver && title.contains('cuidador')) score -= 4;

      if (family) {
        if (title.contains('apoye') ||
            title.contains('ser querido') ||
            title.contains('conversacion')) {
          score += 4;
        }
      }

      if (!substance &&
          _any(title, const [
            'alcohol',
            'droga',
            'fumar',
            'tabaco',
            'sustancia',
          ])) {
        score -= 20;
      }
      if (mentionsAlcohol && title.contains('alcohol')) score += 6;
      if (mentionsDrugs && title.contains('droga')) score += 6;
      if (mentionsSmoking && title.contains('fumar')) score += 6;

      if (!depression && title.contains('depresion')) score -= 10;
      if (!anxiety && title.contains('ansiedad')) score -= 10;

      if (score > bestScore) {
        bestScore = score;
        best = resource;
      }
    }

    return best;
  }

  static Set<String> _keywords(JournalEntry entry) {
    final raw = <String>[
      ...entry.tags,
      ...entry.bodySensations,
      ...entry.extractedKeywords,
      ...?entry.textNotes?.split(RegExp(r'\W+')),
    ];
    return raw.map(_norm).where((word) => word.length >= 4).toSet();
  }

  static bool _any(String text, List<String> needles) =>
      needles.any((needle) => text.contains(needle));

  static String _norm(String value) {
    var out = value.toLowerCase();
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    accents.forEach((accent, plain) {
      out = out.replaceAll(accent, plain);
    });
    return out;
  }
}

enum _Theme {
  anxiety,
  depression,
  stress,
  sleep,
  relationships,
  substances,
  general,
}
