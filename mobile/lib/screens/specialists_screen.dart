import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_theme.dart';
import '../data/specialist_service.dart';
import '../providers/theme_controller.dart';

// Paleta propia de la pantalla, con variantes clara y oscura.
class _S {
  static bool get _dark => ThemeController.instance.isDark;

  static bool get dark => _dark;

  static Color get bg => _dark ? AppColors.darkBg : const Color(0xFFF4EBDD);
  static Color get card => _dark ? AppColors.darkCard : Colors.white;
  static Color get ink => _dark ? AppColors.darkInk : const Color(0xFF1A2421);
  static Color get body => _dark ? AppColors.darkBody : const Color(0xFF263B30);
  static Color get muted => _dark ? AppColors.darkMuted : const Color(0xFF566A60);
  static Color get accent => _dark ? AppColors.darkAccent : const Color(0xFF3B6E51);
  static Color get forest => _dark ? AppColors.darkForest : const Color(0xFF1E3A2B);
  static Color get border => _dark ? AppColors.darkBorder : const Color(0xFFD1E2D6);
  static Color get cardBorder =>
      _dark ? AppColors.darkBorder : const Color(0xFFE4D8C7);
  static Color get mint => _dark ? AppColors.darkMint : const Color(0xFFE4F0E7);
  static Color get cream =>
      _dark ? AppColors.darkSurfaceAlt : const Color(0xFFF6EDDF);
  static Color get terracotta =>
      _dark ? AppColors.darkTerracotta : const Color(0xFFC87355);
  static Color get mapBg =>
      _dark ? const Color(0xFF1B2721) : const Color(0xFFE9E1D3);
  static Color get chip =>
      _dark ? const Color(0xFF2D4237) : const Color(0xFFE7EFE7);
}

TextStyle _st(
  double size, {
  FontWeight w = FontWeight.w400,
  Color? c,
  double? h,
  double? ls,
}) => GoogleFonts.inter(
  fontSize: size,
  fontWeight: w,
  color: c ?? _S.muted,
  height: h,
  letterSpacing: ls,
);

TextStyle _sn(
  double size, {
  FontWeight w = FontWeight.w800,
  Color? c,
  double? h,
  double? ls,
}) => GoogleFonts.nunitoSans(
  fontSize: size,
  fontWeight: w,
  color: c ?? _S.ink,
  height: h,
  letterSpacing: ls,
);

enum _Phase { locating, ready, denied, deniedForever, serviceOff, error }

class SpecialistsScreen extends StatefulWidget {
  const SpecialistsScreen({super.key});

  @override
  State<SpecialistsScreen> createState() => _SpecialistsScreenState();
}

class _SpecialistsScreenState extends State<SpecialistsScreen> {
  final MapController _map = MapController();
  final SpecialistService _service = SpecialistService.instance;

  _Phase _phase = _Phase.locating;
  LatLng? _user;
  List<SpecialistPlace> _places = const [];
  double _radius = 5000;
  String? _locationError;
  String? _searchError;
  String? _selectedId;
  bool _locating = false;
  bool _loadingPlaces = false;
  int _requestId = 0;

  static const _radii = [3000.0, 5000.0, 10000.0, 20000.0];

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    if (_locating) return;
    _locating = true;
    // Invalida cualquier búsqueda anterior que siga en curso.
    _requestId++;
    if (mounted) {
      setState(() {
        _phase = _Phase.locating;
        _locationError = null;
      });
    }

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (!mounted) return;
        setState(() => _phase = _Phase.serviceOff);
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() => _phase = _Phase.deniedForever);
        return;
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        if (!mounted) return;
        setState(() => _phase = _Phase.denied);
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }

      if (position == null) {
        throw const SpecialistException(
          'No pudimos obtener tu ubicación. Acércate a una ventana o activa el GPS e intenta de nuevo.',
        );
      }

      if (!mounted) return;
      final center = LatLng(position.latitude, position.longitude);
      setState(() {
        _user = center;
        _phase = _Phase.ready;
      });
      await _loadPlaces();
    } on SpecialistException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _locationError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _locationError =
            'No pudimos obtener tu ubicación. Revisa los permisos del sistema e intenta de nuevo.';
      });
    } finally {
      _locating = false;
    }
  }

  Future<void> _loadPlaces() async {
    final center = _user;
    if (center == null) return;

    final requestId = ++_requestId;
    setState(() {
      _loadingPlaces = true;
      _searchError = null;
      _selectedId = null;
      _places = const [];
    });

    try {
      final places = await _service.nearby(
        center: center,
        radiusMeters: _radius,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() => _places = places);
      if (places.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || requestId != _requestId) return;
          if (_phase != _Phase.ready) return;
          final bounds = LatLngBounds.fromPoints([
            center,
            ...places.map((place) => place.point),
          ]);
          _map.fitCamera(
            CameraFit.bounds(
              bounds: bounds,
              padding: const EdgeInsets.fromLTRB(42, 42, 42, 72),
              maxZoom: 15.5,
            ),
          );
        });
      }
    } on SpecialistException catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _places = const [];
        _searchError = e.message;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _places = const [];
        _searchError =
            'No pudimos consultar los consultorios. Revisa tu conexión e intenta de nuevo.';
      });
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loadingPlaces = false);
      }
    }
  }

  void _setRadius(double value) {
    if (_radius == value) return;
    setState(() => _radius = value);
    _loadPlaces();
  }

  void _openPlace(SpecialistPlace place) {
    setState(() => _selectedId = place.id);
    _map.move(place.point, 16.4);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _S.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _PlaceSheet(place: place),
    );
  }

  Future<void> _openOsmCopyright() async {
    try {
      await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // La atribución sigue visible aunque el navegador no esté disponible.
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeController>();
    return Scaffold(
      backgroundColor: _S.bg,
      appBar: _header(),
      body: switch (_phase) {
        _Phase.locating => _centeredState(
          icon: Icons.my_location,
          title: 'Ubicando consultorios cercanos',
          message: 'Usamos tu ubicación solo para buscar consultorios cercanos.',
          loading: true,
        ),
        _Phase.denied => _centeredState(
          icon: Icons.location_off_outlined,
          title: 'Necesitamos tu ubicación',
          message:
              'Para mostrarte solo los especialistas que están cerca de ti, permite el acceso a la ubicación.',
          actions: [
            _primaryAction('Permitir ubicación', _locate),
          ],
        ),
        _Phase.deniedForever => _centeredState(
          icon: Icons.location_off_outlined,
          title: 'Ubicación bloqueada',
          message:
              'El permiso está desactivado. Puedes activarlo en los ajustes del sistema y volver a intentarlo.',
          actions: [
            _primaryAction('Abrir ajustes', () async {
              await Geolocator.openAppSettings();
            }),
            _secondaryAction('Volver a intentar', _locate),
          ],
        ),
        _Phase.serviceOff => _centeredState(
          icon: Icons.location_searching,
          title: 'Activa la ubicación',
          message:
              'Enciende el GPS o la ubicación del teléfono para buscar consultorios cercanos.',
          actions: [
            _primaryAction('Activar ubicación', () async {
              await Geolocator.openLocationSettings();
            }),
            _secondaryAction('Volver a intentar', _locate),
          ],
        ),
        _Phase.error => _centeredState(
          icon: Icons.explore_off_outlined,
          title: 'No pudimos ubicarte',
          message: _locationError ?? 'Intenta de nuevo en unos momentos.',
          actions: [
            _primaryAction('Volver a intentar', _locate),
          ],
        ),
        _Phase.ready => _readyBody(),
      },
    );
  }

  PreferredSizeWidget _header() {
    return AppBar(
      backgroundColor: _S.bg.withValues(alpha: 0.94),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 64,
      titleSpacing: 4,
      shape: Border(
        bottom: BorderSide(color: _S.border.withValues(alpha: 0.6)),
      ),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new, size: 19),
        color: _S.forest,
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _S.forest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.place_outlined, size: 19, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'MINDFLOW · ESPECIALISTAS',
                  overflow: TextOverflow.ellipsis,
                  style: _st(9.5, w: FontWeight.w700, c: _S.muted, ls: 0.8),
                ),
                Text('Cerca de ti', style: _sn(17, c: _S.forest)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _readyBody() {
    return Column(
      children: [
        _summaryBar(),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _user!,
                  initialZoom: 14.2,
                  minZoom: 4,
                  maxZoom: 18.5,
                  backgroundColor: _S.mapBg,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, _) => setState(() => _selectedId = null),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.mobile',
                    maxZoom: 19,
                    tileBuilder: _S.dark ? darkModeTileBuilder : null,
                  ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: _user!,
                        radius: 60,
                        useRadiusInMeter: true,
                        color: _S.accent.withValues(alpha: 0.12),
                        borderColor: _S.accent.withValues(alpha: 0.35),
                        borderStrokeWidth: 1,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _user!,
                        width: 24,
                        height: 24,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _S.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                      for (final place in _places)
                        Marker(
                          point: place.point,
                          width: 42,
                          height: 46,
                          alignment: Alignment.topCenter,
                          child: _MapPin(
                            place: place,
                            selected: place.id == _selectedId,
                            onTap: () => _openPlace(place),
                          ),
                        ),
                    ],
                  ),
                  SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap contributors',
                    textStyle: _st(8.5, c: _S.muted),
                    backgroundColor: _S.card.withValues(alpha: 0.9),
                    foregroundColor: _S.muted,
                    onTap: _openOsmCopyright,
                  ),
                ],
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _MapButton(
                  icon: Icons.my_location,
                  tooltip: 'Centrar en mi ubicación',
                  onTap: () => _map.move(_user!, 15.2),
                ),
              ),
              if (_places.isEmpty &&
                  !_loadingPlaces &&
                  _searchError == null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 38,
                  child: _mapEmptyHint(),
                ),
            ],
          ),
        ),
        _placesPanel(),
      ],
    );
  }

  Widget _summaryBar() {
    final km = _radius / 1000;
    final kmLabel = km == km.roundToDouble()
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);

    final text = _loadingPlaces
        ? 'Buscando consultorios…'
        : _places.isEmpty
        ? 'Sin consultorios en $kmLabel km'
        : '${_places.length} ${_places.length == 1 ? 'consultorio' : 'consultorios'} '
              'en $kmLabel km';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 10),
      decoration: BoxDecoration(
        color: _S.card,
        border: Border(bottom: BorderSide(color: _S.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.near_me_outlined, size: 16, color: _S.accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  text,
                  style: _st(12.5, w: FontWeight.w700, c: _S.forest),
                ),
              ),
              if (_loadingPlaces)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _S.accent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final radius in _radii) ...[
                  _RadiusChip(
                    label: '${(radius / 1000).toStringAsFixed(0)} km',
                    selected: radius == _radius,
                    onTap: () => _setRadius(radius),
                  ),
                  if (radius != _radii.last) const SizedBox(width: 7),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapEmptyHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _S.card.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _S.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 17, color: _S.accent),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Prueba con un radio más amplio para encontrar más opciones.',
              style: _st(11.5, c: _S.body, h: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _placesPanel() {
    return Container(
      decoration: BoxDecoration(
        color: _S.bg,
        border: Border(top: BorderSide(color: _S.border)),
      ),
      child: SizedBox(
        height: 246,
        child: _loadingPlaces && _places.isEmpty
            ? const Center(
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            : _searchError != null
            ? _panelMessage(
                icon: Icons.cloud_off_outlined,
                title: 'No pudimos cargar los consultorios',
                message: _searchError!,
                onRetry: _loadPlaces,
              )
            : _places.isEmpty
            ? _panelMessage(
                icon: Icons.search_off,
                title: 'Aún no hay consultorios registrados aquí',
                message:
                    'OpenStreetMap no tiene consultorios de especialistas en este radio. '
                    'Amplía la distancia o intenta desde otra zona.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
                itemCount: _places.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final place = _places[index];
                  return _PlaceTile(
                    place: place,
                    selected: place.id == _selectedId,
                    onTap: () => _openPlace(place),
                  );
                },
              ),
      ),
    );
  }

  Widget _panelMessage({
    required IconData icon,
    required String title,
    required String message,
    VoidCallback? onRetry,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 28, color: _S.accent),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: _sn(14.5, h: 1.25),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: _st(11.5, h: 1.5),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: _S.accent),
              child: Text(
                'Reintentar',
                style: _st(12, w: FontWeight.w700, c: _S.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _centeredState({
    required IconData icon,
    required String title,
    required String message,
    bool loading = false,
    List<Widget> actions = const [],
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
            decoration: BoxDecoration(
              color: _S.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _S.cardBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: _S.mint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: loading
                      ? Padding(
                          padding: const EdgeInsets.all(19),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: _S.accent,
                          ),
                        )
                      : Icon(icon, size: 28, color: _S.accent),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: _sn(18, h: 1.25),
                ),
                const SizedBox(height: 7),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: _st(12.5, h: 1.6),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    actions[i],
                  ],
                ],
                if (loading) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Esto puede tardar unos segundos.',
                    style: _st(10.5, c: _S.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryAction(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: _S.forest,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.my_location, size: 17),
        label: Text(
          label,
          style: _st(12.5, w: FontWeight.w700, c: Colors.white),
        ),
      ),
    );
  }

  Widget _secondaryAction(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: _S.forest,
          side: BorderSide(color: _S.border),
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: _st(12.5, w: FontWeight.w700, c: _S.forest),
        ),
      ),
    );
  }
}

// ------------------------------ Piezas de UI ------------------------------

class _RadiusChip extends StatelessWidget {
  const _RadiusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _S.forest : _S.chip,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? _S.forest : _S.border.withValues(alpha: 0.7),
          ),
        ),
        child: Text(
          label,
          style: _st(
            11,
            w: FontWeight.w700,
            c: selected ? Colors.white : _S.forest,
          ),
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  final SpecialistPlace place;
  final bool selected;
  final VoidCallback onTap;

  static IconData _icon(SpecialistKind kind) => switch (kind) {
    SpecialistKind.psychologist => Icons.psychology_outlined,
    SpecialistKind.psychiatrist => Icons.medical_services_outlined,
    SpecialistKind.psychotherapist => Icons.forum_outlined,
    SpecialistKind.clinic => Icons.local_hospital_outlined,
    SpecialistKind.hospital => Icons.local_hospital,
    SpecialistKind.support => Icons.favorite_border,
    SpecialistKind.other => Icons.person_outline,
  };

  @override
  Widget build(BuildContext context) {
    final color = selected ? _S.terracotta : _S.accent;
    // En modo oscuro los pines son claros, así que el icono va en oscuro.
    final iconColor = _S.dark ? AppColors.darkBg : Colors.white;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: selected ? 40 : 34,
            height: selected ? 40 : 34,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: selected ? 10 : 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              _icon(place.kind),
              size: selected ? 20 : 17,
              color: iconColor,
            ),
          ),
          CustomPaint(
            size: const Size(10, 6),
            painter: _PinTipPainter(color),
          ),
        ],
      ),
    );
  }
}

class _PinTipPainter extends CustomPainter {
  const _PinTipPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_PinTipPainter oldDelegate) => oldDelegate.color != color;
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _S.card,
        borderRadius: BorderRadius.circular(13),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _S.cardBorder),
            ),
            child: Icon(icon, size: 20, color: _S.forest),
          ),
        ),
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  final SpecialistPlace place;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _S.mint : _S.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _S.accent.withValues(alpha: 0.5) : _S.cardBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _S.mint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _S.border),
                ),
                child: Icon(
                  _MapPin._icon(place.kind),
                  size: 18,
                  color: _S.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _st(12.5, w: FontWeight.w700, c: _S.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${place.kind.label} · ${place.distanceLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _st(10.5, w: FontWeight.w600, c: _S.accent),
                    ),
                    if (place.address != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        place.address!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _st(10.5, c: _S.muted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, size: 19, color: _S.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceSheet extends StatelessWidget {
  const _PlaceSheet({required this.place});

  final SpecialistPlace place;

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('sin aplicación');
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo abrir esta opción')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = place.phone?.replaceAll(RegExp(r'[^\d+]'), '');
    final website = place.website;
    final websiteUri = website == null
        ? null
        : Uri.tryParse(
            website.startsWith('http://') || website.startsWith('https://')
                ? website
                : 'https://$website',
          );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: _S.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: _S.mint,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: _S.border),
                  ),
                  child: Icon(
                    _MapPin._icon(place.kind),
                    size: 22,
                    color: _S.accent,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.name,
                        style: _sn(17, h: 1.25),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${place.kind.label} · a ${place.distanceLabel}',
                        style: _st(
                          11.5,
                          w: FontWeight.w700,
                          c: _S.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (place.address != null)
              _InfoRow(
                icon: Icons.place_outlined,
                text: place.address!,
              ),
            if (phone != null && phone.isNotEmpty)
              _InfoRow(
                icon: Icons.phone_outlined,
                text: place.phone!,
              ),
            if (website != null)
              _InfoRow(
                icon: Icons.language,
                text: website,
              ),
            if (place.openingHours != null)
              _InfoRow(
                icon: Icons.schedule_outlined,
                text: place.openingHours!,
              ),
            const SizedBox(height: 12),
            if (phone != null && phone.isNotEmpty)
              _sheetAction(
                icon: Icons.call_outlined,
                label: 'Llamar',
                onTap: () => _open(context, Uri.parse('tel:$phone')),
              ),
            if (websiteUri != null)
              _sheetAction(
                icon: Icons.public,
                label: 'Abrir sitio web',
                onTap: () => _open(context, websiteUri),
              ),
            _sheetAction(
              icon: Icons.directions_outlined,
              label: 'Cómo llegar',
              onTap: () => _open(
                context,
                Uri.parse(
                  'https://www.google.com/maps/dir/?api=1'
                  '&destination=${place.point.latitude},${place.point.longitude}',
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: _S.cream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _S.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 16, color: _S.accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Datos de OpenStreetMap. MindFlow no verifica este directorio: '
                      'confirma los datos y la atención antes de acudir.',
                      style: _st(10.5, h: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.favorite_border,
                  size: 15,
                  color: _S.terracotta,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Si estás en crisis, llama al 911 o a la Línea de la Vida '
                    '(800 911 2000).',
                    style: _st(
                      10.5,
                      w: FontWeight.w600,
                      c: _S.terracotta,
                      h: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: _S.forest,
            side: BorderSide(color: _S.border),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.centerLeft,
          ),
          icon: Icon(icon, size: 18),
          label: Text(
            label,
            style: _st(12.5, w: FontWeight.w700, c: _S.forest),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _S.muted),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: _st(12, c: _S.body, h: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
