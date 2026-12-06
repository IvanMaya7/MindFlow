import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'journal_entry.dart';

const kEntryCooldownMinutes = 30;

extension JournalCooldown on JournalStats {
  /// Tiempo que falta para poder hacer otro registro (cero si ya se puede).
  /// Solo cuenta el último registro de HOY: al cambiar de día se reinicia.
  Duration get cooldownLeft {
    DateTime? newest;
    for (final e in entries) {
      if (newest == null || e.createdAt.isAfter(newest)) newest = e.createdAt;
    }
    if (newest == null) return Duration.zero;
    final now = DateTime.now();
    final sameDay = newest.year == now.year &&
        newest.month == now.month &&
        newest.day == now.day;
    if (!sameDay) return Duration.zero;
    final left =
        newest.add(const Duration(minutes: kEntryCooldownMinutes)).difference(now);
    return left.isNegative ? Duration.zero : left;
  }
}

/// "24 min" (redondea hacia arriba para no prometer de menos).
String cooldownText(Duration d) {
  final mins = (d.inSeconds / 60).ceil();
  return mins <= 1 ? '1 min' : '$mins min';
}

/// Se llama ANTES de abrir el diario. Si no hay registros hoy, deja pasar.
/// Si ya hay, muestra el aviso que corresponda (confirmar, esperar o tope).
/// Devuelve true solo si la persona puede y quiere añadir otro registro.
Future<bool> confirmNewEntry(BuildContext context, JournalStats stats) async {
  final count = stats.todayCount;
  if (count == 0) return true;

  final limit = JournalStats.dailyLimit;
  final wait = stats.cooldownLeft;
  final atLimit = count >= limit;
  final waiting = !atLimit && wait > Duration.zero;
  final canAdd = !atLimit && !waiting;

  final String title = atLimit ? 'Llegaste al límite de hoy' : 'Ya registraste hoy';
  final String body;
  if (atLimit) {
    body = 'Hoy ya llevas $count de $limit registros. Mañana puedes continuar.';
  } else if (waiting) {
    final prefix = count == 1
        ? 'Hoy ya escribiste un registro'
        : 'Hoy ya llevas $count de $limit registros';
    body = '$prefix. Podrás añadir otro en ${cooldownText(wait)}.';
  } else {
    body = count == 1
        ? 'Hoy ya escribiste un registro. ¿Quieres añadir otro?'
        : 'Hoy ya llevas $count de $limit registros. ¿Quieres añadir otro?';
  }

  const bg = Color(0xFFF4EBDD);
  const forest = Color(0xFF1E3A2B);
  const ink = Color(0xFF1A2421);
  const bodyColor = Color(0xFF263B30);
  const muted = Color(0xFF566A60);

  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title,
          style: GoogleFonts.nunitoSans(
              fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
      content: Text(body,
          style: GoogleFonts.inter(fontSize: 14, color: bodyColor, height: 1.5)),
      actions: canAdd
          ? [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text('Ahora no',
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w600, color: muted)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: FilledButton.styleFrom(backgroundColor: forest),
                child: Text('Sí, añadir otro',
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ]
          : [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                style: FilledButton.styleFrom(backgroundColor: forest),
                child: Text('Entendido',
                    style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ],
    ),
  );
  return go == true;
}