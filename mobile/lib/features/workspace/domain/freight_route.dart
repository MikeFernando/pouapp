/// A coordinate used by the freight route.
class FreightLatLng {
  const FreightLatLng(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// One driving instruction along the freight route.
class FreightRouteStep {
  const FreightRouteStep({
    required this.street,
    required this.maneuver,
    required this.distanceMeters,
    required this.location,
  });

  final String street;
  final String maneuver;
  final double distanceMeters;
  final FreightLatLng location;
}

/// A resolved destination and the driving route to it.
class FreightRoute {
  const FreightRoute({
    required this.query,
    required this.destinationLabel,
    required this.headerStreet,
    required this.origin,
    required this.destination,
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
  });

  final String query;
  final String destinationLabel;
  final String headerStreet;
  final FreightLatLng origin;
  final FreightLatLng destination;
  final List<FreightLatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<FreightRouteStep> steps;

  FreightRouteStep? get nextStep => steps.isEmpty ? null : steps.first;
}

/// A place suggestion returned while typing an address.
class FreightPlace {
  const FreightPlace({required this.label, required this.query});

  final String label;
  final String query;
}

/// Looks up an address and builds the driving route.
abstract class FreightRouteLookup {
  Future<FreightRoute> resolve(String query);

  Future<List<FreightPlace>> search(String query);
}
