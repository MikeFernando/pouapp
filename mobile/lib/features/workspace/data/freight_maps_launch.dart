import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'freight_route_service.dart';

const freightMapsLaunchTimeout = Duration(seconds: 4);

/// Opens turn-by-turn directions from the current location to [rawQuery].
///
/// Waze is preferred when it is installed. Google Maps is the fallback,
/// including the browser if the Maps app cannot open.
Future<bool> openFreightDirections(String rawQuery) async {
  final destination = freightSearchQuery(rawQuery);
  if (destination.isEmpty) return false;

  final origin = await freightCurrentOrigin();
  for (final uri in freightDirectionUris(
    destination: destination,
    origin: origin,
  )) {
    if (await launchFreightMapsUri(uri)) return true;
  }
  return false;
}

/// Candidate map apps, in the order they should be tried.
List<Uri> freightDirectionUris({
  required String destination,
  FreightGeoPoint? origin,
}) {
  return [
    wazeNavigateUri(destination),
    googleMapsDirectionsUri(destination: destination, origin: origin),
    googleMapsNavigationUri(destination),
  ];
}

Uri wazeNavigateUri(String destination) {
  return Uri(
    scheme: 'waze',
    queryParameters: {'q': destination, 'navigate': 'yes'},
  );
}

Uri googleMapsDirectionsUri({
  required String destination,
  FreightGeoPoint? origin,
}) {
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'travelmode': 'driving',
    'dir_action': 'navigate',
    if (origin != null) 'origin': '${origin.latitude},${origin.longitude}',
  });
}

Uri googleMapsNavigationUri(String destination) {
  return Uri.parse(
    'google.navigation:q=${Uri.encodeComponent(destination)}&mode=d',
  );
}

Future<bool> launchFreightMapsUri(Uri uri) async {
  try {
    if (uri.scheme != 'https' && !await canLaunchUrl(uri)) return false;
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    ).timeout(freightMapsLaunchTimeout, onTimeout: () => false);
  } catch (_) {
    return false;
  }
}

/// Current GPS point, or null when location is unavailable.
Future<FreightGeoPoint?> freightCurrentOrigin() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission().timeout(
        const Duration(seconds: 4),
        onTimeout: () => LocationPermission.denied,
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 6),
      ),
    );
    return FreightGeoPoint(position.latitude, position.longitude);
  } catch (_) {
    return null;
  }
}

class FreightGeoPoint {
  const FreightGeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}
