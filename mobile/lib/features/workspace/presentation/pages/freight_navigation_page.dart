import 'dart:async';
import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../data/freight_route_service.dart';
import '../../data/freight_street_map.dart';
import '../../domain/freight_route.dart';
import '../../domain/freight_route_progress.dart';

const _routePurple = Color(0xFF6C2BD9);
const _streetBlue = Color(0xFF3DDCFF);
const _userCyan = Color(0xFF2EC4E0);
const _navigationZoom = 18.0;
const _onRouteMeters = 42.0;
const _cameraLookAheadMeters = 122.0;

/// Night navigation colors, from 18:00 until 06:00 local time.
bool freightNavigationIsNight([DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  return hour >= 18 || hour < 6;
}

class _NavLook {
  const _NavLook(this.night);

  final bool night;

  Color get map => night ? const Color(0xFF1C2430) : Colors.white;
  Color get street => night ? const Color(0xFF5C7390) : const Color(0xFFB7B7B7);
  Color get streetBorder =>
      night ? const Color(0xFF3C516A) : const Color(0xFF9C9C9C);
  Color get railway =>
      night ? const Color(0xFF5C7088) : const Color(0xFF8A8A8A);
  Color get route => night ? const Color(0xFF2EC4E0) : _routePurple;
  Color get routeBorder =>
      night ? const Color(0xFF178EAA) : const Color(0xFF4E1AA8);
  Color get pill => night ? const Color(0xFF1AA7C4) : _routePurple;
  Color get label => night ? const Color(0xFFE4EAF1) : const Color(0xFF4A4A4A);
  Color get labelHalo => night ? const Color(0xFF1C2430) : Colors.white;
  Color get panel => night ? const Color(0xFF141414) : Colors.white;
  Color get panelMuted =>
      night ? const Color(0xFFB7B7B7) : const Color(0xFF5C5C5C);
  Color get panelText => night ? Colors.white : Colors.black;
  Color get control => night ? const Color(0xFF111111) : Colors.white;
  Color get controlIcon => night ? Colors.white : const Color(0xFF4A4A4A);
  Color get chip => night ? const Color(0xFF2A2A2A) : const Color(0xFFF1F1F1);
}

/// Waze-style route overview and turn-by-turn map for a freight address.
class FreightNavigationPage extends StatefulWidget {
  const FreightNavigationPage({
    super.key,
    required this.route,
    this.loadTiles = true,
    this.routes,
  });

  final FreightRoute route;
  final bool loadTiles;
  final FreightRouteLookup? routes;

  @override
  State<FreightNavigationPage> createState() => _FreightNavigationPageState();
}

class _FreightNavigationPageState extends State<FreightNavigationPage> {
  final _map = MapController();
  StreamSubscription<Position>? _positions;
  var _overview = false;
  var _exploring = false;
  String _pinnedStreetTitle = '';
  FreightLatLng? _pinnedStreetPoint;
  var _speedKmh = 0;
  late FreightLatLng _user;
  var _heading = 0.0;
  late FreightRoute _activeRoute;
  var _rerouting = false;
  DateTime? _offRouteSince;
  final _streets = FreightStreetMap();
  var _streetWays = <FreightStreetWay>[];
  FreightLatLng? _streetCenter;
  var _streetRadius = 0;
  var _cameraZoom = _navigationZoom;
  var _night = freightNavigationIsNight();
  Timer? _nightTicker;

  FreightRoute get _route => _activeRoute;
  FreightRouteLookup get _routes => widget.routes ?? FreightRouteService();
  FreightRouteProgress get _progress => freightRouteProgress(_route, _user);
  FreightRouteSnap get _snap => freightSnapToRoute(_route, _user);
  bool get _onRoute => _snap.offRouteMeters <= _onRouteMeters;
  FreightLatLng get _navUser => _onRoute ? _snap.point : _user;
  double get _navHeading => _onRoute ? _snap.heading : _heading;

  @override
  void initState() {
    super.initState();
    _activeRoute = widget.route;
    _user = _route.origin;
    _heading = freightSnapToRoute(_route, _user).heading;
    _listenToLocation();
    _afterFrame(_showNavigation);
    unawaited(_ensureLocationPermission());
    unawaited(_loadStreets(_user));
    _nightTicker = Timer.periodic(const Duration(minutes: 1), (_) {
      final night = freightNavigationIsNight();
      if (!mounted || night == _night) return;
      setState(() => _night = night);
    });
  }

  Future<void> _ensureLocationPermission() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      if (!mounted) return;
      await _listenToLocation();
    } catch (_) {}
  }

  @override
  void dispose() {
    _nightTicker?.cancel();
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
      await _positions?.cancel();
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
              final snap = freightSnapToRoute(_route, _user);
              if (snap.offRouteMeters <= _onRouteMeters) {
                _heading = snap.heading;
              } else if (position.speed > 1 &&
                  position.heading.isFinite &&
                  position.heading >= 0) {
                _heading = position.heading;
              }
            });
            unawaited(_rerouteIfNeeded());
            if (!_exploring && !_overview) unawaited(_loadStreets(_user));
            if (!_overview && !_exploring) _showNavigation();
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

  FreightLatLng _navigationCenter(double heading) {
    return freightPointAhead(_navUser, heading, _cameraLookAheadMeters);
  }

  void _showNavigation() {
    if (!mounted) return;
    try {
      final heading = _navHeading;
      _heading = heading;
      _map.moveAndRotate(
        _latLng(_navigationCenter(heading)),
        _navigationZoom,
        -heading,
      );
      _cameraZoom = _navigationZoom;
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
      _cameraZoom = _map.camera.zoom;
    } catch (_) {}
  }

  void _openOverview() {
    setState(() {
      _overview = true;
      _exploring = true;
    });
    _afterFrame(() {
      _showOverview();
      if (mounted) setState(() {});
      unawaited(_loadVisibleStreets(radiusMeters: 1800));
    });
  }

  void _recenter() {
    setState(() {
      _overview = false;
      _exploring = false;
      _pinnedStreetTitle = '';
      _pinnedStreetPoint = null;
    });
    _afterFrame(_showNavigation);
    unawaited(_loadStreets(_user));
  }

  void _onMapMoved(MapCamera camera, bool gesture) {
    final center = FreightLatLng(
      camera.center.latitude,
      camera.center.longitude,
    );
    _cameraZoom = camera.zoom;
    if (gesture && !_exploring) {
      _pinnedStreetTitle = _currentStreetName();
      _pinnedStreetPoint = _followStreetPoint();
      setState(() => _exploring = true);
    } else {
      // Keep street balloons glued to the road while the camera moves.
      setState(() {});
    }
    if (gesture || _overview || _exploring) {
      unawaited(
        _loadStreets(center, radiusMeters: camera.zoom < 15.5 ? 1800 : 900),
      );
    }
    if (gesture && !_overview && camera.zoom < 15.6) {
      _openOverview();
    }
  }

  Future<void> _loadVisibleStreets({int radiusMeters = 900}) async {
    try {
      final center = _map.camera.center;
      await _loadStreets(
        FreightLatLng(center.latitude, center.longitude),
        radiusMeters: radiusMeters,
      );
    } catch (_) {
      await _loadStreets(_user, radiusMeters: radiusMeters);
    }
  }

  Future<void> _loadStreets(
    FreightLatLng center, {
    int radiusMeters = 900,
  }) async {
    if (!widget.loadTiles) return;
    final previous = _streetCenter;
    if (previous != null &&
        freightDistanceMeters(previous, center) < 180 &&
        _streetWays.isNotEmpty &&
        _streetRadius >= radiusMeters) {
      return;
    }
    try {
      final ways = await _streets.around(center, radiusMeters: radiusMeters);
      if (!mounted || ways.isEmpty) return;
      setState(() {
        _streetWays = ways;
        _streetCenter = center;
        _streetRadius = radiusMeters;
      });
    } catch (_) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      try {
        final ways = await _streets.around(center, radiusMeters: radiusMeters);
        if (!mounted || ways.isEmpty) return;
        setState(() {
          _streetWays = ways;
          _streetCenter = center;
          _streetRadius = radiusMeters;
        });
      } catch (_) {
        // The route still draws if the street layer is unavailable.
      }
    }
  }

  Future<void> _rerouteIfNeeded() async {
    if (_rerouting || _overview) return;
    final progress = _progress;
    if (progress.offRouteMeters < 55) {
      _offRouteSince = null;
      return;
    }
    final now = DateTime.now();
    _offRouteSince ??= now;
    if (now.difference(_offRouteSince!) < const Duration(seconds: 4)) return;
    _rerouting = true;
    try {
      final next = await _routes.resolve(
        _route.query,
        origin: _user,
        destination: _route.destination,
        destinationLabel: _route.destinationLabel,
      );
      if (!mounted) return;
      setState(() {
        _activeRoute = next;
        _offRouteSince = null;
      });
      if (!_overview) _showNavigation();
    } catch (_) {
      // Keep the current road route until a new one is available.
    } finally {
      _rerouting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final step = progress.nextStepIndex < _route.steps.length
        ? _route.steps[progress.nextStepIndex]
        : _route.nextStep;
    final currentIndex = progress.nextStepIndex > 0
        ? progress.nextStepIndex - 1
        : 0;
    final currentStep = currentIndex < _route.steps.length
        ? _route.steps[currentIndex]
        : step;
    final currentStreet = (currentStep?.street.trim().isNotEmpty ?? false)
        ? currentStep!.street
        : _route.headerStreet;
    final nextStreet = _route.steps
        .skip(progress.nextStepIndex)
        .map((item) => item.street.trim())
        .firstWhere(
          (name) => name.isNotEmpty && name != currentStreet,
          orElse: () => _route.destinationLabel,
        );
    final street = nextStreet.isEmpty || nextStreet == currentStreet
        ? currentStreet
        : '$currentStreet > $nextStreet';
    final maneuverMeters = progress.metersToManeuver;
    final look = _NavLook(_night);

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
                  _NavigationCamera(
                    tilted: !_overview,
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _latLng(_navigationCenter(_navHeading)),
                        initialZoom: _navigationZoom,
                        initialRotation: -_navHeading,
                        backgroundColor: look.map,
                        backgroundGridOptions: null,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                        onPositionChanged: _onMapMoved,
                      ),
                      children: [
                        if (widget.loadTiles) ...[
                          PolylineLayer(
                            polylines: [
                              for (final way in _streetWays)
                                if (!way.railway)
                                  Polyline(
                                    points: [
                                      for (final point in way.points)
                                        _latLng(point),
                                    ],
                                    color: look.street,
                                    strokeWidth: freightStreetWidth(way),
                                    borderStrokeWidth: 1.2,
                                    borderColor: look.streetBorder,
                                  ),
                            ],
                          ),
                          PolylineLayer(
                            polylines: [
                              for (final way in _streetWays)
                                if (way.railway)
                                  Polyline(
                                    points: [
                                      for (final point in way.points)
                                        _latLng(point),
                                    ],
                                    color: look.railway,
                                    strokeWidth: freightStreetWidth(way),
                                    pattern: StrokePattern.dashed(
                                      segments: const [7, 5],
                                    ),
                                  ),
                            ],
                          ),
                        ],
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: [
                                for (final point in _route.points)
                                  _latLng(point),
                              ],
                              color: look.route,
                              strokeWidth: 12,
                              borderStrokeWidth: 2.4,
                              borderColor: look.routeBorder,
                              strokeCap: StrokeCap.butt,
                            ),
                          ],
                        ),
                        MarkerLayer(
                          rotate: true,
                          markers: [
                            if (_overview || _exploring)
                              ..._nearbyStreetMarkers(),
                            Marker(
                              point: _latLng(_route.destination),
                              width: 42,
                              height: 42,
                              child: const _FinishFlag(),
                            ),
                            Marker(
                              point: _latLng(_navUser),
                              width: 88,
                              height: 88,
                              child: Transform.rotate(
                                angle: _overview
                                    ? _navHeading * math.pi / 180
                                    : 0,
                                child: _UserArrow(night: _night),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _StreetBalloonLayer(
                    balloons: _streetBalloons(currentStreet),
                    tilted: !_overview,
                    map: _map,
                    avoidPoint: _navUser,
                    night: _night,
                  ),
                  Positioned(
                    top: 18,
                    right: 16,
                    child: _RoundMapButton(
                      night: _night,
                      onTap: () => _map.rotate(-_navHeading),
                      child: const _CompassNeedle(),
                    ),
                  ),
                  if (!_overview) ...[
                    Positioned(
                      left: 16,
                      bottom: 18,
                      child: _SpeedBadge(kmh: _speedKmh, night: _night),
                    ),
                    Positioned(
                      right: 16,
                      bottom: 18,
                      child: const _ReportButton(),
                    ),
                    if (_exploring && !_overview)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 86,
                        child: Center(
                          child: _RecenterButton(
                            night: _night,
                            onTap: _recenter,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            if (_overview)
              _OverviewBar(
                durationSeconds: _route.durationSeconds,
                distanceMeters: _route.distanceMeters,
                night: _night,
                onRecenter: _recenter,
              )
            else
              _NavigationBar(
                durationSeconds: progress.remainingDurationSeconds,
                distanceMeters: progress.remainingDistanceMeters,
                night: _night,
                onOverview: _openOverview,
              ),
          ],
        ),
      ),
    );
  }

  String _currentStreetName() {
    final progress = _progress;
    final step = progress.nextStepIndex < _route.steps.length
        ? _route.steps[progress.nextStepIndex]
        : _route.nextStep;
    final currentIndex = progress.nextStepIndex > 0
        ? progress.nextStepIndex - 1
        : 0;
    final currentStep = currentIndex < _route.steps.length
        ? _route.steps[currentIndex]
        : step;
    final street = currentStep?.street.trim() ?? '';
    return street.isNotEmpty ? currentStep!.street : _route.headerStreet;
  }

  List<_StreetBalloon> _streetBalloons(String currentStreet) {
    if (!_overview && !_exploring) {
      return [
        _StreetBalloon(title: currentStreet, point: _followStreetPoint()),
      ];
    }

    final labels = <_StreetBalloon>[];
    final placed = <FreightLatLng>[];
    final seen = <String>{};
    final limit = _cameraZoom < 15 ? 4 : 6;
    final pinned = _pinnedStreetPoint;
    if (pinned != null && _pinnedStreetTitle.isNotEmpty) {
      labels.add(_StreetBalloon(title: _pinnedStreetTitle, point: pinned));
      placed.add(pinned);
      seen.add(_pinnedStreetTitle);
    }
    final gap = _labelGapMeters(150);
    final start = _progress.nextStepIndex > 0 ? _progress.nextStepIndex - 1 : 0;
    for (var index = start; index < _route.steps.length; index += 1) {
      final step = _route.steps[index];
      final street = step.street.trim();
      if (street.isEmpty || !seen.add(street)) continue;
      final nextPoint = index + 1 < _route.steps.length
          ? _route.steps[index + 1].location
          : _route.destination;
      final anchor = _stableRouteAnchor(step.location, nextPoint);
      if (anchor == null) continue;
      if (placed.any((point) => freightDistanceMeters(point, anchor) < gap)) {
        continue;
      }
      placed.add(anchor);
      labels.add(_StreetBalloon(title: street, point: anchor));
      if (labels.length == limit) break;
    }
    return labels;
  }

  FreightLatLng _followStreetPoint() {
    final traveled = _snap.traveledMeters;
    for (final meters in [64.0, 96.0, 128.0, 42.0]) {
      final point = freightPointAlongRoute(_route, traveled + meters);
      if (_streetPointIsFree(point)) return point;
    }
    for (final meters in [48.0, 84.0, 120.0]) {
      final point = freightPointAlongRoute(
        _route,
        math.max(0, traveled - meters),
      );
      if (freightDistanceMeters(point, _navUser) < 28) continue;
      if (_streetPointIsFree(point)) return point;
    }
    return freightPointAlongRoute(_route, traveled + 96);
  }

  bool _streetPointIsFree(FreightLatLng point) {
    try {
      final size = _map.camera.nonRotatedSize;
      var street = _map.camera.latLngToScreenOffset(_latLng(point));
      var arrow = _map.camera.latLngToScreenOffset(_latLng(_navUser));
      if (!_overview) {
        street = _tiltMapPoint(street, size);
        arrow = _tiltMapPoint(arrow, size);
      }
      if (street.dx < 24 ||
          street.dy < 24 ||
          street.dx > size.width - 24 ||
          street.dy > size.height - 90) {
        return false;
      }
      final pill = Rect.fromCenter(
        center: street,
        width: _currentStreetName().length * 9.0 + 32,
        height: 36,
      );
      final arrowRect = Rect.fromCenter(center: arrow, width: 88, height: 88);
      return !pill.overlaps(arrowRect);
    } catch (_) {
      return false;
    }
  }

  FreightLatLng? _stableRouteAnchor(
    FreightLatLng streetPoint,
    FreightLatLng nextPoint,
  ) {
    final start = freightSnapToRoute(_route, streetPoint).traveledMeters;
    final end = freightSnapToRoute(_route, nextPoint).traveledMeters;
    if (end <= start + 8) return null;
    var travel = start + (end - start) * 0.5;
    var point = freightPointAlongRoute(_route, travel);
    if (freightDistanceMeters(point, _navUser) < 36) {
      travel = math.min(end - 10, start + math.max(48, (end - start) * 0.72));
      point = freightPointAlongRoute(_route, travel);
    }
    if (freightDistanceMeters(point, _navUser) < 28) return null;
    return point;
  }

  double _labelGapMeters([double pixels = 120]) {
    final metersPerPixel =
        156543.03392 *
        math.cos(_user.latitude * math.pi / 180) /
        math.pow(2, _cameraZoom);
    return metersPerPixel * pixels;
  }

  List<Marker> _nearbyStreetMarkers() {
    final routeNames = {
      for (final step in _route.steps)
        if (step.street.trim().isNotEmpty) step.street.trim(),
    };
    FreightLatLng center = _user;
    try {
      final camera = _map.camera.center;
      center = FreightLatLng(camera.latitude, camera.longitude);
    } catch (_) {}
    final limit = _cameraZoom < 14.5 ? 8 : (_cameraZoom < 16 ? 12 : 16);
    final gap = _labelGapMeters(88);
    final ways = freightStreetLabels(
      _streetWays,
      center,
      limit: 24,
      hideNames: routeNames,
    );
    final placed = <FreightLatLng>[
      for (final balloon in _streetBalloons('')) balloon.point,
    ];
    var mapRotation = 0.0;
    try {
      mapRotation = _map.camera.rotation;
    } catch (_) {}
    final markers = <Marker>[];
    for (final way in ways) {
      if (freightDistanceMeters(way.labelPoint, _navUser) < 42) continue;
      if (freightSnapToRoute(_route, way.labelPoint).offRouteMeters < 24) {
        continue;
      }
      if (placed.any(
        (point) => freightDistanceMeters(point, way.labelPoint) < gap,
      )) {
        continue;
      }
      placed.add(way.labelPoint);
      markers.add(
        Marker(
          point: _latLng(way.labelPoint),
          width: 168,
          height: 168,
          child: _StreetNameLabel(
            title: way.name,
            night: _night,
            angle: freightStreetLabelAngle(
              streetBearing: way.labelBearing,
              mapRotation: mapRotation,
            ),
          ),
        ),
      );
      if (markers.length == limit) break;
    }
    final railways =
        [
          for (final way in _streetWays)
            if (way.railway) way,
        ]..sort(
          (a, b) => freightDistanceMeters(
            center,
            a.labelPoint,
          ).compareTo(freightDistanceMeters(center, b.labelPoint)),
        );
    if (railways.isNotEmpty &&
        !placed.any(
          (point) =>
              freightDistanceMeters(point, railways.first.labelPoint) < gap,
        )) {
      markers.add(
        Marker(
          point: _latLng(railways.first.labelPoint),
          width: 120,
          height: 120,
          child: _StreetNameLabel(
            title: 'Ferrovia',
            night: _night,
            angle: freightStreetLabelAngle(
              streetBearing: railways.first.labelBearing,
              mapRotation: mapRotation,
            ),
          ),
        ),
      );
    }
    return markers;
  }
}

class _StreetBalloon {
  const _StreetBalloon({required this.title, required this.point});

  final String title;
  final FreightLatLng point;
}

class _StreetBalloonLayer extends StatelessWidget {
  const _StreetBalloonLayer({
    required this.balloons,
    required this.tilted,
    required this.map,
    required this.avoidPoint,
    required this.night,
  });

  final List<_StreetBalloon> balloons;
  final bool tilted;
  final MapController map;
  final FreightLatLng avoidPoint;
  final bool night;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              children: [
                for (final balloon in balloons) ..._positioned(balloon, size),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _positioned(_StreetBalloon balloon, Size size) {
    Offset screen;
    try {
      screen = map.camera.latLngToScreenOffset(_latLng(balloon.point));
    } catch (_) {
      return const [];
    }
    if (tilted) screen = _tiltMapPoint(screen, size);
    final width = math.min(size.width - 16, balloon.title.length * 9.0 + 32);
    const height = 36.0;
    if (screen.dx < -8 ||
        screen.dy < -8 ||
        screen.dx > size.width + 8 ||
        screen.dy > size.height + 8) {
      return const [];
    }
    final left = screen.dx - width / 2;
    final top = screen.dy - height / 2;
    try {
      var arrow = map.camera.latLngToScreenOffset(_latLng(avoidPoint));
      if (tilted) arrow = _tiltMapPoint(arrow, size);
      final pill = Rect.fromLTWH(left, top, width, height);
      final arrowRect = Rect.fromCenter(center: arrow, width: 86, height: 86);
      if (pill.overlaps(arrowRect)) return const [];
    } catch (_) {}
    return [
      Positioned(
        left: screen.dx,
        top: top,
        child: FractionalTranslation(
          translation: const Offset(-0.5, 0),
          child: _StreetPill(
            title: balloon.title,
            maxWidth: size.width - 16,
            night: night,
          ),
        ),
      ),
    ];
  }
}

Offset _tiltMapPoint(Offset point, Size size) {
  const scale = 1.48;
  final cx = size.width / 2;
  final cy = size.height;
  final sx = cx + (point.dx - cx) * scale;
  final sy = cy + (point.dy - cy) * scale;
  final matrix = Matrix4.identity()
    ..setEntry(3, 2, 0.0012)
    ..rotateX(-0.32);
  final dx = sx - cx;
  final dy = sy - cy;
  final x =
      matrix.entry(0, 0) * dx + matrix.entry(0, 1) * dy + matrix.entry(0, 3);
  final y =
      matrix.entry(1, 0) * dx + matrix.entry(1, 1) * dy + matrix.entry(1, 3);
  final w =
      matrix.entry(3, 0) * dx + matrix.entry(3, 1) * dy + matrix.entry(3, 3);
  if (w.abs() < 0.001) return Offset(sx, sy);
  return Offset(cx + x / w, cy + y / w);
}

class _NavigationCamera extends StatelessWidget {
  const _NavigationCamera({required this.tilted, required this.child});

  final bool tilted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!tilted) return child;
    return ClipRect(
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateX(-0.32),
        child: Transform.scale(
          scale: 1.48,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
    );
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
        padding: EdgeInsets.fromLTRB(4, top + 4, 16, 14),
        child: Row(
          children: [
            IconButton(
              key: const Key('freight_navigation_back'),
              tooltip: 'Voltar',
              onPressed: onBack,
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            _TurnArrow(maneuver: maneuver),
            const SizedBox(width: 10),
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
    required this.night,
    required this.onOverview,
  });

  final double durationSeconds;
  final double distanceMeters;
  final bool night;
  final VoidCallback onOverview;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final arrival = DateTime.now().add(
      Duration(seconds: durationSeconds.round()),
    );
    final time =
        '${arrival.hour.toString().padLeft(2, '0')}:${arrival.minute.toString().padLeft(2, '0')}';
    final look = _NavLook(night);
    return Material(
      color: look.panel,
      child: InkWell(
        key: const Key('freight_navigation_eta'),
        onTap: onOverview,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
          child: Row(
            children: [
              _BottomCircle(icon: Icons.search_rounded, night: night),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        color: look.panelText,
                        fontSize: 28,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatNavDuration(durationSeconds)}  •  ${formatNavDistance(distanceMeters)}',
                      style: TextStyle(
                        color: look.panelMuted,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _BottomCircle(icon: Icons.volume_up_rounded, night: night),
              const SizedBox(width: 8),
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: Color(0xFF2EC4E0),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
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
    required this.night,
    required this.onRecenter,
  });

  final double durationSeconds;
  final double distanceMeters;
  final bool night;
  final VoidCallback onRecenter;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final look = _NavLook(night);
    return Material(
      color: look.panel,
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
                  Text(
                    'Re-center',
                    style: TextStyle(
                      color: look.panelText,
                      fontSize: 22,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatNavDuration(durationSeconds)}  •  ${formatNavDistance(distanceMeters)}',
                    style: TextStyle(
                      color: look.panelMuted,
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

class _RecenterButton extends StatelessWidget {
  const _RecenterButton({required this.onTap, required this.night});

  final VoidCallback onTap;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final look = _NavLook(night);
    return Material(
      color: look.control,
      elevation: 4,
      shadowColor: const Color(0x55000000),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        key: const Key('freight_navigation_follow'),
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.navigation_rounded,
                size: 20,
                color: night ? _userCyan : const Color(0xFF1C7C8C),
              ),
              const SizedBox(width: 8),
              Text(
                'Recentralizar',
                style: TextStyle(
                  color: look.panelText,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.onTap,
    required this.child,
    this.night = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final bool night;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _NavLook(night).control,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: const Color(0x55000000),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 48, height: 48, child: Center(child: child)),
      ),
    );
  }
}

class _BottomCircle extends StatelessWidget {
  const _BottomCircle({required this.icon, required this.night});

  final IconData icon;
  final bool night;

  @override
  Widget build(BuildContext context) {
    final look = _NavLook(night);
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: look.chip, shape: BoxShape.circle),
      child: Icon(icon, color: look.controlIcon),
    );
  }
}

class _SpeedBadge extends StatelessWidget {
  const _SpeedBadge({required this.kmh, required this.night});

  final int kmh;
  final bool night;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: const Color(0xFF2F2F2F),
        shape: BoxShape.circle,
        border: Border.all(
          color: night ? const Color(0xFF3A3A3A) : Colors.white,
          width: 3,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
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
      decoration: const BoxDecoration(
        color: Color(0xFFFF8A1F),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.sentiment_satisfied_alt_rounded,
        size: 34,
        color: Colors.white,
      ),
    );
  }
}

class _StreetNameLabel extends StatelessWidget {
  const _StreetNameLabel({
    required this.title,
    required this.night,
    required this.angle,
  });

  final String title;
  final bool night;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final look = _NavLook(night);
    return Center(
      child: Transform.rotate(
        angle: angle,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: look.label,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            shadows: [
              Shadow(color: look.labelHalo, blurRadius: 4),
              Shadow(color: look.labelHalo, blurRadius: 7),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreetPill extends StatelessWidget {
  const _StreetPill({
    required this.title,
    required this.maxWidth,
    required this.night,
  });

  final String title;
  final double maxWidth;
  final bool night;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _NavLook(night).pill,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            height: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _UserArrow extends StatelessWidget {
  const _UserArrow({required this.night});

  final bool night;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _UserArrowPainter(night));
  }
}

class _UserArrowPainter extends CustomPainter {
  const _UserArrowPainter(this.night);

  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lift = h * 0.16;
    final depth = h * 0.08;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.84),
        width: w * 0.74,
        height: h * 0.24,
      ),
      Paint()
        ..color = night ? const Color(0xE6000000) : const Color(0x73000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    Offset point(double x, double y, double dy) => Offset(w * x, h * y + dy);
    final topY = -lift;
    final radius = size.shortestSide * 0.055;
    final side = night ? const Color(0xFF0A6278) : const Color(0xFF128CA6);
    final sideDeep = night ? const Color(0xFF063E4E) : const Color(0xFF0C667C);

    ui.Path chevron(double dy) => _roundedChevron(
      tip: point(0.50, 0.04, dy),
      right: point(0.90, 0.62, dy),
      notch: point(0.50, 0.44, dy),
      left: point(0.10, 0.62, dy),
      radius: radius,
    );

    const steps = 4;
    for (var step = steps; step >= 1; step--) {
      final dy = topY + depth * (step / steps);
      canvas.drawPath(
        chevron(dy),
        Paint()..color = Color.lerp(side, sideDeep, step / steps)!,
      );
    }

    final tip = point(0.50, 0.04, topY);
    final notch = point(0.50, 0.44, topY);
    final top = chevron(topY);
    canvas.drawPath(
      top,
      Paint()
        ..shader = ui.Gradient.linear(
          tip,
          Offset(w * 0.50, h * 0.62 + topY),
          const [Color(0xFF9AF0FF), Color(0xFF2EC4E0), Color(0xFF1AA0BC)],
          const [0, 0.45, 1],
        ),
    );
    canvas.drawPath(
      top,
      Paint()
        ..color = const Color(0xF2FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(tip.dx, tip.dy + radius * 0.7),
      Offset(notch.dx, notch.dy - radius * 0.35),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _UserArrowPainter oldDelegate) =>
      oldDelegate.night != night;
}

ui.Path _roundedChevron({
  required Offset tip,
  required Offset right,
  required Offset notch,
  required Offset left,
  required double radius,
}) {
  final points = [tip, right, notch, left];
  final path = ui.Path();
  for (var i = 0; i < points.length; i++) {
    final prev = points[(i - 1 + points.length) % points.length];
    final curr = points[i];
    final next = points[(i + 1) % points.length];
    final toPrev = prev - curr;
    final toNext = next - curr;
    final prevLength = toPrev.distance;
    final nextLength = toNext.distance;
    final corner = math.min(radius, math.min(prevLength, nextLength) * 0.38);
    final start = curr + toPrev * (corner / prevLength);
    final end = curr + toNext * (corner / nextLength);
    if (i == 0) {
      path.moveTo(start.dx, start.dy);
    } else {
      path.lineTo(start.dx, start.dy);
    }
    path.quadraticBezierTo(curr.dx, curr.dy, end.dx, end.dy);
  }
  path.close();
  return path;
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
