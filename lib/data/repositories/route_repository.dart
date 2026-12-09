import 'dart:math' as math;

import '../../core/network/api_client.dart';
import '../models/geo_point.dart';
import '../models/place.dart';
import '../models/route_plan.dart';
import 'map_repository.dart';

class RouteRepository {
  RouteRepository({required this.map, required this.api});

  final MapData map;
  final ApiClient api;
  late final _OfflineGraph _graph = _OfflineGraph(map.roads, map.bounds);

  Future<RoutePlan> route(GeoPoint start, Place destination) async {
    Object? remoteError;
    if (api.configured) {
      try {
        return await api.walkingRoute(start, destination.point);
      } catch (error) {
        remoteError = error;
      }
    }
    final local = _graph.route(start, destination.point);
    if (local != null) return local;
    if (remoteError != null)
      throw Exception(
        '$remoteError No valid route exists in the downloaded Saifee Park road graph for these points.',
      );
    throw const RouteUnavailableException(
      'Offline route data covers Saifee Park / Marol only. Connect to the configured backend for a route from another area.',
    );
  }
}

class RouteUnavailableException implements Exception {
  const RouteUnavailableException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _GraphNode {
  const _GraphNode(this.id, this.point, this.x, this.z);
  final String id;
  final GeoPoint point;
  final double x, z;
}

class _GraphEdge {
  const _GraphEdge(this.to, this.meters, this.name);
  final String to, name;
  final double meters;
}

class _QueueEntry {
  const _QueueEntry(this.id, this.score);
  final String id;
  final double score;
}

class _MinHeap {
  final List<_QueueEntry> _items = [];
  bool get isEmpty => _items.isEmpty;

  void push(_QueueEntry entry) {
    _items.add(entry);
    var i = _items.length - 1;
    while (i > 0) {
      final p = (i - 1) ~/ 2;
      if (_items[p].score <= entry.score) break;
      _items[i] = _items[p];
      i = p;
    }
    _items[i] = entry;
  }

  _QueueEntry pop() {
    final first = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      var i = 0;
      while (true) {
        final left = i * 2 + 1, right = left + 1;
        if (left >= _items.length) break;
        final child =
            right < _items.length && _items[right].score < _items[left].score
            ? right
            : left;
        if (_items[child].score >= last.score) break;
        _items[i] = _items[child];
        i = child;
      }
      _items[i] = last;
    }
    return first;
  }
}

class _OfflineGraph {
  _OfflineGraph(List<RoadSegment> roads, this.bounds) {
    for (final road in roads) {
      final a = _nodeFor(road.from), b = _nodeFor(road.to);
      if (a == b) continue;
      final na = _nodes[a]!, nb = _nodes[b]!;
      final meters = _distance(na.point, nb.point);
      if (meters <= 0 || meters > 250) continue;
      _adjacency.putIfAbsent(a, () => []).add(_GraphEdge(b, meters, road.name));
      _adjacency.putIfAbsent(b, () => []).add(_GraphEdge(a, meters, road.name));
    }
  }

  static const originLat = 19.11413;
  static const originLon = 72.875916;
  static const metersPerLat = 110690.0;
  static final metersPerLon = 111320 * math.cos(originLat * math.pi / 180);

  final MapBounds bounds;
  final Map<String, _GraphNode> _nodes = {};
  final Map<String, List<_GraphEdge>> _adjacency = {};

  String _nodeFor(GeoPoint point) {
    final x = (point.longitude - originLon) * metersPerLon;
    final z = -(point.latitude - originLat) * metersPerLat;
    final key = '${(x / 1.5).round()}_${(z / 1.5).round()}';
    _nodes.putIfAbsent(key, () => _GraphNode(key, point, x, z));
    return key;
  }

  RoutePlan? route(GeoPoint start, GeoPoint destination) {
    const margin = 0.0012;
    if (!bounds.contains(start, marginDegrees: margin) ||
        !bounds.contains(destination, marginDegrees: margin))
      return null;
    final startId = _nearest(start), endId = _nearest(destination);
    if (startId == null ||
        endId == null ||
        _distance(start, _nodes[startId]!.point) > 45 ||
        _distance(destination, _nodes[endId]!.point) > 55)
      return null;
    if (startId == endId)
      return RoutePlan(
        points: [_nodes[startId]!.point, _nodes[endId]!.point],
        totalDistanceMeters: 0,
        steps: const [],
        source: RouteSource.offlineOsm,
      );

    final open = _MinHeap()
      ..push(
        _QueueEntry(
          startId,
          _distance(_nodes[startId]!.point, _nodes[endId]!.point),
        ),
      );
    final previous = <String, _GraphEdge>{};
    final g = <String, double>{startId: 0};
    final closed = <String>{};
    while (!open.isEmpty) {
      final current = open.pop();
      if (!closed.add(current.id)) continue;
      if (current.id == endId) break;
      for (final edge in _adjacency[current.id] ?? const <_GraphEdge>[]) {
        final candidate = (g[current.id] ?? double.infinity) + edge.meters;
        if (candidate < (g[edge.to] ?? double.infinity)) {
          g[edge.to] = candidate;
          previous[edge.to] = _GraphEdge(current.id, edge.meters, edge.name);
          open.push(
            _QueueEntry(
              edge.to,
              candidate +
                  _distance(_nodes[edge.to]!.point, _nodes[endId]!.point),
            ),
          );
        }
      }
    }
    if (!previous.containsKey(endId)) return null;
    final ids = <String>[endId];
    var cursor = endId;
    while (cursor != startId) {
      final edge = previous[cursor];
      if (edge == null || ids.length > _nodes.length) return null;
      cursor = edge.to;
      ids.add(cursor);
    }
    final routeIds = ids.reversed.toList();
    final points = routeIds.map((id) => _nodes[id]!.point).toList();
    final steps = <RouteStep>[];
    var distance = 0.0;
    for (var i = 1; i < routeIds.length; i++) {
      final edge = previous[routeIds[i]]!;
      distance += edge.meters;
      final last = steps.isEmpty ? null : steps.last;
      if (last != null && last.streetName == edge.name) {
        steps[steps.length - 1] = RouteStep(
          instruction: last.instruction,
          streetName: last.streetName,
          distanceMeters: last.distanceMeters + edge.meters,
        );
      } else {
        steps.add(
          RouteStep(
            instruction: 'Continue on ${edge.name}',
            streetName: edge.name,
            distanceMeters: edge.meters,
          ),
        );
      }
    }
    return RoutePlan(
      points: points,
      totalDistanceMeters: distance,
      steps: steps,
      source: RouteSource.offlineOsm,
    );
  }

  String? _nearest(GeoPoint point) {
    String? nearest;
    var best = double.infinity;
    for (final node in _nodes.values) {
      final d = _distance(point, node.point);
      if (d < best) {
        best = d;
        nearest = node.id;
      }
    }
    return nearest;
  }

  static double _distance(GeoPoint a, GeoPoint b) {
    final meanLat = (a.latitude + b.latitude) * 0.5 * math.pi / 180;
    final dx = (a.longitude - b.longitude) * 111320 * math.cos(meanLat);
    final dy = (a.latitude - b.latitude) * 110574;
    return math.sqrt(dx * dx + dy * dy);
  }
}
