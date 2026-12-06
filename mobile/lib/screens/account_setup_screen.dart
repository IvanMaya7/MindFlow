import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/ai_consent_service.dart';
import '../data/auth_service.dart' show ApiException;
import '../data/contacts_service.dart';
import '../providers/auth_provider.dart';

/// Último paso para cuentas creadas con Google: consentimiento de IA (opcional)
/// y contacto de confianza (obligatorio). No se puede cerrar sin completarlo.
class AccountSetupScreen extends StatefulWidget {
  const AccountSetupScreen({super.key});

  @override
  State<AccountSetupScreen> createState() => _AccountSetupScreenState();
}

class _AccountSetupScreenState extends State<AccountSetupScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _relation = TextEditingController();
  bool _ai = false;
  bool _saving = false;
  String? _error;

  static const _suggestions = ['Mamá', 'Papá', 'Pareja', 'Amistad', 'Hermano/a', 'Terapeuta'];

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final relation = _relation.text.trim();

    String? err;
    if (name.length < 2) {
      err = 'Escribe el nombre de tu contacto';
    } else if (!RegExp(r'^\+?[\d\s\-()]{7,20}$').hasMatch(phone) ||
        phone.replaceAll(RegExp(r'\D'), '').length < 7) {
      err = 'Escribe un teléfono válido (números, espacios, + o guiones)';
    } else if (relation.length < 2) {
      err = 'Indica quién es para ti (por ejemplo: Mamá, Amiga)';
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
      await AiConsentService().set(_ai);
      await ContactsService().add(name: name, phone: phone, relation: relation);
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
                    Icon(Icons.shield_outlined,
                        size: 40, color: theme.colorScheme.primary),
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
                      decoration: const InputDecoration(
                          labelText: 'Nombre de tu contacto', counterText: ''),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phone,
                      maxLength: 20,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Teléfono', counterText: ''),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _relation,
                      maxLength: 30,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                          labelText: '¿Quién es para ti?', counterText: ''),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final s in _suggestions)
                          ActionChip(
                            label: Text(s),
                            onPressed: () => setState(() => _relation.text = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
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
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: theme.colorScheme.error)),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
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