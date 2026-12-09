import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../../data/models/geo_point.dart';
import '../../data/models/interior.dart';
import '../../data/models/route_plan.dart';

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  bool get configured => AppConfig.apiBase != null;

  Uri _uri(String path) => AppConfig.endpoint(path);

  Future<Map<String, dynamic>> _json(http.Response response) async {
    dynamic body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {
      body = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = body is Map && body['error'] is String
          ? body['error'] as String
          : 'Backend request failed (${response.statusCode}).';
      throw ApiException(response.statusCode, message);
    }
    if (body is! Map)
      throw const FormatException('Backend returned an invalid response.');
    return Map<String, dynamic>.from(body);
  }

  Future<bool> health() async {
    if (!configured) return false;
    try {
      final response = await _client
          .get(_uri('/api/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      return body is Map && body['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<RoutePlan> walkingRoute(GeoPoint start, GeoPoint destination) async {
    if (!configured)
      throw const ApiException(
        0,
        'Backend URL is not configured. Trying the downloaded local road graph.',
      );
    final response = await _client
        .post(
          _uri('/api/navigation/route'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'start': start.toJson(),
            'destination': destination.toJson(),
          }),
        )
        .timeout(const Duration(seconds: 18));
    final route = RoutePlan.fromGraphhopper(await _json(response));
    if (_distanceMeters(route.points.first, start) > 700 ||
        _distanceMeters(route.points.last, destination) > 700) {
      throw const FormatException(
        'The route returned does not end near the selected start and destination.',
      );
    }
    return route;
  }

  Future<List<InteriorRecord>> interiors() async {
    final response = await _client
        .get(_uri('/api/interiors'))
        .timeout(const Duration(seconds: 15));
    final json = await _json(response);
    final values = json['interiors'];
    if (values is! List)
      throw const FormatException('Backend returned an invalid interior list.');
    return values
        .whereType<Map>()
        .map((item) => InteriorRecord.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Uri interiorFileUri(InteriorRecord record, InteriorAsset asset) {
    final base = AppConfig.apiBase;
    if (base == null) throw StateError('Backend URL is not configured.');
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'interiors',
        record.id,
        'files',
        asset.file,
      ],
    );
  }

  Future<http.StreamedResponse> streamFile(Uri uri) => _client
      .send(http.Request('GET', uri))
      .timeout(const Duration(seconds: 30));

  void close() => _client.close();

  static double _distanceMeters(GeoPoint a, GeoPoint b) {
    const radius = 6371000.0;
    final lat1 = a.latitude * math.pi / 180, lat2 = b.latitude * math.pi / 180;
    final dLat = lat2 - lat1,
        dLon = (b.longitude - a.longitude) * math.pi / 180;
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
    return radius *
        2 *
        math.atan2(
          math.sqrt(h.toDouble()),
          math.sqrt(math.max(0, 1 - h.toDouble())),
        );
  }
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  @override
  String toString() => message;
}
