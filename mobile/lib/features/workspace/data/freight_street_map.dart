import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../domain/freight_route.dart';

import '../domain/freight_route_progress.dart';

/// A real street or railway segment drawn on the freight map.
class FreightStreetWay {
  const FreightStreetWay({
    required this.name,
    required this.kind,
    required this.points,
    required this.railway,
  });

  final String name;
  final String kind;
  final List<FreightLatLng> points;
  final bool railway;

  FreightLatLng get labelPoint => points[points.length ~/ 2];

  /// Direction of the street at [labelPoint], in degrees clockwise from north.
  double get labelBearing {
    if (points.length < 2) return 0;
    final mid = points.length ~/ 2;
    final start = points[mid == 0 ? 0 : mid - 1];
    final end = points[mid >= points.length - 1 ? mid : mid + 1];
    if (start.latitude == end.latitude && start.longitude == end.longitude) {
      return freightBearing(points.first, points.last);
    }
    return freightBearing(start, end);
  }
}

/// Screen rotation that lays a street name along the road and keeps it readable.
double freightStreetLabelAngle({
  required double streetBearing,
  required double mapRotation,
}) {
  var degrees = streetBearing + mapRotation - 90;
  degrees = (degrees + 180) % 360 - 180;
  if (degrees > 90) degrees -= 180;
  if (degrees < -90) degrees += 180;
  return degrees * math.pi / 180;
}

/// Loads nearby streets and railways from OpenStreetMap.
class FreightStreetMap {
  FreightStreetMap({Dio? dio})
    : _dio =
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

  Future<List<FreightStreetWay>> around(
    FreightLatLng center, {
    int radiusMeters = 900,
  }) async {
    final query =
        '''
[out:json][timeout:25];
(
  way["highway"](around:$radiusMeters,${center.latitude},${center.longitude});
  way["railway"](around:$radiusMeters,${center.latitude},${center.longitude});
);
out geom;
''';
    try {
      final osmWays = await _fromOsmMap(center, radiusMeters: radiusMeters);
      if (osmWays.isNotEmpty) return osmWays;
    } catch (_) {
      // Overpass remains available if the map download fails.
    }
    for (final url in const [
      'https://overpass-api.de/api/interpreter',
      'https://overpass.kumi.systems/api/interpreter',
    ]) {
      try {
        final response = await _dio.post<Map<String, dynamic>>(
          url,
          data: {'data': query},
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            sendTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 8),
          ),
        );
        final ways = parseFreightStreetWays(response.data);
        if (ways.isNotEmpty) return ways;
      } catch (_) {
        // Try the next street server.
      }
    }
    return const [];
  }

  Future<List<FreightStreetWay>> _fromOsmMap(
    FreightLatLng center, {
    required int radiusMeters,
  }) async {
    final latDelta = radiusMeters / 111320.0;
    final lonDelta =
        radiusMeters /
        (111320.0 *
            math.cos(center.latitude * math.pi / 180).abs().clamp(0.2, 1));
    final bbox = [
      center.longitude - lonDelta,
      center.latitude - latDelta,
      center.longitude + lonDelta,
      center.latitude + latDelta,
    ].join(',');
    final response = await _dio.get<String>(
      'https://api.openstreetmap.org/api/0.6/map',
      queryParameters: {'bbox': bbox},
      options: Options(
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(seconds: 20),
        headers: const {'Accept': '*/*'},
      ),
    );
    return parseFreightOsmMapXml(response.data ?? '');
  }
}

List<FreightStreetWay> parseFreightStreetWays(Map<String, dynamic>? data) {
  final elements = data?['elements'];
  if (elements is! List) return const [];
  final ways = <FreightStreetWay>[];
  for (final raw in elements) {
    if (raw is! Map) continue;
    final element = Map<String, dynamic>.from(raw);
    final geometry = element['geometry'];
    if (geometry is! List || geometry.length < 2) continue;
    final tags = element['tags'] is Map
        ? Map<String, dynamic>.from(element['tags'] as Map)
        : const <String, dynamic>{};
    final points = <FreightLatLng>[
      for (final node in geometry)
        if (node is Map && node['lat'] is num && node['lon'] is num)
          FreightLatLng(
            (node['lat'] as num).toDouble(),
            (node['lon'] as num).toDouble(),
          ),
    ];
    if (points.length < 2) continue;
    final railway = tags['railway'] != null;
    ways.add(
      FreightStreetWay(
        name: freightLocalStreetName(
          '${tags['name'] ?? ''}',
          points[points.length ~/ 2],
        ),
        kind: '${tags['highway'] ?? tags['railway'] ?? ''}',
        points: points,
        railway: railway,
      ),
    );
  }
  return ways;
}

/// Builds street and railway lines from an OpenStreetMap map download.
List<FreightStreetWay> parseFreightOsmMapXml(String xml) {
  if (xml.trim().isEmpty) return const [];
  final nodes = <String, FreightLatLng>{};
  for (final match in RegExp(r'<node\b([^>]*)/?>').allMatches(xml)) {
    final attrs = match.group(1) ?? '';
    final id = _xmlAttr(attrs, 'id');
    final lat = double.tryParse(_xmlAttr(attrs, 'lat') ?? '');
    final lon = double.tryParse(_xmlAttr(attrs, 'lon') ?? '');
    if (id == null || lat == null || lon == null) continue;
    nodes[id] = FreightLatLng(lat, lon);
  }

  final ways = <FreightStreetWay>[];
  final wayPattern = RegExp(r'<way\b[^>]*>(.*?)</way>', dotAll: true);
  final nodeRefPattern = RegExp(r'<nd\b[^>]*\bref="([^"]+)"');
  final tagPattern = RegExp(r'<tag\b[^>]*\bk="([^"]+)"[^>]*\bv="([^"]*)"');
  for (final match in wayPattern.allMatches(xml)) {
    final body = match.group(1) ?? '';
    final tags = <String, String>{
      for (final tag in tagPattern.allMatches(body))
        tag.group(1)!: _unescapeXml(tag.group(2) ?? ''),
    };
    final highway = tags['highway'];
    final railway = tags['railway'];
    if (highway == null && railway == null) continue;
    final points = <FreightLatLng>[
      for (final node in nodeRefPattern.allMatches(body))
        if (nodes[node.group(1)!] != null) nodes[node.group(1)!]!,
    ];
    if (points.length < 2) continue;
    ways.add(
      FreightStreetWay(
        name: freightLocalStreetName(
          tags['name'] ?? '',
          points[points.length ~/ 2],
        ),
        kind: highway ?? railway ?? '',
        points: points,
        railway: railway != null,
      ),
    );
  }
  return ways;
}

String? _xmlAttr(String attrs, String name) {
  return RegExp('$name="([^"]*)"').firstMatch(attrs)?.group(1);
}

String _unescapeXml(String value) {
  return value
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}

double freightStreetWidth(FreightStreetWay way) {
  if (way.railway) return 3.2;
  switch (way.kind) {
    case 'primary':
    case 'secondary':
    case 'trunk':
      return 8;
    case 'tertiary':
      return 6.5;
    case 'residential':
    case 'unclassified':
      return 5.4;
    default:
      return 4.2;
  }
}

List<FreightStreetWay> freightStreetLabels(
  List<FreightStreetWay> ways,
  FreightLatLng user, {
  int limit = 10,
  Set<String> hideNames = const {},
}) {
  final named =
      ways
          .where(
            (way) =>
                !way.railway &&
                way.name.trim().isNotEmpty &&
                !hideNames.contains(way.name.trim()),
          )
          .toList()
        ..sort(
          (a, b) => freightDistanceMeters(
            user,
            a.labelPoint,
          ).compareTo(freightDistanceMeters(user, b.labelPoint)),
        );
  final seen = <String>{};
  return [
    for (final way in named)
      if (seen.add(way.name.trim())) way,
  ].take(limit).toList();
}
