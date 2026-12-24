import 'dart:async';
import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/freight_route.dart';

const _routePurple = Color(0xFF6C2BD9);
const _streetBlue = Color(0xFF3DDCFF);
const _userCyan = Color(0xFF2EC4E0);

/// Waze-style route overview and turn-by-turn map for a freight address.
class FreightNavigationPage extends StatefulWidget {
  const FreightNavigationPage({
    super.key,
    required this.route,
    this.loadTiles = true,
  });

  final FreightRoute route;
  final bool loadTiles;

  @override
  State<FreightNavigationPage> createState() => _FreightNavigationPageState();
}

class _FreightNavigationPageState extends State<FreightNavigationPage> {
  final _map = MapController();
  StreamSubscription<Position>? _positions;
  var _overview = false;
  var _muted = false;
  var _speedKmh = 0;
  late FreightLatLng _user;
  var _heading = 0.0;

  FreightRoute get _route => widget.route;

  @override
  void initState() {
    super.initState();
    _user = _route.origin;
    _heading = _bearing(
      _route.origin,
      _route.points.length > 1 ? _route.points[1] : _route.destination,
    );
    _listenToLocation();
    _afterFrame(_showNavigation);
  }

  @override
  void dispose() {
    _positions?.cancel();
    _map.dispose();
    super.dispose();
  }

  Future<void> _listenToLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      _positions =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              distanceFilter: 4,
            ),
          ).listen((position) {
            if (!mounted) return;
            setState(() {
              _user = FreightLatLng(position.latitude, position.longitude);
              _speedKmh = position.speed.isFinite
                  ? (position.speed * 3.6).round().clamp(0, 240)
                  : 0;
          if (position.speed > 1 &&
              position.heading.isFinite &&
              position.heading >= 0) {
            _heading = position.heading;
          }
            });
            if (!_overview) _showNavigation();
          });
    } catch (_) {
      // The route still draws from the resolved origin.
    }
  }

  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      action();
      WidgetsBinding.instance.addPostFrameCallback((_) => action());
    });
  }

  void _showNavigation() {
    if (!mounted) return;
    try {
      _map.moveAndRotate(
        _latLng(_pointAhead(_user, _heading, 160)),
        16.1,
        -_heading,
      );
    } catch (_) {
      // The map applies the same camera again after the first frame.
    }
  }

  void _showOverview() {
    final points = [for (final point in _route.points) _latLng(point)];
    if (points.length < 2) return;
    try {
      _map.rotate(0);
    } catch (_) {}
    try {
      _map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.fromLTRB(36, 36, 36, 120),
        ),
      );
      final camera = _map.camera;
      _map.move(camera.center, camera.zoom);
    } catch (_) {}
  }

  void _openOverview() {
    setState(() => _overview = true);
    _afterFrame(_showOverview);
  }

  void _recenter() {
    setState(() => _overview = false);
    _afterFrame(_showNavigation);
  }

  @override
  Widget build(BuildContext context) {
    final step = _route.nextStep;
    final street = (step?.street.trim().isNotEmpty ?? false)
        ? step!.street
        : _route.headerStreet;
    final maneuverMeters = step?.distanceMeters ?? 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('freight_navigation'),
        backgroundColor: Colors.black,
        body: Column(
          children: [
            _InstructionHeader(
              meters: maneuverMeters,
              street: street,
              maneuver: step?.maneuver ?? 'straight',
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: _latLng(_user),
                      initialZoom: 16.1,
                      initialRotation: -_heading,
                      backgroundColor: const Color(0xFFF4F3EF),
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all,
                      ),
                      onPositionChanged: (camera, gesture) {
                        if (gesture && !_overview && camera.zoom < 14.4) {
                          _openOverview();
                        }
                      },
                    ),
                    children: [
                      if (widget.loadTiles)
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.pouapp.app',
                          panBuffer: 2,
                          keepBuffer: 4,
                        ),
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: [
                              for (final point in _route.points) _latLng(point),
                            ],
                            color: _routePurple,
                            strokeWidth: 7,
                            borderStrokeWidth: 1.2,
                            borderColor: const Color(0xFF4E1AA8),
                          ),
                        ],
                      ),
                      MarkerLayer(
                        rotate: true,
                        markers: [
                          Marker(
                            point: _latLng(_route.destination),
                            width: 42,
                            height: 42,
                            child: const _FinishFlag(),
                          ),
                          Marker(
                            point: _latLng(_user),
                            width: 54,
                            height: 54,
                            child: Transform.rotate(
                              angle: _overview ? _heading * math.pi / 180 : 0,
                              child: const _UserArrow(),
                            ),
                          ),
                          if (!_overview) ..._streetMarkers(),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 14,
                    left: 14,
                    child: _RoundMapButton(
                      onTap: () => _map.rotate(0),
                      child: const _CompassNeedle(),
                    ),
                  ),
                  if (!_overview) ...[
                    Positioned(
                      top: 14,
                      right: 14,
                      child: Column(
                        children: [
                          _RoundMapButton(
                            onTap: () {},
                            child: const Icon(
                              Icons.ios_share_rounded,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _RoundMapButton(
                            onTap: () {},
                            child: const Icon(
                              Icons.music_note_rounded,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _RoundMapButton(
                            onTap: () => setState(() => _muted = !_muted),
                            child: Icon(
                              _muted
                                  ? Icons.volume_off_rounded
                                  : Icons.volume_up_rounded,
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 18,
                      child: _SpeedBadge(kmh: _speedKmh),
                    ),
                    Positioned(
                      right: 16,
                      bottom: 18,
                      child: const _ReportButton(),
                    ),
                  ],
                ],
              ),
            ),
            if (_overview)
              _OverviewBar(
                durationSeconds: _route.durationSeconds,
                distanceMeters: _route.distanceMeters,
                onRecenter: _recenter,
              )
            else
              _NavigationBar(
                durationSeconds: _route.durationSeconds,
                distanceMeters: _route.distanceMeters,
                onOverview: _openOverview,
              ),
          ],
        ),
      ),
    );
  }

  List<Marker> _streetMarkers() {
    final labels = <Marker>[];
    final current = _route.headerStreet;
    final next = _route.steps
        .map((step) => step.street.trim())
        .firstWhere(
          (street) => street.isNotEmpty && street != current,
          orElse: () => '',
        );
    if (next.isNotEmpty && _route.steps.length > 1) {
      labels.add(
        Marker(
          point: _latLng(_route.steps[1].location),
          width: 190,
          height: 64,
          child: _StreetBubble(title: next, filled: false),
        ),
      );
    }
    return labels;
  }
}

class _InstructionHeader extends StatelessWidget {
  const _InstructionHeader({
    required this.meters,
    required this.street,
    required this.maneuver,
    required this.onBack,
  });

  final double meters;
  final String street;
  final String maneuver;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: Colors.black,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, top + 6, 16, 14),
        child: Row(
          children: [
            IconButton(
              key: const Key('freight_navigation_back'),
              onPressed: onBack,
              icon: _TurnArrow(maneuver: maneuver),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatNavDistance(meters, compact: true),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      street,
                      maxLines: 1,
                      style: const TextStyle(
                        color: _streetBlue,
                        fontSize: 26,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavigationBar extends StatelessWidget {
  const _NavigationBar({
    required this.durationSeconds,
    required this.distanceMeters,
    required this.onOverview,
  });

  final double durationSeconds;
  final double distanceMeters;
  final VoidCallback onOverview;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final arrival = DateTime.now().add(
      Duration(seconds: durationSeconds.round()),
    );
    final time =
        '${arrival.hour.toString().padLeft(2, '0')}:${arrival.minute.toString().padLeft(2, '0')}';
    return Material(
      color: Colors.white,
      child: InkWell(
        key: const Key('freight_navigation_eta'),
        onTap: onOverview,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
          child: Row(
            children: [
              const _BottomCircle(icon: Icons.search_rounded),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      time,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 28,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatNavDuration(durationSeconds)}  •  ${formatNavDistance(distanceMeters)}',
                      style: const TextStyle(
                        color: Color(0xFF5C5C5C),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const _BottomCircle(icon: Icons.alt_route_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewBar extends StatelessWidget {
  const _OverviewBar({
    required this.durationSeconds,
    required this.distanceMeters,
    required this.onRecenter,
  });

  final double durationSeconds;
  final double distanceMeters;
  final VoidCallback onRecenter;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Material(
      color: const Color(0xFFF3F3F3),
      child: InkWell(
        key: const Key('freight_navigation_recenter'),
        onTap: onRecenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 14 + bottom),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: Color(0xFF4A4A4A),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.navigation_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Re-center',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 22,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatNavDuration(durationSeconds)}  •  ${formatNavDistance(distanceMeters)}',
                    style: const TextStyle(
                      color: Color(0xFF5C5C5C),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 48, height: 48, child: Center(child: child)),
      ),
    );
  }
}

class _BottomCircle extends StatelessWidget {
  const _BottomCircle({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: const BoxDecoration(
        color: Color(0xFFF1F1F1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: const Color(0xFF4A4A4A)),
    );
  }
}

class _SpeedBadge extends StatelessWidget {
  const _SpeedBadge({required this.kmh});

  final int kmh;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: const BoxDecoration(
        color: Color(0xFF3A3A3A),
        shape: BoxShape.circle,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$kmh',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              height: 1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Text(
            'km/h',
            style: TextStyle(color: Colors.white, fontSize: 12, height: 1.1),
          ),
        ],
      ),
    );
  }
}

class _ReportButton extends StatelessWidget {
  const _ReportButton();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        color: const Color(0xFFFFD54A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.warning_amber_rounded,
        size: 34,
        color: Colors.black,
      ),
    );
  }
}

class _StreetBubble extends StatelessWidget {
  const _StreetBubble({required this.title, required this.filled});

  final String title;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: filled ? const Color(0xFF5B2BB5) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 6,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: filled ? Colors.white : Colors.black,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _UserArrow extends StatelessWidget {
  const _UserArrow();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _UserArrowPainter());
  }
}

class _UserArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = ui.Path()
      ..moveTo(size.width * 0.50, size.height * 0.08)
      ..lineTo(size.width * 0.86, size.height * 0.86)
      ..lineTo(size.width * 0.50, size.height * 0.68)
      ..lineTo(size.width * 0.14, size.height * 0.86)
      ..close();
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width * 0.46,
      Paint()..color = const Color(0x332EC4E0),
    );
    canvas.drawPath(path, Paint()..color = _userCyan);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FinishFlag extends StatelessWidget {
  const _FinishFlag();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _FinishFlagPainter());
  }
}

class _FinishFlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final pole = Paint()
      ..color = const Color(0xFF222222)
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(size.width * 0.28, size.height * 0.12),
      Offset(size.width * 0.28, size.height * 0.92),
      pole,
    );
    const cells = 4;
    final cell = size.width * 0.14;
    for (var row = 0; row < cells; row++) {
      for (var col = 0; col < cells; col++) {
        final dark = (row + col).isEven;
        canvas.drawRect(
          Rect.fromLTWH(
            size.width * 0.30 + col * cell,
            size.height * 0.12 + row * cell,
            cell,
            cell,
          ),
          Paint()..color = dark ? Colors.black : Colors.white,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CompassNeedle extends StatelessWidget {
  const _CompassNeedle();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(22, 22), painter: _CompassPainter());
  }
}

class _CompassPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final north = ui.Path()
      ..moveTo(size.width / 2, 1)
      ..lineTo(size.width * 0.68, size.height * 0.52)
      ..lineTo(size.width * 0.32, size.height * 0.52)
      ..close();
    final south = ui.Path()
      ..moveTo(size.width / 2, size.height - 1)
      ..lineTo(size.width * 0.68, size.height * 0.48)
      ..lineTo(size.width * 0.32, size.height * 0.48)
      ..close();
    canvas.drawPath(north, Paint()..color = const Color(0xFFE23B3B));
    canvas.drawPath(south, Paint()..color = const Color(0xFFB0B0B0));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

LatLng _latLng(FreightLatLng point) => LatLng(point.latitude, point.longitude);

FreightLatLng _pointAhead(FreightLatLng from, double heading, double meters) {
  const earth = 6378137.0;
  final bearing = heading * math.pi / 180;
  final lat1 = from.latitude * math.pi / 180;
  final lng1 = from.longitude * math.pi / 180;
  final ang = meters / earth;
  final lat2 = math.asin(
    math.sin(lat1) * math.cos(ang) +
        math.cos(lat1) * math.sin(ang) * math.cos(bearing),
  );
  final lng2 =
      lng1 +
      math.atan2(
        math.sin(bearing) * math.sin(ang) * math.cos(lat1),
        math.cos(ang) - math.sin(lat1) * math.sin(lat2),
      );
  return FreightLatLng(lat2 * 180 / math.pi, lng2 * 180 / math.pi);
}

double _bearing(FreightLatLng from, FreightLatLng to) {
  final lat1 = from.latitude * math.pi / 180;
  final lat2 = to.latitude * math.pi / 180;
  final dLng = (to.longitude - from.longitude) * math.pi / 180;
  final y = math.sin(dLng) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

class _TurnArrow extends StatelessWidget {
  const _TurnArrow({required this.maneuver});

  final String maneuver;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(42, 42),
      painter: _TurnArrowPainter(maneuver),
    );
  }
}

class _TurnArrowPainter extends CustomPainter {
  const _TurnArrowPainter(this.maneuver);

  final String maneuver;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final value = maneuver.toLowerCase();
    final left = value.contains('left');
    final right = value.contains('right');
    final path = ui.Path();
    if (left || right) {
      final dir = left ? -1.0 : 1.0;
      path
        ..moveTo(size.width * 0.50, size.height * 0.86)
        ..lineTo(size.width * 0.50, size.height * 0.42)
        ..quadraticBezierTo(
          size.width * 0.50,
          size.height * 0.22,
          size.width * (0.50 + dir * 0.28),
          size.height * 0.22,
        );
      canvas.drawPath(path, paint);
      final tipX = size.width * (0.50 + dir * 0.34);
      final head = ui.Path()
        ..moveTo(tipX, size.height * 0.22)
        ..lineTo(tipX - dir * size.width * 0.16, size.height * 0.10)
        ..lineTo(tipX - dir * size.width * 0.16, size.height * 0.34)
        ..close();
      canvas.drawPath(head, Paint()..color = Colors.white);
    } else {
      path
        ..moveTo(size.width * 0.50, size.height * 0.84)
        ..lineTo(size.width * 0.50, size.height * 0.22);
      canvas.drawPath(path, paint);
      final head = ui.Path()
        ..moveTo(size.width * 0.50, size.height * 0.08)
        ..lineTo(size.width * 0.34, size.height * 0.28)
        ..lineTo(size.width * 0.66, size.height * 0.28)
        ..close();
      canvas.drawPath(head, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _TurnArrowPainter oldDelegate) =>
      oldDelegate.maneuver != maneuver;
}

String formatNavDistance(double meters, {bool compact = false}) {
  if (meters < 1000) return '${meters.round()} m';
  final km = meters / 1000;
  final text = km >= 10 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
  return compact ? '$text km' : '$text km';
}

String formatNavDuration(double seconds) {
  final minutes = math.max(1, (seconds / 60).round());
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}
