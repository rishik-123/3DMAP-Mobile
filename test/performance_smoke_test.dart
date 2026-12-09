import 'package:flutter_test/flutter_test.dart';
import 'package:saifee_park_mobile/core/network/api_client.dart';
import 'package:saifee_park_mobile/data/models/place.dart';
import 'package:saifee_park_mobile/data/repositories/map_repository.dart';
import 'package:saifee_park_mobile/data/repositories/route_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('records bundled map parse and first local route timings', () async {
    final parseWatch = Stopwatch()..start();
    final map = await MapData.load();
    parseWatch.stop();

    final road = map.roads.firstWhere(
      (segment) =>
          (segment.from.latitude - segment.to.latitude).abs() +
              (segment.from.longitude - segment.to.longitude).abs() >
          0.00003,
    );
    final api = ApiClient();
    final routeWatch = Stopwatch()..start();
    final route = await RouteRepository(map: map, api: api).route(
      road.from,
      Place(
        id: 'perf-end',
        name: road.name,
        category: 'Road',
        point: road.to,
        isBuilding: false,
      ),
    );
    routeWatch.stop();
    api.close();

    // These are host-test measurements, not phone FPS or memory results.
    // ignore: avoid_print
    print(
      'PERF host map_load_ms=${parseWatch.elapsedMilliseconds} roads=${map.roads.length} places=${map.places.length}',
    );
    // ignore: avoid_print
    print(
      'PERF host first_astar_ms=${routeWatch.elapsedMilliseconds} points=${route.points.length} distance_m=${route.totalDistanceMeters.toStringAsFixed(1)}',
    );
    expect(route.totalDistanceMeters, greaterThan(0));
  });
}
