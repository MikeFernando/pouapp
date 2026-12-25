import 'package:dio/dio.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get_it/get_it.dart';

import '../../../core/network/api_client.dart';
import '../domain/freight_route.dart';

/// Resolves addresses and driving routes for the freight map.
class FreightRouteService implements FreightRouteLookup {
  FreightRouteService({Dio? dio, ApiClient? apiClient})
    : _api = apiClient ?? _registeredApiClient(),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 20),
              headers: const {
                'User-Agent': 'PouApp/1.0 (com.pouapp.app)',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _dio;
  final ApiClient? _api;

  @override
  Future<List<FreightPlace>> search(String query) async {
    final text = query.trim();
    if (text.length < 3) return const [];
    if (isFreightHomeAddress(text)) {
      return const [
        FreightPlace(label: freightHomeAddress, query: 'Casa'),
      ];
    }
    final remote = await _searchFromApi(text);
    if (remote != null) return remote;
    return _searchDirect(text);
  }

  @override
  Future<FreightRoute> resolve(
    String query, {
    FreightLatLng? origin,
    FreightLatLng? destination,
    String? destinationLabel,
  }) async {
    final start = origin ?? await currentFreightOrigin();
    final remote = await _routeFromApi(
      query: query,
      origin: start,
      destination: destination,
      destinationLabel: destinationLabel,
    );
    if (remote != null) return remote;
    return _routeDirect(
      query: query,
      origin: start,
      destination: destination,
      destinationLabel: destinationLabel,
    );
  }

  Future<List<FreightPlace>?> _searchFromApi(String query) async {
    final api = _api;
    if (api == null) return null;
    try {
      final response = await api.dio.get<Map<String, dynamic>>(
        '/freight/search',
        queryParameters: {'q': query},
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final rows = response.data?['places'];
      if (rows is! List) return null;
      return [
        for (final row in rows)
          if (row is Map)
            FreightPlace(
              label: '${row['label'] ?? query}',
              query: '${row['query'] ?? row['label'] ?? query}',
            ),
      ];
    } catch (_) {
      return null;
    }
  }

  Future<FreightRoute?> _routeFromApi({
    required String query,
    required FreightLatLng origin,
    FreightLatLng? destination,
    String? destinationLabel,
  }) async {
    final api = _api;
    if (api == null) return null;
    try {
      final response = await api.dio.post<Map<String, dynamic>>(
        '/freight/route',
        data: {
          'query': query,
          'origin': {
            'latitude': origin.latitude,
            'longitude': origin.longitude,
          },
          if (destination != null)
            'destination': {
              'latitude': destination.latitude,
              'longitude': destination.longitude,
            },
          'destinationLabel': ?destinationLabel,
        },
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final route = response.data?['route'];
      if (route is! Map) return null;
      return freightRouteFromJson(Map<String, dynamic>.from(route));
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 404 || status == 400) {
        final message = error.response?.data is Map
            ? '${(error.response!.data as Map)['error'] ?? ''}'
            : '';
        if (message.contains('Endereço') || message.contains('destino')) {
          throw FreightRouteException(
            message.isEmpty ? 'Endereço não encontrado.' : message,
          );
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<FreightPlace>> _searchDirect(String query) async {
    final response = await _dio.get<List<dynamic>>(
      'https://nominatim.openstreetmap.org/search',
      queryParameters: {
        'q': freightSearchQuery(query),
        'format': 'json',
        'limit': 5,
        'countrycodes': 'br',
      },
    );
    final rows = response.data ?? const [];
    return [
      for (final row in rows)
        if (row is Map)
          FreightPlace(
            label: '${row['display_name'] ?? query}',
            query: '${row['display_name'] ?? query}',
          ),
    ];
  }

  Future<FreightRoute> _routeDirect({
    required String query,
    required FreightLatLng origin,
    FreightLatLng? destination,
    String? destinationLabel,
  }) async {
    final place = destination == null
        ? await _geocode(query)
        : _GeocodedPlace(
            label: destinationLabel ?? query,
            point: destination,
          );
    final routed = await _valhalla(origin, place.point);
    final savedLabel = freightSavedPlaceLabel(query);
    final label = savedLabel ?? place.label;
    final header = routed.steps
        .map((step) => step.street)
        .firstWhere((street) => street.trim().isNotEmpty, orElse: () => '');
    return FreightRoute(
      query: query,
      destinationLabel: label,
      headerStreet: header.isEmpty ? _shortStreet(label) : header,
      origin: origin,
      destination: place.point,
      points: routed.points,
      distanceMeters: routed.distanceMeters,
      durationSeconds: routed.durationSeconds,
      elevationGainMeters: routed.elevationGainMeters,
      elevationLossMeters: routed.elevationLossMeters,
      steps: routed.steps,
    );
  }

  Future<_GeocodedPlace> _geocode(String query) async {
    if (isFreightHomeAddress(query)) {
      return const _GeocodedPlace(
        label: freightHomeAddress,
        point: freightHomePoint,
      );
    }
    for (final candidate in freightGeocodeCandidates(query)) {
      final response = await _dio.get<List<dynamic>>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {
          'q': candidate,
          'format': 'json',
          'limit': 1,
          'countrycodes': 'br',
        },
      );
      final rows = response.data ?? const [];
      if (rows.isEmpty || rows.first is! Map) continue;
      final row = Map<String, dynamic>.from(rows.first as Map);
      final lat = double.tryParse('${row['lat']}');
      final lng = double.tryParse('${row['lon']}');
      if (lat == null || lng == null) continue;
      return _GeocodedPlace(
        label: '${row['display_name'] ?? candidate}',
        point: FreightLatLng(lat, lng),
      );
    }
    final fallback = _freightFallbackPlace(query);
    if (fallback != null) return fallback;
    throw const FreightRouteException('Endereço não encontrado.');
  }

  Future<_RouteGeometry> _valhalla(
    FreightLatLng origin,
    FreightLatLng destination,
  ) async {
    final response = await _dio.post<Map<String, dynamic>>(
      'https://valhalla1.openstreetmap.de/route',
      data: {
        'locations': [
          {'lat': origin.latitude, 'lon': origin.longitude},
          {'lat': destination.latitude, 'lon': destination.longitude},
        ],
        'costing': 'auto',
        'costing_options': {
          'auto': {'use_hills': 0.5},
        },
        'elevation_interval': 30,
        'directions_options': {'units': 'kilometers', 'language': 'pt-BR'},
      },
    );
    final trip = response.data?['trip'];
    if (trip is! Map || trip['status'] != 0) {
      throw const FreightRouteException('Não foi possível traçar a rota.');
    }
    final legs = trip['legs'];
    if (legs is! List || legs.isEmpty || legs.first is! Map) {
      throw const FreightRouteException('Não foi possível traçar a rota.');
    }
    final leg = Map<String, dynamic>.from(legs.first as Map);
    final points = decodeFreightPolyline('${leg['shape'] ?? ''}');
    if (points.length < 2) {
      throw const FreightRouteException('Não foi possível traçar a rota.');
    }
    final elevations = [
      for (final value in (leg['elevation'] as List<dynamic>? ?? const []))
        if (value is num) value.toDouble(),
    ];
    final stats = freightElevationStats(
      elevations,
      (leg['elevation_interval'] as num?)?.toDouble() ?? 30,
    );
    final summary = trip['summary'] is Map
        ? Map<String, dynamic>.from(trip['summary'] as Map)
        : const <String, dynamic>{};
    final steps = <FreightRouteStep>[];
    for (final raw in (leg['maneuvers'] as List<dynamic>? ?? const [])) {
      if (raw is! Map) continue;
      final maneuver = Map<String, dynamic>.from(raw);
      final names = maneuver['street_names'];
      final index = ((maneuver['begin_shape_index'] as num?)?.toInt() ?? 0)
          .clamp(0, points.length - 1);
      steps.add(
        FreightRouteStep(
          street: freightLocalStreetName(
            names is List && names.isNotEmpty ? '${names.first}' : '',
            points[index],
          ),
          maneuver: freightManeuverFromValhalla(
            (maneuver['type'] as num?)?.toInt() ?? 0,
          ),
          distanceMeters: ((maneuver['length'] as num?)?.toDouble() ?? 0) * 1000,
          location: points[index],
        ),
      );
    }
    return _RouteGeometry(
      points: points,
      distanceMeters: ((summary['length'] as num?)?.toDouble() ?? 0) * 1000,
      durationSeconds:
          ((summary['time'] as num?)?.toDouble() ?? 0) + stats.extraSeconds,
      elevationGainMeters: stats.gainMeters,
      elevationLossMeters: stats.lossMeters,
      steps: steps,
    );
  }
}

Future<FreightLatLng> currentFreightOrigin() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw const FreightRouteException(
        'Ative a localização para traçar a rota.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission().timeout(
        const Duration(seconds: 8),
        onTimeout: () => LocationPermission.denied,
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const FreightRouteException(
        'Permita a localização para traçar a rota.',
      );
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return FreightLatLng(position.latitude, position.longitude);
  } on FreightRouteException {
    rethrow;
  } catch (_) {
    throw const FreightRouteException(
      'Não foi possível ler a localização atual.',
    );
  }
}

FreightRoute freightRouteFromJson(Map<String, dynamic> json) {
  FreightLatLng point(dynamic raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    return FreightLatLng(
      (map['latitude'] as num).toDouble(),
      (map['longitude'] as num).toDouble(),
    );
  }

  final origin = point(json['origin']);
  final steps = [
    for (final item in (json['steps'] as List<dynamic>? ?? const []))
      if (item is Map)
        FreightRouteStep(
          street: freightLocalStreetName(
            '${item['street'] ?? ''}',
            point(item['location']),
          ),
          maneuver: '${item['maneuver'] ?? 'straight'}',
          distanceMeters: (item['distanceMeters'] as num?)?.toDouble() ?? 0,
          location: point(item['location']),
        ),
  ];
  return FreightRoute(
    query: '${json['query'] ?? ''}',
    destinationLabel: '${json['destinationLabel'] ?? ''}',
    headerStreet: freightLocalStreetName(
      '${json['headerStreet'] ?? ''}',
      origin,
    ),
    origin: origin,
    destination: point(json['destination']),
    points: [
      for (final item in (json['points'] as List<dynamic>? ?? const []))
        point(item),
    ],
    distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0,
    durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 0,
    elevationGainMeters:
        (json['elevationGainMeters'] as num?)?.toDouble() ?? 0,
    elevationLossMeters:
        (json['elevationLossMeters'] as num?)?.toDouble() ?? 0,
    steps: steps,
  );
}

List<FreightLatLng> decodeFreightPolyline(String encoded, {int precision = 6}) {
  var index = 0;
  var lat = 0;
  var lng = 0;
  final factor = mathPow10(precision);
  final points = <FreightLatLng>[];
  while (index < encoded.length) {
    final latitude = _readPolylineValue(encoded, index);
    index = latitude.nextIndex;
    lat += latitude.delta;
    final longitude = _readPolylineValue(encoded, index);
    index = longitude.nextIndex;
    lng += longitude.delta;
    points.add(FreightLatLng(lat / factor, lng / factor));
  }
  return points;
}

({double gainMeters, double lossMeters, double extraSeconds})
freightElevationStats(List<double> elevations, double intervalMeters) {
  var gain = 0.0;
  var loss = 0.0;
  var extra = 0.0;
  final step = intervalMeters > 0 ? intervalMeters : 30.0;
  for (var i = 1; i < elevations.length; i += 1) {
    final delta = elevations[i] - elevations[i - 1];
    final grade = delta / step;
    if (delta > 0) gain += delta;
    if (delta < 0) loss += -delta;
    if (grade > 0.02) {
      extra += (step / 12) * grade * 6;
    } else if (grade < -0.04) {
      extra += (step / 16) * grade.abs() * 3;
    }
  }
  return (
    gainMeters: gain.roundToDouble(),
    lossMeters: loss.roundToDouble(),
    extraSeconds: extra,
  );
}

String freightManeuverFromValhalla(int type) {
  const left = {3, 14, 15, 16, 19, 21, 24};
  const right = {2, 9, 10, 11, 18, 20, 23};
  if (left.contains(type)) return 'left';
  if (right.contains(type)) return 'right';
  return 'straight';
}

String freightSearchQuery(String raw) {
  final query = raw.trim();
  final lower = query.toLowerCase();
  if (lower == 'ceasa') return 'Ceasa Curitiba, PR';
  if (lower == 'casa') {
    return freightHomeAddress;
  }
  if (lower == '970 rua josé' || lower == '970 rua jose') {
    return 'Rua José, 970, Apiaí, SP';
  }
  if (_isJoaoCandidoDestination(lower)) {
    return 'Rua João Cândido de Oliveira, 10, Apiaí, SP';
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

List<String> freightGeocodeCandidates(String query) {
  final normalized = freightSearchQuery(query);
  final lower = query.trim().toLowerCase();
  if (lower == 'casa') {
    return const [
      freightHomeAddress,
      'Rua Ernesto dos Santos Lisboa, 45, Alto da Tenda, Apiaí, SP',
      'Rua Ernesto dos Santos Lisboa, Apiaí, SP',
    ];
  }
  if (_isJoaoCandidoDestination(lower)) {
    return const [
      'Rua João Cândido de Oliveira, 10, Apiaí, SP',
      'Rua João Cândido de Oliveira, Apiaí, SP',
    ];
  }
  if (lower == 'ceasa') {
    return const [
      'Ceasa Curitiba, PR',
      'CEASA, Curitiba, PR',
      'Centrais de Abastecimento, Curitiba',
    ];
  }
  return [normalized];
}

String? freightSavedPlaceLabel(String query) {
  final lower = query.trim().toLowerCase();
  if (lower == 'casa') return 'Casa';
  if (lower == 'ceasa') return 'Ceasa';
  if (_isJoaoCandidoDestination(lower)) {
    return 'Rua João Cândido de Oliveira, 10';
  }
  return null;
}

bool _isJoaoCandidoDestination(String lower) {
  return lower.contains('joão cândido') ||
      lower.contains('joao candido') ||
      lower.contains('joão candido') ||
      lower.contains('joao cândido');
}

ApiClient? _registeredApiClient() {
  try {
    final sl = GetIt.instance;
    if (sl.isRegistered<ApiClient>()) return sl<ApiClient>();
  } catch (_) {}
  return null;
}

_GeocodedPlace? _freightFallbackPlace(String query) {
  final lower = query.trim().toLowerCase();
  if (isFreightHomeAddress(query)) {
    return const _GeocodedPlace(
      label: freightHomeAddress,
      point: freightHomePoint,
    );
  }
  if (_isJoaoCandidoDestination(lower)) {
    return const _GeocodedPlace(
      label: 'Rua João Cândido de Oliveira, 10, Apiaí, SP',
      point: FreightLatLng(-24.4918100, -48.8410208),
    );
  }
  if (lower == 'ceasa') {
    return const _GeocodedPlace(
      label: 'Ceasa Curitiba',
      point: FreightLatLng(-25.5529, -49.3015),
    );
  }
  return null;
}

String _shortStreet(String label) {
  final first = label.split(',').first.trim();
  return first.isEmpty ? label : first;
}

({int delta, int nextIndex}) _readPolylineValue(String encoded, int startIndex) {
  var index = startIndex;
  var result = 0;
  var shift = 0;
  var byte = 0;
  do {
    byte = encoded.codeUnitAt(index) - 63;
    index += 1;
    result |= (byte & 0x1f) << shift;
    shift += 5;
  } while (byte >= 0x20);
  final delta = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  return (delta: delta, nextIndex: index);
}

double mathPow10(int precision) {
  var value = 1.0;
  for (var i = 0; i < precision; i += 1) {
    value *= 10;
  }
  return value;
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
    required this.elevationGainMeters,
    required this.elevationLossMeters,
    required this.steps,
  });

  final List<FreightLatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final double elevationGainMeters;
  final double elevationLossMeters;
  final List<FreightRouteStep> steps;
}
