/// A coordinate used by the freight route.
class FreightLatLng {
  const FreightLatLng(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// Home pin for Rua Ernesto dos Santos Lisboa, 45, Alto da Tenda.
const freightHomeAddress =
    'Rua Ernesto dos Santos Lisboa, 45, Alto da Tenda, Apiaí, SP, 18321-188';
const freightHomePoint = FreightLatLng(-24.5145844, -48.8545245);

bool isFreightHomeAddress(String query) {
  final lower = query.trim().toLowerCase();
  if (lower == 'casa') return true;
  final compact = lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (compact.contains('18321188')) return true;
  return lower.contains('ernesto') && lower.contains('lisboa');
}

/// OpenStreetMap labels this Alto da Tenda stretch as Manoel Pacheco.
String freightLocalStreetName(String name, FreightLatLng point) {
  final lower = name.trim().toLowerCase();
  if (!lower.contains('manoel pacheco')) return name;
  final onHomeStreet =
      point.latitude <= -24.5122 &&
      point.latitude >= -24.5152 &&
      point.longitude <= -48.8515 &&
      point.longitude >= -48.8548;
  return onHomeStreet ? 'Rua Ernesto dos Santos Lisboa' : name;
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
    this.elevationGainMeters = 0,
    this.elevationLossMeters = 0,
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
  final double elevationGainMeters;
  final double elevationLossMeters;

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
  Future<FreightRoute> resolve(
    String query, {
    FreightLatLng? origin,
    FreightLatLng? destination,
    String? destinationLabel,
  });

  Future<List<FreightPlace>> search(String query);
}
