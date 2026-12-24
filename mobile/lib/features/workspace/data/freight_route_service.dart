import 'package:dio/dio.dart';
import 'package:geolocator/geolocator.dart';

import '../domain/freight_route.dart';

const _fallbackOrigin = FreightLatLng(-24.5094, -48.8426);

/// Resolves addresses and driving routes for the freight map.
class FreightRouteService implements FreightRouteLookup {
  FreightRouteService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
              headers: const {
                'User-Agent': 'PouApp/1.0 (com.pouapp.app)',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _dio;

  @override
  Future<List<FreightPlace>> search(String query) async {
    final text = query.trim();
    if (text.length < 3) return const [];
    final response = await _dio.get<List<dynamic>>(
      'https://nominatim.openstreetmap.org/search',
      queryParameters: {
        'q': freightSearchQuery(text),
        'format': 'json',
        'limit': 5,
        'countrycodes': 'br',
        'addressdetails': 0,
      },
    );
    final rows = response.data ?? const [];
    return [
      for (final row in rows)
        if (row is Map)
          FreightPlace(
            label: '${row['display_name'] ?? text}',
            query: '${row['display_name'] ?? text}',
          ),
    ];
  }

  @override
  Future<FreightRoute> resolve(String query) async {
    final normalized = freightSearchQuery(query);
    final place = await _geocode(normalized);
    final origin = await _origin();
    final route = await _route(origin, place.point);
    final steps = route.steps;
    final header = steps
        .map((step) => step.street)
        .firstWhere((street) => street.trim().isNotEmpty, orElse: () => '');
    return FreightRoute(
      query: query,
      destinationLabel: place.label,
      headerStreet: header.isEmpty ? _shortStreet(place.label) : header,
      origin: origin,
      destination: place.point,
      points: route.points,
      distanceMeters: route.distanceMeters,
      durationSeconds: route.durationSeconds,
      steps: steps,
    );
  }

  Future<_GeocodedPlace> _geocode(String query) async {
    final response = await _dio.get<List<dynamic>>(
      'https://nominatim.openstreetmap.org/search',
      queryParameters: {
        'q': query,
        'format': 'json',
        'limit': 1,
        'countrycodes': 'br',
      },
    );
    final rows = response.data ?? const [];
    if (rows.isEmpty || rows.first is! Map) {
      throw const FreightRouteException('Endereço não encontrado.');
    }
    final row = Map<String, dynamic>.from(rows.first as Map);
    final lat = double.tryParse('${row['lat']}');
    final lng = double.tryParse('${row['lon']}');
    if (lat == null || lng == null) {
      throw const FreightRouteException('Endereço não encontrado.');
    }
    return _GeocodedPlace(
      label: '${row['display_name'] ?? query}',
      point: FreightLatLng(lat, lng),
    );
  }

  Future<_RouteGeometry> _route(
    FreightLatLng origin,
    FreightLatLng destination,
  ) async {
    final path =
        '${origin.longitude},${origin.latitude};${destination.longitude},${destination.latitude}';
    final response = await _dio.get<Map<String, dynamic>>(
      'https://router.project-osrm.org/route/v1/driving/$path',
      queryParameters: const {
        'overview': 'full',
        'geometries': 'geojson',
        'steps': 'true',
      },
    );
    final data = response.data;
    final routes = data?['routes'];
    if (data?['code'] != 'Ok' || routes is! List || routes.isEmpty) {
      throw const FreightRouteException('Não foi possível traçar a rota.');
    }
    final route = Map<String, dynamic>.from(routes.first as Map);
    final geometry = Map<String, dynamic>.from(route['geometry'] as Map);
    final coordinates = geometry['coordinates'] as List<dynamic>? ?? const [];
    final points = <FreightLatLng>[
      for (final coordinate in coordinates)
        if (coordinate is List && coordinate.length >= 2)
          FreightLatLng(
            (coordinate[1] as num).toDouble(),
            (coordinate[0] as num).toDouble(),
          ),
    ];
    final legs = route['legs'] as List<dynamic>? ?? const [];
    final steps = <FreightRouteStep>[];
    if (legs.isNotEmpty && legs.first is Map) {
      final rawSteps =
          (legs.first as Map)['steps'] as List<dynamic>? ?? const [];
      for (final raw in rawSteps) {
        if (raw is! Map) continue;
        final step = Map<String, dynamic>.from(raw);
        final maneuver = Map<String, dynamic>.from(
          step['maneuver'] as Map? ?? const {},
        );
        final location = maneuver['location'];
        steps.add(
          FreightRouteStep(
            street: '${step['name'] ?? ''}',
            maneuver:
                '${maneuver['modifier'] ?? maneuver['type'] ?? 'straight'}',
            distanceMeters: (step['distance'] as num?)?.toDouble() ?? 0,
            location: location is List && location.length >= 2
                ? FreightLatLng(
                    (location[1] as num).toDouble(),
                    (location[0] as num).toDouble(),
                  )
                : destination,
          ),
        );
      }
    }
    return _RouteGeometry(
      points: points.isEmpty ? [origin, destination] : points,
      distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
      steps: steps,
    );
  }

  Future<FreightLatLng> _origin() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return _fallbackOrigin;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission().timeout(
          const Duration(seconds: 4),
          onTimeout: () => LocationPermission.denied,
        );
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _fallbackOrigin;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      return FreightLatLng(position.latitude, position.longitude);
    } catch (_) {
      return _fallbackOrigin;
    }
  }
}

/// Normalizes saved places and short addresses before geocoding.
String freightSearchQuery(String raw) {
  final query = raw.trim();
  final lower = query.toLowerCase();
  if (lower == 'ceasa') return 'Ceasa Curitiba, PR';
  if (lower == 'casa') return 'Casa, Apiaí, SP';
  if (lower == '970 rua josé' || lower == '970 rua jose') {
    return 'Rua José, 970, Apiaí, SP';
  }
  final hasCity =
      lower.contains('apia') ||
      lower.contains('curitiba') ||
      lower.contains('paraná') ||
      lower.contains('parana') ||
      query.contains(',');
  if (!hasCity) return '$query, Apiaí, SP';
  return query;
}

String _shortStreet(String label) {
  final first = label.split(',').first.trim();
  return first.isEmpty ? label : first;
}

class FreightRouteException implements Exception {
  const FreightRouteException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _GeocodedPlace {
  const _GeocodedPlace({required this.label, required this.point});

  final String label;
  final FreightLatLng point;
}

class _RouteGeometry {
  const _RouteGeometry({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
  });

  final List<FreightLatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<FreightRouteStep> steps;
}
