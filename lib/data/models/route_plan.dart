import 'geo_point.dart';

enum RouteSource { graphhopper, offlineOsm }

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.streetName,
    required this.distanceMeters,
  });

  final String instruction;
  final String streetName;
  final double distanceMeters;

  factory RouteStep.fromJson(Map<String, dynamic> json) => RouteStep(
    instruction: json['instruction'] is String
        ? json['instruction'] as String
        : 'Continue',
    streetName: json['streetName'] is String
        ? json['streetName'] as String
        : '',
    distanceMeters: json['distanceMeters'] is num
        ? (json['distanceMeters'] as num).toDouble()
        : 0,
  );
}

class RoutePlan {
  const RoutePlan({
    required this.points,
    required this.totalDistanceMeters,
    required this.steps,
    required this.source,
  });

  final List<GeoPoint> points;
  final double totalDistanceMeters;
  final List<RouteStep> steps;
  final RouteSource source;

  factory RoutePlan.fromGraphhopper(Map<String, dynamic> json) {
    final rawPoints = json['points'];
    final distance = json['totalDistanceMeters'];
    if (rawPoints is! List ||
        rawPoints.length < 2 ||
        distance is! num ||
        distance < 0) {
      throw const FormatException(
        'The route service returned incomplete route data.',
      );
    }
    final points = <GeoPoint>[];
    for (final value in rawPoints) {
      if (value is! List ||
          value.length < 2 ||
          value[0] is! num ||
          value[1] is! num) {
        throw const FormatException(
          'The route service returned invalid coordinates.',
        );
      }
      final lon = (value[0] as num).toDouble();
      final lat = (value[1] as num).toDouble();
      if (!lat.isFinite || !lon.isFinite || lat.abs() > 85 || lon.abs() > 180) {
        throw const FormatException(
          'The route service returned coordinates outside valid bounds.',
        );
      }
      points.add(GeoPoint(lat, lon));
    }
    final rawSteps = json['steps'];
    final steps = rawSteps is List
        ? rawSteps
              .whereType<Map>()
              .map(
                (step) => RouteStep.fromJson(Map<String, dynamic>.from(step)),
              )
              .toList()
        : <RouteStep>[];
    return RoutePlan(
      points: points,
      totalDistanceMeters: distance.toDouble(),
      steps: steps,
      source: RouteSource.graphhopper,
    );
  }
}
