import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../core/legal_links.dart';
import '../data/ai_consent_service.dart';
import '../data/auth_service.dart' show ApiException;
import '../data/contacts_service.dart';
import '../data/profile_service.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_controller.dart';
import 'package:flutter/services.dart';


// Paleta de Perfil (modo claro: Figma; modo oscuro: paleta compartida de la app)
class _Pf {
  static bool get _dark => ThemeController.instance.isDark;

  static Color get bg => _dark ? AppColors.darkBg : const Color(0xFFFFF8F1);
  static Color get ink => _dark ? AppColors.darkInk : const Color(0xFF1F1B13);
  static Color get body => _dark ? AppColors.darkBody : const Color(0xFF424843);
  static Color get forest =>
      _dark ? AppColors.darkForest : const Color(0xFF3E5F4D);
  static Color get chipText =>
      _dark ? AppColors.darkForest : const Color(0xFF486A57);
  static Color get mintChip =>
      _dark ? AppColors.darkMint : const Color(0xFFC3E8D1);
  static Color get cream => _dark ? AppColors.darkChip : const Color(0xFFF6EDDF);
  static Color get contactBg =>
      _dark ? AppColors.darkChip : const Color(0xFFFCF2E4);
  static Color get note => _dark ? AppColors.darkTrack : const Color(0xFFF0E7D9);
  static Color get avatar =>
      _dark ? AppColors.darkAvatar : const Color(0xFF4D6453);
  static Color get tagBg =>
      _dark ? AppColors.darkMint : const Color(0x66D8C7A6);
  static Color get tagText =>
      _dark ? AppColors.darkBody : const Color(0xFF5A4E34);
  static Color get sand => _dark ? AppColors.darkMint : const Color(0xFFF2E1BE);
  static Color get sandText =>
      _dark ? AppColors.darkBody : const Color(0xFF231A06);
  static Color get iconBg =>
      _dark ? AppColors.darkMint : const Color(0xFFCFE9D4);
  static Color get line => _dark ? AppColors.darkBorder : const Color(0xFFE4D8C7);
  static Color get card => _dark ? AppColors.darkCard : Colors.white;

  // Este no cambia entre modos
  static const terracotta = Color(0xFFC87355);
}

const _maxContacts = 5;

// El color es opcional porque los colores del tema ya no son constantes
TextStyle _hd(double size,
        {FontWeight w = FontWeight.w600, Color? c, double? ls, double? h}) =>
    GoogleFonts.nunitoSans(
        fontSize: size,
        fontWeight: w,
        color: c ?? _Pf.ink,
        letterSpacing: ls,
        height: h);

TextStyle _tx(double size,
        {FontWeight w = FontWeight.w400, Color? c, double? ls, double? h}) =>
    GoogleFonts.inter(
        fontSize: size,
        fontWeight: w,
        color: c ?? _Pf.body,
        letterSpacing: ls,
        height: h);

String _initials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts[1][0]).toUpperCase();
}

InputDecoration _dec(String label, {String? hint}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: _tx(13),
    hintStyle: _tx(13, c: _Pf.body.withValues(alpha: 0.5)),
    filled: true,
    fillColor: _Pf.card,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: b(_Pf.line),
    enabledBorder: b(_Pf.line),
    focusedBorder: b(_Pf.forest, 1.4),
  );
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<List<TrustedContact>> _contacts = ContactsService().list();
  String? _nameOverride; // nombre recién guardado

  void _reloadContacts() {
    setState(() => _contacts = ContactsService().list());
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _call(String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    final clean = phone.replaceAll(RegExp(r'[^\d+]'), '');
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: clean),
          mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('sin aplicación');
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('No se pudo abrir la aplicación del teléfono en este dispositivo'),
      ));
    }
  }

  Future<void> _logout() async {
    final auth = context.read<AuthProvider>();
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _Pf.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('¿Cerrar sesión?', style: _hd(18)),
        content: Text('Tendrás que iniciar sesión de nuevo para entrar a tu espacio.',
            style: _tx(14, h: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancelar', style: _tx(14, w: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _Pf.forest),
            child: Text('Cerrar sesión',
                style: _tx(14, w: FontWeight.w700, c: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    nav.popUntil((r) => r.isFirst);
    auth.logout();
  }

  Future<void> _deleteAccount() async {
    final auth = context.read<AuthProvider>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (ok != true || !mounted) return;

    try {
      await ProfileService().deleteAccount();
      nav.popUntil((r) => r.isFirst);
      await auth.logout(); // borra la sesión y te manda al login
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _deleteAccountButton() {
    return TextButton(
      onPressed: _deleteAccount,
      child: Text('Eliminar mi cuenta',
          style: _tx(14, w: FontWeight.w600, c: _Pf.terracotta)),
    );
  }

  // ---------------- Acciones de perfil y contactos ----------------

  Future<void> _editProfile(String name, String email) async {
    final newName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _Pf.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EditProfileSheet(initialName: name, email: email),
    );
    if (newName != null && mounted) {
      setState(() => _nameOverride = newName);
      context.read<AuthProvider>().refreshUser();
      _snack('Perfil actualizado');
    }
  }

  Future<void> _openContactForm({TrustedContact? contact}) async {
    final list = await showModalBottomSheet<List<TrustedContact>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _Pf.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ContactSheet(contact: contact),
    );
    if (list != null && mounted) {
      setState(() => _contacts = Future.value(list));
      _snack(contact == null ? 'Contacto añadido' : 'Contacto actualizado');
    }
  }

  Future<void> _deleteContact(TrustedContact c, int total) async {
    // Regla obligatoria: siempre debe quedar al menos un contacto
    if (total <= 1) {
      _snack('Debes conservar al menos un contacto de confianza');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _Pf.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('¿Eliminar a ${c.name}?', style: _hd(18)),
        content: Text('Ya no podrás avisarle desde Ayuda.', style: _tx(14, h: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancelar', style: _tx(14, w: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _Pf.terracotta),
            child: Text('Eliminar',
                style: _tx(14, w: FontWeight.w700, c: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final list = await ContactsService().remove(c.id);
      if (!mounted) return;
      setState(() => _contacts = Future.value(list));
      messenger.showSnackBar(const SnackBar(content: Text('Contacto eliminado')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  // ---------------- Pantalla ----------------

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>(); // se redibuja al cambiar el tema
    final user = context.watch<AuthProvider>().user;
    final name = (_nameOverride ?? user?.displayName ?? '').trim();
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: _Pf.bg,
      appBar: AppBar(
        backgroundColor: _Pf.bg.withValues(alpha: 0.92),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 64,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.arrow_back_ios_new, size: 18, color: _Pf.ink),
        ),
        title: Text('Perfil y ajustes', style: _hd(18, ls: -0.45)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _profileCard(name, email),
                const SizedBox(height: 20),
                _contactsCard(),
                const SizedBox(height: 20),
                // Sin const: así se redibujan al cambiar el tema
                _AiSwitchCard(),
                const SizedBox(height: 20),
                _ThemeSwitchCard(),
                const SizedBox(height: 20),
                _privacyCard(),
                const SizedBox(height: 20),
                _logoutButton(),
                const SizedBox(height: 4),
                _deleteAccountButton(),
                const SizedBox(height: 20),
                _legalLinksCard(),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_outline, size: 12, color: _Pf.body),
                    const SizedBox(width: 6),
                    Text('MindFlow', style: _tx(11, w: FontWeight.w500, ls: 0.22)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- Tarjeta de perfil ----------------

  Widget _profileCard(String name, String email) {
    return _Card(
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: _Pf.avatar, shape: BoxShape.circle),
            child: Text(_initials(name),
                style: _hd(22, w: FontWeight.w700, c: Colors.white)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(name.isEmpty ? 'Tu cuenta' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _hd(18, h: 1.45)),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: _Pf.cream,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _editProfile(name, email),
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: Icon(Icons.edit_outlined,
                              size: 14, color: _Pf.forest),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _tx(13, h: 1.5)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: _Pf.mintChip,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                            color: _Pf.avatar, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text('Cuenta activa',
                          style: _tx(11,
                              w: FontWeight.w600, c: _Pf.chipText, ls: 0.22, h: 1.45)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- Contactos de confianza ----------------

  Widget _contactsCard() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, size: 18, color: _Pf.terracotta),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Red de apoyo & contactos', style: _hd(18, h: 1.45)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Las personas a las que puedes avisar desde Ayuda cuando necesites '
            'hablar con alguien. Siempre debes tener al menos una.',
            style: _tx(13, h: 1.6),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<TrustedContact>>(
            future: _contacts,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                      child: CircularProgressIndicator(color: _Pf.forest)),
                );
              }
              if (snap.hasError) {
                final e = snap.error;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e is ApiException
                          ? e.message
                          : 'No se pudieron cargar tus contactos',
                      style: _tx(13, c: _Pf.terracotta),
                    ),
                    TextButton(
                      onPressed: _reloadContacts,
                      child: Text('Reintentar',
                          style: _tx(13, w: FontWeight.w700, c: _Pf.forest)),
                    ),
                  ],
                );
              }
              final list = snap.data ?? [];
              final full = list.length >= _maxContacts;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (list.isEmpty)
                    Text('Aún no tienes contactos de confianza guardados.',
                        style: _tx(13)),
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _contactTile(list[i], i, list.length),
                  ],
                  const SizedBox(height: 16),
                  Material(
                    color: _Pf.cream,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: full
                          ? () => _snack(
                              'Puedes tener hasta $_maxContacts contactos de confianza')
                          : () => _openContactForm(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_circle_outline,
                                size: 17,
                                color: full ? _Pf.body : _Pf.forest),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                full
                                    ? 'Llegaste al máximo de $_maxContacts contactos'
                                    : 'Añadir contacto de confianza',
                                textAlign: TextAlign.center,
                                style: _tx(14,
                                    w: FontWeight.w600,
                                    c: full ? _Pf.body : _Pf.forest),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _contactTile(TrustedContact c, int i, int total) {
    final alt = i.isOdd;
    final onlyOne = total <= 1;

    Widget action(IconData icon, String label, VoidCallback onTap, {Color? color}) {
      final col = color ?? _Pf.forest;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: col),
              const SizedBox(width: 5),
              Text(label, style: _tx(12, w: FontWeight.w600, c: col)),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 8),
      decoration: BoxDecoration(
        color: _Pf.contactBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: alt ? _Pf.sand : _Pf.mintChip,
                    shape: BoxShape.circle,
                  ),
                  child: Text(_initials(c.name),
                      style: _tx(15,
                          w: FontWeight.w600,
                          c: alt ? _Pf.sandText : _Pf.chipText)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _tx(15, w: FontWeight.w600, c: _Pf.ink, h: 1.35)),
                      const SizedBox(height: 2),
                      if (c.relation.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _Pf.tagBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(c.relation,
                              style: _tx(11,
                                  w: FontWeight.w500,
                                  c: _Pf.tagText,
                                  ls: 0.22,
                                  h: 1.45)),
                        ),
                      const SizedBox(height: 2),
                      Text(c.phone, style: _tx(13, ls: 0.3, h: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              action(Icons.call_outlined, 'Llamar', () => _call(c.phone)),
              action(Icons.edit_outlined, 'Editar',
                  () => _openContactForm(contact: c)),
              action(Icons.delete_outline, 'Eliminar',
                  () => _deleteContact(c, total),
                  color: onlyOne
                      ? _Pf.body.withValues(alpha: 0.45)
                      : _Pf.terracotta),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- Privacidad ----------------

  Widget _privacyCard() {
    Widget row(IconData icon, String text) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 16, color: _Pf.forest),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: _tx(13, h: 1.55))),
          ],
        );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration:
                    BoxDecoration(color: _Pf.iconBg, shape: BoxShape.circle),
                child: Icon(Icons.lock_outline, size: 17, color: _Pf.forest),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tu privacidad', style: _hd(18, h: 1.45)),
                    Text('Lo que sí puedes esperar de MindFlow', style: _tx(13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          row(Icons.qr_code_2,
              'Cuando compartes tu reporte con un especialista, no incluye lo que '
              'escribiste en tu diario.'),
          const SizedBox(height: 12),
          row(Icons.timer_outlined,
              'El enlace del reporte expira en 15 minutos y se corta al cerrar la ventana.'),
          const SizedBox(height: 12),
          row(Icons.https_outlined,
              'La comunicación con el servidor viaja por una conexión segura (HTTPS).'),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _Pf.note,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.shield_outlined, size: 16, color: _Pf.forest),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'MindFlow es una herramienta de acompañamiento. No sustituye la '
                    'atención de un psicólogo o psiquiatra profesional.',
                    style: _tx(13, h: 1.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- Enlaces legales ----------------

  Widget _legalLinksCard() {
    Widget link(IconData icon, String label, Uri uri) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => LegalLinks.open(context, uri),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
            child: Row(
              children: [
                Icon(icon, size: 17, color: _Pf.forest),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style: _tx(13.5,
                          w: FontWeight.w600, c: _Pf.forest, h: 1.4)),
                ),
                Icon(Icons.open_in_new, size: 14, color: _Pf.body),
              ],
            ),
          ),
        ),
      );
    }

    return _Card(
      child: Column(
        children: [
          link(Icons.description_outlined, LegalLinks.termsLabel, LegalLinks.terms),
          Divider(height: 1, color: _Pf.line),
          link(Icons.privacy_tip_outlined, LegalLinks.privacyLabel,
              LegalLinks.privacy),
        ],
      ),
    );
  }

  Widget _logoutButton() {
    return Material(
      color: _Pf.cream,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _logout,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout, size: 16, color: _Pf.forest),
              const SizedBox(width: 8),
              Text('Cerrar sesión',
                  style: _tx(15, w: FontWeight.w600, c: _Pf.forest)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Ventana: editar perfil ----------------

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.initialName, required this.email});

  final String initialName;
  final String email;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _name = TextEditingController(text: widget.initialName);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Escribe tu nombre (mínimo 2 letras)');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ProfileService().updateDisplayName(name);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Editar perfil', style: _hd(18)),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                style: _tx(14, c: _Pf.ink),
                decoration: _dec('Nombre'),
              ),
              const SizedBox(height: 12),
              Text('Correo: ${widget.email}', style: _tx(12.5)),
              Text('Por ahora el correo no se puede cambiar.',
                  style: _tx(11.5, c: _Pf.body.withValues(alpha: 0.7))),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: _tx(12.5, c: _Pf.terracotta)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: _Pf.forest,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Text('Guardar',
                        style: _tx(15, w: FontWeight.w700, c: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Ventana: añadir / editar contacto ----------------

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({this.contact});

  final TrustedContact? contact; // null = añadir

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late final _name = TextEditingController(text: widget.contact?.name ?? '');
  late final _phone = TextEditingController(text: widget.contact?.phone ?? '');
  late final _relation = TextEditingController(text: widget.contact?.relation ?? '');
  String? _error;
  bool _saving = false;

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
      err = 'Escribe el nombre del contacto';
    }
    else if (!RegExp(r'^\d{10}$').hasMatch(phone)) {
      err = 'El teléfono debe tener exactamente 10 dígitos';
    } else if (!_suggestions.contains(relation)) {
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
      final svc = ContactsService();
      final list = widget.contact == null
          ? await svc.add(name: name, phone: phone, relation: relation)
          : await svc.update(widget.contact!.id,
              name: name, phone: phone, relation: relation);
      if (!mounted) return;
      Navigator.of(context).pop(list);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.contact != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(editing ? 'Editar contacto' : 'Nuevo contacto de confianza',
                  style: _hd(18)),
              const SizedBox(height: 4),
              Text('Es alguien a quien puedes avisar desde Ayuda cuando lo necesites.',
                  style: _tx(12.5, h: 1.5)),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                style: _tx(14, c: _Pf.ink),
                decoration: _dec('Nombre'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                style: _tx(14, c: _Pf.ink),
                decoration: _dec('Teléfono', hint: '10 dígitos, ej. 5512345678'),
              ),
              const SizedBox(height: 12),
              Text('¿Quién es para ti?', style: _tx(13, w: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _suggestions)
                    ChoiceChip(
                      label: Text(s),
                      selected: _relation.text == s,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: _Pf.forest,
                      backgroundColor: _Pf.cream,
                      side: BorderSide(color: _Pf.line),
                      labelStyle: _tx(12.5,
                          w: FontWeight.w600,
                          c: _relation.text == s ? Colors.white : _Pf.forest),
                      onSelected: (_) => setState(() => _relation.text = s),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: _tx(12.5, c: _Pf.terracotta)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: _Pf.forest,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Text(editing ? 'Guardar cambios' : 'Añadir contacto',
                        style: _tx(15, w: FontWeight.w700, c: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Tarjeta base ----------------

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _Pf.card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _Pf.forest.withValues(alpha: 0.07),
            blurRadius: 20,
            spreadRadius: -2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ---------------- Switch: análisis con IA ----------------

class _AiSwitchCard extends StatefulWidget {
  const _AiSwitchCard();

  @override
  State<_AiSwitchCard> createState() => _AiSwitchCardState();
}

class _AiSwitchCardState extends State<_AiSwitchCard> {
  final _service = AiConsentService();
  bool _value = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _service.get();
      if (mounted) setState(() => _value = v);
    } on ApiException {
      // Si falla, se queda apagado (lo más privado).
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(bool v) async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _value = v;
      _saving = true;
    });
    try {
      final saved = await _service.set(v);
      if (mounted) setState(() => _value = saved);
      messenger.showSnackBar(SnackBar(
        content: Text(saved
            ? 'Análisis con IA activado'
            : 'Análisis con IA desactivado. Tus textos ya no se envían.'),
      ));
    } on ApiException catch (e) {
      if (mounted) setState(() => _value = !v); // vuelve al valor anterior
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: _Pf.iconBg, shape: BoxShape.circle),
            child: Icon(Icons.auto_awesome, size: 17, color: _Pf.forest),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Análisis con IA', style: _hd(16, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  'Si lo activas, un servicio de IA lee tus registros de la semana '
                  'para escribir un resumen. Si lo apagas, no se envía nada y verás '
                  'una observación sencilla.',
                  style: _tx(12.5, h: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (_loading)
            SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: _Pf.forest))
          else
            Switch(
              value: _value,
              activeThumbColor: _Pf.forest,
              onChanged: _saving ? null : _toggle,
            ),
        ],
      ),
    );
  }
}

// ---------------- Switch: modo oscuro ----------------

class _ThemeSwitchCard extends StatelessWidget {
  const _ThemeSwitchCard();

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();

    return _Card(
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: _Pf.iconBg, shape: BoxShape.circle),
            child: Icon(
              theme.isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              size: 17,
              color: _Pf.forest,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Modo oscuro', style: _hd(16, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  'Cambia los colores de la app para que sean más suaves de noche.',
                  style: _tx(12.5, h: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: theme.isDark,
            activeThumbColor: _Pf.forest,
            onChanged: (v) => theme.setDark(v),
          ),
        ],
      ),
    );
  }
}
// ---------------- Ventana: confirmar eliminación de cuenta ----------------

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _match => _ctrl.text.trim().toUpperCase() == 'ELIMINAR';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _Pf.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text('¿Eliminar tu cuenta?', style: _hd(18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Se borrarán para siempre tu perfil, tus registros del diario, tus '
            'análisis y tus contactos de confianza. Esta acción no se puede deshacer.',
            style: _tx(14, h: 1.5),
          ),
          const SizedBox(height: 14),
          Text('Escribe ELIMINAR para confirmar:',
              style: _tx(13, w: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            style: _tx(14, c: _Pf.ink),
            decoration: _dec('ELIMINAR'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancelar', style: _tx(14, w: FontWeight.w600)),
        ),
        FilledButton(
          onPressed: _match ? () => Navigator.of(context).pop(true) : null,
          style: FilledButton.styleFrom(backgroundColor: _Pf.terracotta),
          child: Text('Eliminar cuenta',
              style: _tx(14, w: FontWeight.w700, c: Colors.white)),
        ),
      ],
    );
  }
}