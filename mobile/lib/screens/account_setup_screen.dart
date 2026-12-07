import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/formatters.dart';
import '../core/legal_links.dart';
import '../data/ai_consent_service.dart';
import '../data/auth_service.dart' show ApiException;
import '../data/contacts_service.dart';
import '../providers/auth_provider.dart';

/// Último paso para cuentas creadas con Google: contacto de confianza (obligatorio),
/// aceptación de términos y consentimiento opcional de IA.
/// No se puede cerrar sin completarlo.
class AccountSetupScreen extends StatefulWidget {
  const AccountSetupScreen({super.key});

  @override
  State<AccountSetupScreen> createState() => _AccountSetupScreenState();
}

class _AccountSetupScreenState extends State<AccountSetupScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _relation;
  bool _acceptedTerms = false;
  bool _saving = false;
  bool _ai = false;
  String? _error;

  static const _relations = ['Mamá', 'Papá', 'Pareja', 'Amistad', 'Hermano/a', 'Terapeuta'];

  // Reconocedores de toque para los enlaces dentro del texto.
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => LegalLinks.open(context, LegalLinks.terms);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => LegalLinks.open(context, LegalLinks.privacy);

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();

    String? err;
    if ((name.runes.where((r) => String.fromCharCode(r).trim().isNotEmpty).length) < 2) {
      err = 'Escribe el nombre de tu contacto';
    } else if (!RegExp(r'^\d{10}$').hasMatch(phone)) {
      err = 'El teléfono debe tener exactamente 10 dígitos';
    } else if (_relation == null) {
      err = 'Elige quién es para ti';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ContactsService().add(name: name, phone: phone, relation: _relation!);

      // Consentimiento de IA: solo se guarda si la persona lo activó.
      // Si falla, no bloquea el registro; se puede activar luego en Perfil.
      if (_ai) {
        try {
          await AiConsentService().set(true);
        } catch (_) {}
      }

      if (!mounted) return;
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  void _logout() {
    final auth = context.read<AuthProvider>();
    Navigator.of(context).popUntil((r) => r.isFirst);
    auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final onPrimary = theme.colorScheme.onPrimary;

    final linkStyle = TextStyle(
      color: primary,
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );

    return PopScope(
      canPop: false, // no se puede salir sin completar este paso
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.shield_outlined, size: 40, color: primary),
                    const SizedBox(height: 14),
                    Text('Un último paso',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Para cuidarte mejor necesitamos a alguien de confianza '
                      'a quien puedas avisar desde Ayuda cuando lo necesites.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _name,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r"[\p{L}\p{M} ]", unicode: true),
                        ),
                        SingleSpaceFormatter(),
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Nombre de tu contacto', counterText: ''),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Teléfono',
                        hintText: '10 dígitos, ej. 5512345678',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('¿Quién es para ti?',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in _relations)
                          ChoiceChip(
                            label: Text(r),
                            selected: _relation == r,
                            showCheckmark: false,
                            shape: const StadiumBorder(),
                            selectedColor: primary,
                            labelStyle: TextStyle(
                              color: _relation == r
                                  ? onPrimary
                                  : theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(() => _relation = r),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _ai,
                      onChanged: _saving ? null : (v) => setState(() => _ai = v),
                      title: const Text('Análisis con IA (opcional)'),
                      subtitle: const Text(
                        'Si lo activas, un servicio de IA lee tus registros de la '
                        'semana para escribir un resumen. Puedes cambiarlo cuando '
                        'quieras en Perfil.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: _acceptedTerms,
                          activeColor: primary,
                          checkColor: onPrimary,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _acceptedTerms = v ?? false),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                                                        child: Text.rich(
                              TextSpan(
                                style: theme.textTheme.bodySmall,
                                children: [
                                  const TextSpan(text: 'Acepto los '),
                                  TextSpan(
                                    text: LegalLinks.termsLabel,
                                    style: linkStyle,
                                    recognizer: _termsTap,
                                  ),
                                  const TextSpan(text: ' y la '),
                                  TextSpan(
                                    text: LegalLinks.privacyLabel,
                                    style: linkStyle,
                                    recognizer: _privacyTap,
                                  ),
                                  const TextSpan(text: '.'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: theme.colorScheme.error)),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: (_saving || !_acceptedTerms) ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : const Text('Guardar y continuar'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _logout,
                      child: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}