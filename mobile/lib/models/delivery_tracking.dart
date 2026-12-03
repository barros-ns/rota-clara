import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

class DeliveryTracking {
  const DeliveryTracking({
    this.origin,
    this.destination,
    this.position,
    this.accuracy,
    this.capturedAt,
    this.receivedAt,
    this.planUpdatedAt,
    this.eta,
    this.route = const [],
  });

  factory DeliveryTracking.fromRow(Map<String, dynamic> row) {
    LatLng? readPoint(String lat, String lng) {
      final y = row[lat] as num?;
      final x = row[lng] as num?;
      return y == null || x == null ? null : LatLng(y.toDouble(), x.toDouble());
    }

    DateTime? readDate(String key) =>
        DateTime.tryParse(row[key] as String? ?? '');
    return DeliveryTracking(
      origin: readPoint('origin_lat', 'origin_lng'),
      destination: readPoint('destination_lat', 'destination_lng'),
      position: readPoint('latest_lat', 'latest_lng'),
      accuracy: (row['accuracy_m'] as num?)?.toDouble(),
      capturedAt: readDate('captured_at'),
      receivedAt: readDate('received_at'),
      planUpdatedAt: readDate('plan_updated_at'),
      eta: readDate('eta_at'),
      route: [
        for (final pair in (row['route_points'] as List? ?? []))
          LatLng((pair[0] as num).toDouble(), (pair[1] as num).toDouble()),
      ],
    );
  }

  final LatLng? origin, destination, position;
  final double? accuracy;
  final DateTime? capturedAt, receivedAt, planUpdatedAt, eta;
  final List<LatLng> route;

  // Project the GPS fix onto nearby route segments. Withhold the estimate
  // for stale/imprecise positions, off-route fixes and ambiguous crossings.
  double? remainingMeters(DateTime now) {
    final fix = position;
    final time = capturedAt;
    final precision = accuracy;
    if (route.length < 2 ||
        fix == null ||
        time == null ||
        precision == null ||
        precision > 150 ||
        now.difference(time).inSeconds > 300 ||
        time.difference(now).inSeconds > 30) {
      return null;
    }

    const distance = Distance(roundResult: false);
    final candidates = <({double gap, double remaining})>[];
    var later = 0.0;
    final threshold = math.max(80.0, precision * 2);
    final lonScale = 111195 * math.cos(fix.latitude * math.pi / 180);
    double wrap(double value) => (value + 180) % 360 - 180;
    for (var i = route.length - 2; i >= 0; i--) {
      final start = route[i];
      final end = route[i + 1];
      final length = distance(start, end);
      final x = wrap(start.longitude - fix.longitude) * lonScale;
      final y = (start.latitude - fix.latitude) * 111195;
      final dx = wrap(end.longitude - start.longitude) * lonScale;
      final dy = (end.latitude - start.latitude) * 111195;
      final squaredLength = dx * dx + dy * dy;
      if (squaredLength > 0) {
        final fraction = (-(x * dx + y * dy) / squaredLength).clamp(0.0, 1.0);
        final gap = math.sqrt(
          math.pow(x + dx * fraction, 2) + math.pow(y + dy * fraction, 2),
        );
        if (gap <= threshold) {
          candidates.add((
            gap: gap,
            remaining: later + length * (1 - fraction),
          ));
        }
      }
      later += length;
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => a.gap.compareTo(b.gap));
    final closest = candidates.first;
    if (candidates
        .skip(1)
        .any(
          (candidate) =>
              candidate.gap <= closest.gap + precision &&
              (candidate.remaining - closest.remaining).abs() > threshold * 2,
        )) {
      return null;
    }
    return closest.remaining;
  }
}

LatLng? parseTrackingCoordinate(String input) {
  final parts = input.trim().split(RegExp(r'[,;\s]+'));
  if (parts.length != 2) return null;
  final lat = double.tryParse(parts.first);
  final lng = double.tryParse(parts.last);
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat.abs() > 90 ||
      lng.abs() > 180) {
    return null;
  }
  return LatLng(lat, lng);
}

// Keep routes crossing the date line from being drawn across the whole world.
List<List<LatLng>> routeSegments(List<LatLng> route) {
  if (route.length < 2) return [];

  final segments = <List<LatLng>>[
    [route.first],
  ];
  for (var i = 1; i < route.length; i++) {
    final start = route[i - 1];
    final end = route[i];
    final delta = end.longitude - start.longitude;
    if (delta.abs() <= 180) {
      segments.last.add(end);
      continue;
    }
    final edge = delta > 0 ? -180.0 : 180.0;
    final adjustedDelta = delta + 2 * edge;
    final fraction = adjustedDelta == 0
        ? 1.0
        : (edge - start.longitude) / adjustedDelta;
    final latitude =
        start.latitude + fraction * (end.latitude - start.latitude);
    segments.last.add(LatLng(latitude, edge));
    segments.add([LatLng(latitude, -edge), end]);
  }
  return segments;
}
