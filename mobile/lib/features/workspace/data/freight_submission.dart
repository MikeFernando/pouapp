import '../domain/freight_request.dart';

/// Isolated send point for a freight request.
///
/// There is no freight endpoint yet, so the request stays on the device and
/// the screen reports success without inventing price, distance or schedule.
class FreightSubmission {
  const FreightSubmission();

  Future<void> submit(FreightRequest request) async {
    // Kept as the single hand-off for a future freight API.
    assert(request.description.isNotEmpty);
  }
}
