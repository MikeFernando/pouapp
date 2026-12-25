import 'dart:math' as math;

import 'freight_route.dart';

/// Live position of the driver along a road route.
class FreightRouteProgress {
  const FreightRouteProgress({
    required this.remainingDistanceMeters,
    required this.remainingDurationSeconds,
    required this.offRouteMeters,
    required this.nextStepIndex,
    required this.metersToManeuver,
    required this.traveledMeters,
  });

  final double remainingDistanceMeters;
  final double remainingDurationSeconds;
  final double offRouteMeters;
  final int nextStepIndex;
  final double metersToManeuver;
  final double traveledMeters;
}

/// Driver snapped onto the road, with the street heading ahead.
class FreightRouteSnap {
  const FreightRouteSnap({
    required this.point,
    required this.heading,
    required this.traveledMeters,
    required this.offRouteMeters,
  });

  final FreightLatLng point;
  final double heading;
  final double traveledMeters;
  final double offRouteMeters;
}

/// Places [user] on the route and reads the street direction at that point.
FreightRouteSnap freightSnapToRoute(FreightRoute route, FreightLatLng user) {
  if (route.points.length < 2) {
    return FreightRouteSnap(
      point: user,
      heading: 0,
      traveledMeters: 0,
      offRouteMeters: 0,
    );
  }

  final snap = _closestOnRoute(route.points, user);
  return FreightRouteSnap(
    point: snap.point,
    heading: _headingAlong(route.points, snap.traveledMeters),
    traveledMeters: snap.traveledMeters,
    offRouteMeters: snap.offRouteMeters,
  );
}

FreightRouteProgress freightRouteProgress(
  FreightRoute route,
  FreightLatLng user,
) {
  if (route.points.length < 2) {
    return FreightRouteProgress(
      remainingDistanceMeters: route.distanceMeters,
      remainingDurationSeconds: route.durationSeconds,
      offRouteMeters: 0,
      nextStepIndex: 0,
      metersToManeuver: route.nextStep?.distanceMeters ?? 0,
      traveledMeters: 0,
    );
  }

  final snap = _closestOnRoute(route.points, user);
  final remaining = math
      .max(0, route.distanceMeters - snap.traveledMeters)
      .toDouble();
  final ratio = route.distanceMeters <= 0
      ? 0.0
      : (remaining / route.distanceMeters).clamp(0.0, 1.0);
  final nextIndex = _nextStepIndex(route, snap.traveledMeters);
  final maneuverPoint = nextIndex < route.steps.length
      ? route.steps[nextIndex].location
      : route.destination;
  final metersToManeuver = _distanceAlong(
    route.points,
    snap.traveledMeters,
    maneuverPoint,
  );

  return FreightRouteProgress(
    remainingDistanceMeters: remaining,
    remainingDurationSeconds: route.durationSeconds * ratio,
    offRouteMeters: snap.offRouteMeters,
    nextStepIndex: nextIndex,
    metersToManeuver: metersToManeuver,
    traveledMeters: snap.traveledMeters,
  );
}

class _RouteSnap {
  const _RouteSnap({
    required this.point,
    required this.traveledMeters,
    required this.offRouteMeters,
  });

  final FreightLatLng point;
  final double traveledMeters;
  final double offRouteMeters;
}

_RouteSnap _closestOnRoute(List<FreightLatLng> points, FreightLatLng user) {
  var bestDistance = double.infinity;
  var bestTraveled = 0.0;
  var bestPoint = points.first;
  var traveled = 0.0;

  for (var i = 0; i < points.length - 1; i += 1) {
    final start = points[i];
    final end = points[i + 1];
    final segment = freightDistanceMeters(start, end);
    final projection = _projectOnSegment(start, end, user);
    final distance = freightDistanceMeters(user, projection.point);
    if (distance < bestDistance) {
      bestDistance = distance;
      bestTraveled = traveled + segment * projection.t;
      bestPoint = projection.point;
    }
    traveled += segment;
  }

  return _RouteSnap(
    point: bestPoint,
    traveledMeters: bestTraveled,
    offRouteMeters: bestDistance.isFinite ? bestDistance : 0,
  );
}

double _headingAlong(List<FreightLatLng> points, double traveledMeters) {
  final here = _pointAlong(points, traveledMeters);
  final ahead = _pointAlong(points, traveledMeters + 22);
  if (freightDistanceMeters(here, ahead) >= 6) {
    return freightBearing(here, ahead);
  }
  final behind = _pointAlong(points, math.max(0, traveledMeters - 12));
  if (freightDistanceMeters(behind, here) >= 2) {
    return freightBearing(behind, here);
  }
  return freightBearing(points.first, points[1]);
}

/// Point on the route after [meters] of travel from the start.
FreightLatLng freightPointAlongRoute(FreightRoute route, double meters) {
  if (route.points.isEmpty) return route.origin;
  if (route.points.length == 1) return route.points.first;
  return _pointAlong(route.points, meters);
}

FreightLatLng _pointAlong(List<FreightLatLng> points, double meters) {
  if (meters <= 0) return points.first;
  var remaining = meters;
  for (var i = 0; i < points.length - 1; i += 1) {
    final start = points[i];
    final end = points[i + 1];
    final segment = freightDistanceMeters(start, end);
    if (remaining <= segment || i == points.length - 2) {
      final t = segment <= 0 ? 0.0 : (remaining / segment).clamp(0.0, 1.0);
      return FreightLatLng(
        start.latitude + (end.latitude - start.latitude) * t,
        start.longitude + (end.longitude - start.longitude) * t,
      );
    }
    remaining -= segment;
  }
  return points.last;
}

int _nextStepIndex(FreightRoute route, double traveledMeters) {
  if (route.steps.isEmpty) return 0;
  for (var i = 0; i < route.steps.length; i += 1) {
    final stepTravel = _traveledToPoint(route.points, route.steps[i].location);
    if (stepTravel > traveledMeters + 18) return i;
  }
  return route.steps.length - 1;
}

double _distanceAlong(
  List<FreightLatLng> points,
  double traveledMeters,
  FreightLatLng target,
) {
  final targetTravel = _traveledToPoint(points, target);
  return math.max(0, targetTravel - traveledMeters);
}

double _traveledToPoint(List<FreightLatLng> points, FreightLatLng target) {
  return _closestOnRoute(points, target).traveledMeters;
}

({FreightLatLng point, double t}) _projectOnSegment(
  FreightLatLng start,
  FreightLatLng end,
  FreightLatLng user,
) {
  final dx = end.longitude - start.longitude;
  final dy = end.latitude - start.latitude;
  final length2 = dx * dx + dy * dy;
  if (length2 == 0) return (point: start, t: 0);
  final t =
      (((user.longitude - start.longitude) * dx) +
          ((user.latitude - start.latitude) * dy)) /
      length2;
  final clamped = t.clamp(0.0, 1.0);
  return (
    point: FreightLatLng(
      start.latitude + dy * clamped,
      start.longitude + dx * clamped,
    ),
    t: clamped,
  );
}

double freightDistanceMeters(FreightLatLng a, FreightLatLng b) {
  const earth = 6371000.0;
  final dLat = _rad(b.latitude - a.latitude);
  final dLng = _rad(b.longitude - a.longitude);
  final lat1 = _rad(a.latitude);
  final lat2 = _rad(b.latitude);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * earth * math.asin(math.min(1, math.sqrt(h)));
}

double freightBearing(FreightLatLng from, FreightLatLng to) {
  final lat1 = _rad(from.latitude);
  final lat2 = _rad(to.latitude);
  final dLng = _rad(to.longitude - from.longitude);
  final y = math.sin(dLng) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

FreightLatLng freightPointAhead(
  FreightLatLng from,
  double heading,
  double meters,
) {
  const earth = 6378137.0;
  final bearing = _rad(heading);
  final lat1 = _rad(from.latitude);
  final lng1 = _rad(from.longitude);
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

double _rad(double degrees) => degrees * math.pi / 180;
