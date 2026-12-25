import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/features/workspace/data/freight_route_service.dart';
import 'package:pouapp/features/workspace/domain/freight_route.dart';
import 'package:pouapp/features/workspace/domain/freight_route_progress.dart';

void main() {
  const route = FreightRoute(
    query: 'Tunas do Paraná, PR',
    destinationLabel: 'Tunas do Paraná',
    headerStreet: 'Rua Ana Celestina Henrique',
    origin: FreightLatLng(-24.5094, -48.8426),
    destination: FreightLatLng(-24.5200, -48.8426),
    points: [
      FreightLatLng(-24.5094, -48.8426),
      FreightLatLng(-24.5147, -48.8426),
      FreightLatLng(-24.5200, -48.8426),
    ],
    distanceMeters: 1178,
    durationSeconds: 180,
    steps: [
      FreightRouteStep(
        street: 'Rua Ana Celestina Henrique',
        maneuver: 'straight',
        distanceMeters: 590,
        location: FreightLatLng(-24.5094, -48.8426),
      ),
      FreightRouteStep(
        street: 'Ladeira da Concórdia',
        maneuver: 'left',
        distanceMeters: 588,
        location: FreightLatLng(-24.5147, -48.8426),
      ),
    ],
  );

  test(
    'remaining distance follows the road and shrinks as the driver moves',
    () {
      final start = freightRouteProgress(route, route.origin);
      final middle = freightRouteProgress(
        route,
        const FreightLatLng(-24.5147, -48.8426),
      );

      expect(start.remainingDistanceMeters, greaterThan(1000));
      expect(
        middle.remainingDistanceMeters,
        lessThan(start.remainingDistanceMeters),
      );
      expect(
        middle.remainingDurationSeconds,
        lessThan(start.remainingDurationSeconds),
      );
      expect(middle.offRouteMeters, lessThan(20));
    },
  );

  test('mountain grades add climb and descent time', () {
    final flat = freightElevationStats(const [800, 800, 801, 800], 30);
    final mountain = freightElevationStats(const [800, 820, 845, 830, 800], 30);

    expect(mountain.gainMeters, greaterThan(40));
    expect(mountain.lossMeters, greaterThan(40));
    expect(mountain.extraSeconds, greaterThan(flat.extraSeconds));
  });

  test('driver snaps onto the road and keeps the street heading', () {
    const beside = FreightLatLng(-24.5120, -48.8422);
    final snap = freightSnapToRoute(route, beside);

    expect(snap.offRouteMeters, lessThan(50));
    expect(snap.point.longitude, closeTo(-48.8426, 0.00005));
    expect(snap.heading, closeTo(180, 8));
    expect(
      freightPointAlongRoute(route, 0).latitude,
      closeTo(route.origin.latitude, 0.00001),
    );
  });

  test('heading follows the street ahead after a corner', () {
    const cornerRoute = FreightRoute(
      query: 'corner',
      destinationLabel: 'corner',
      headerStreet: 'Rua A',
      origin: FreightLatLng(-24.5100, -48.8500),
      destination: FreightLatLng(-24.5100, -48.8480),
      points: [
        FreightLatLng(-24.5100, -48.8500),
        FreightLatLng(-24.5120, -48.8500),
        FreightLatLng(-24.5120, -48.8480),
      ],
      distanceMeters: 400,
      durationSeconds: 60,
      steps: [],
    );
    final before = freightSnapToRoute(
      cornerRoute,
      const FreightLatLng(-24.5110, -48.8500),
    );
    final after = freightSnapToRoute(
      cornerRoute,
      const FreightLatLng(-24.5120, -48.8494),
    );

    expect(before.heading, closeTo(180, 8));
    expect(after.heading, closeTo(90, 12));
  });
}
