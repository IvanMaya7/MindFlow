import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Enlaces legales de MindFlow y utilidad para abrirlos.
class LegalLinks {
  static const termsLabel = 'Términos y condiciones';
  static const privacyLabel = 'Política de privacidad';

  static final terms = Uri.parse('https://mindflow-web-00.netlify.app/#terminos');
  static final privacy = Uri.parse('https://mindflow-web-00.netlify.app/#privacidad');

  static Future<void> open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) throw Exception('No se pudo abrir el enlace');
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo abrir el enlace. Revisa tu conexión e inténtalo de nuevo.',
          ),
        ),
      );
    }
  }
}
