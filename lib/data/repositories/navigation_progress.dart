import 'dart:math' as math;

import '../models/geo_point.dart';
import '../models/route_plan.dart';

class RouteProgress {
  const RouteProgress({
    required this.completedMeters,
    required this.remainingMeters,
    required this.distanceFromRouteMeters,
    required this.segmentIndex,
    required this.nextPoint,
  });
  final double completedMeters;
  final double remainingMeters;
  final double distanceFromRouteMeters;
  final int segmentIndex;
  final GeoPoint nextPoint;
}

class RouteProgressTracker {
  int _lastSegment = 0;
  double _lastCompleted = 0;
  RoutePlan? _cachedRoute;
  List<double> _lengths = const [];
  List<double> _cumulative = const [];
  double _total = 0;

  void reset() {
    _lastSegment = 0;
    _lastCompleted = 0;
  }

  RouteProgress? update(GeoPoint point, RoutePlan route) {
    if (route.points.length < 2) return null;
    if (!identical(_cachedRoute, route)) {
      final lengths = <double>[];
      final cumulative = <double>[0];
      for (var i = 0; i + 1 < route.points.length; i++) {
        final length = _distance(route.points[i], route.points[i + 1]);
        lengths.add(length);
        cumulative.add(cumulative.last + length);
      }
      _cachedRoute = route;
      _lengths = lengths;
      _cumulative = cumulative;
      _total = cumulative.last;
    }
    var bestGap = double.infinity;
    var bestCompleted = _lastCompleted;
    var bestIndex = _lastSegment;
    final first = math.max(0, _lastSegment - 1);
    for (var i = first; i < _lengths.length; i++) {
      final a = route.points[i], b = route.points[i + 1];
      final mean =
          (a.latitude + b.latitude + point.latitude) / 3 * math.pi / 180;
      final ax = a.longitude * 111320 * math.cos(mean),
          az = -a.latitude * 110574;
      final bx = b.longitude * 111320 * math.cos(mean),
          bz = -b.latitude * 110574;
      final px = point.longitude * 111320 * math.cos(mean),
          pz = -point.latitude * 110574;
      final dx = bx - ax, dz = bz - az;
      final denominator = dx * dx + dz * dz;
      final t = denominator == 0
          ? 0.0
          : (((px - ax) * dx + (pz - az) * dz) / denominator)
                .clamp(0.0, 1.0)
                .toDouble();
      final gap = math.sqrt(
        math.pow(px - (ax + t * dx), 2) + math.pow(pz - (az + t * dz), 2),
      );
      final completed = _cumulative[i] + t * _lengths[i];
      if (gap < bestGap) {
        bestGap = gap;
        bestCompleted = math.max(_lastCompleted, completed);
        bestIndex = i;
      }
    }
    if (!bestGap.isFinite) return null;
    _lastSegment = bestIndex;
    _lastCompleted = math.max(_lastCompleted, bestCompleted);
    return RouteProgress(
      completedMeters: _lastCompleted,
      remainingMeters: math.max(0, _total - _lastCompleted),
      distanceFromRouteMeters: bestGap,
      segmentIndex: bestIndex,
      nextPoint: route.points[math.min(bestIndex + 1, route.points.length - 1)],
    );
  }

  static double _distance(GeoPoint a, GeoPoint b) {
    const r = 6371000.0;
    final p1 = a.latitude * math.pi / 180, p2 = b.latitude * math.pi / 180;
    final dp = p2 - p1, dl = (b.longitude - a.longitude) * math.pi / 180;
    final h =
        math.pow(math.sin(dp / 2), 2) +
        math.cos(p1) * math.cos(p2) * math.pow(math.sin(dl / 2), 2);
    return r *
        2 *
        math.atan2(
          math.sqrt(h.toDouble()),
          math.sqrt(math.max(0, 1 - h.toDouble())),
        );
  }
}
