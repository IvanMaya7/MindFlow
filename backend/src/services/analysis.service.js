// Análisis por reglas de un registro del diario (sin servicios externos).
// Devuelve: { sentimentScore (-1..1), riskLevel ('none'|'low'|'medium'|'high'), extractedKeywords }

// Qué tan positiva es cada emoción principal (-1..1)
const EMOTION_SCORE = {
  agradecido: 0.9,
  calma: 0.8,
  esperanzado: 0.7,
  cansado: -0.3,
  ansioso: -0.7,
  triste: -0.8,
};

// Palabras (sin acentos) que suman o restan en el texto
const POS_STEMS = [
  "content", "feliz", "tranquil", "calm", "alegr", "agradec", "esperanz",
  "orgullos", "motivad", "animad", "relajad", "amor", "ilusion", "logr", "disfrut",
];
const POS_EXACT = new Set(["bien", "mejor", "paz", "genial"]);
const NEG_STEMS = [
  "triste", "tristez", "ansi", "angusti", "estres", "agobi", "cansad", "cansanci",
  "agotad", "miedo", "preocup", "nervios", "llor", "dolor", "horrible", "culp",
  "vacio", "enojo", "enojad", "frustr", "irrit", "desesper", "panico", "insomni", "harto",
];
const NEG_EXACT = new Set(["mal", "mala", "malo", "peor", "fatal"]);
const NEGATORS = new Set(["no", "nunca", "ni", "tampoco", "jamas"]);

// Frases que indican riesgo (ya sin acentos)
const HIGH_PHRASES = [
  "quiero morir", "quiero morirme", "no quiero vivir", "quitarme la vida",
  "suicid", "acabar con todo", "hacerme dano", "lastimarme",
  "mejor estar muerto", "mejor estar muerta", "no vale la pena vivir",
];
const MEDIUM_PHRASES = [
  "no puedo mas", "sin esperanza", "desesperanza", "no tiene sentido",
  "no le importo a nadie", "todo me sale mal", "me siento vacio", "me siento vacia",
  "no valgo", "soy una carga", "ya no aguanto", "ataque de panico",
];

const STOPWORDS = new Set([
  "para", "pero", "porque", "como", "esto", "esta", "este", "esos", "esas", "estoy",
  "estaba", "tengo", "tuve", "hoy", "ayer", "muy", "mas", "con", "sin", "que", "una",
  "unos", "unas", "del", "los", "las", "por", "mis", "mis", "fue", "sido", "cuando",
  "donde", "aunque", "tambien", "todo", "toda", "algo", "hace", "hacer", "puedo",
  "quiero", "siento", "sentir", "dia", "dias", "pues", "solo", "sobre", "desde",
]);

const clamp = (n, min, max) => Math.min(max, Math.max(min, n));

// Minúsculas, sin acentos y sin signos
function normalize(text) {
  return String(text || "")
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9ñ\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

// Puntaje del texto libre: -1 (negativo) a 1 (positivo); null si no hay señal
function textScore(tokens) {
  let pos = 0;
  let neg = 0;
  tokens.forEach((t, i) => {
    const isPos = POS_EXACT.has(t) || POS_STEMS.some((s) => t.startsWith(s));
    const isNeg = NEG_EXACT.has(t) || NEG_STEMS.some((s) => t.startsWith(s));
    if (!isPos && !isNeg) return;
    const negated = i > 0 && NEGATORS.has(tokens[i - 1]); // "no estoy tranquilo"
    if (isPos) negated ? (neg += 1) : (pos += 1);
    else negated ? (pos += 1) : (neg += 1);
  });
  if (pos + neg === 0) return null;
  return (pos - neg) / (pos + neg);
}

function computeRisk(normalizedText, sentiment, calm, stress) {
  if (HIGH_PHRASES.some((p) => normalizedText.includes(p))) return "high";
  if (MEDIUM_PHRASES.some((p) => normalizedText.includes(p))) return "medium";
  if (stress != null && calm != null && stress >= 9 && calm <= 2) return "medium";
  if ((stress != null && stress >= 8) || sentiment <= -0.4) return "low";
  return "none";
}

function extractKeywords(tags, tokens) {
  const counts = new Map();
  for (const t of tokens) {
    if (t.length < 4 || STOPWORDS.has(t)) continue;
    counts.set(t, (counts.get(t) || 0) + 1);
  }
  const fromText = [...counts.entries()]
    .sort((a, b) => b[1] - a[1])
    .map(([w]) => w);
  const fromTags = (Array.isArray(tags) ? tags : []).map(normalize).filter(Boolean);
  return [...new Set([...fromTags, ...fromText])].slice(0, 5);
}

function analyzeEntry(entry) {
  const text = normalize(entry?.textNotes);
  const tokens = text ? text.split(" ") : [];

  const calm = Number.isFinite(entry?.emotionIntensity) ? entry.emotionIntensity : null;
  const energy = Number.isFinite(entry?.energyLevel) ? entry.energyLevel : null;
  const stress = Number.isFinite(entry?.stressLevel) ? entry.stressLevel : null;

  // Cada señal aporta un valor -1..1 con su peso; promediamos solo las que existen
  const parts = [];
  const emotion = EMOTION_SCORE[entry?.primaryEmotion];
  if (emotion !== undefined) parts.push([emotion, 0.3]);
  if (calm !== null) parts.push([(calm - 5) / 5, 0.2]);
  if (stress !== null) parts.push([(5 - stress) / 5, 0.2]);
  if (energy !== null) parts.push([(energy - 5) / 5, 0.1]);
  const ts = textScore(tokens);
  if (ts !== null) parts.push([ts, 0.2]);

  const totalWeight = parts.reduce((s, [, w]) => s + w, 0);
  const raw = totalWeight ? parts.reduce((s, [v, w]) => s + v * w, 0) / totalWeight : 0;
  const sentimentScore = Math.round(clamp(raw, -1, 1) * 100) / 100;

  return {
    sentimentScore,
    riskLevel: computeRisk(text, sentimentScore, calm, stress),
    extractedKeywords: extractKeywords(entry?.tags, tokens),
  };
}

module.exports = { analyzeEntry };