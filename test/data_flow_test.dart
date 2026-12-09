import 'package:flutter_test/flutter_test.dart';
import 'package:saifee_park_mobile/data/models/geo_point.dart';
import 'package:saifee_park_mobile/data/models/interior.dart';
import 'package:saifee_park_mobile/data/models/place.dart';
import 'package:saifee_park_mobile/data/models/route_plan.dart';
import 'package:saifee_park_mobile/data/repositories/map_repository.dart';
import 'package:saifee_park_mobile/data/repositories/navigation_progress.dart';
import 'package:saifee_park_mobile/data/repositories/route_repository.dart';
import 'package:saifee_park_mobile/core/network/api_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MapData map;
  late ApiClient api;

  setUpAll(() async {
    map = await MapData.load();
    api = ApiClient();
  });
  tearDownAll(() => api.close());

  test(
    'loads actual bundled OSM places, roads and valid geographic bounds',
    () {
      expect(map.places, isNotEmpty);
      expect(map.roads, isNotEmpty);
      expect(map.bounds.minLat, lessThan(map.bounds.maxLat));
      expect(map.bounds.minLon, lessThan(map.bounds.maxLon));
      expect(
        map.places.every(
          (p) => p.point.latitude.abs() <= 90 && p.point.longitude.abs() <= 180,
        ),
        isTrue,
      );
    },
  );

  test(
    'offline A* follows a real bundled road edge and labels its source',
    () async {
      final road = map.roads.firstWhere((segment) {
        final dLat = segment.from.latitude - segment.to.latitude;
        final dLon = segment.from.longitude - segment.to.longitude;
        return dLat.abs() + dLon.abs() > 0.00003;
      });
      final target = Place(
        id: 'test-road-end',
        name: road.name,
        category: 'Road',
        point: road.to,
        isBuilding: false,
      );
      final route = await RouteRepository(
        map: map,
        api: api,
      ).route(road.from, target);
      expect(route.source, RouteSource.offlineOsm);
      expect(route.points.length, greaterThanOrEqualTo(2));
      expect(route.totalDistanceMeters, greaterThan(0));
    },
  );

  test(
    'offline routing refuses a source outside the downloaded map area',
    () async {
      final destination = Place(
        id: 'saifee-test',
        name: 'Saifee Park',
        category: 'Place',
        point: const GeoPoint(19.11413, 72.875916),
        isBuilding: false,
      );
      await expectLater(
        RouteRepository(
          map: map,
          api: api,
        ).route(const GeoPoint(19.205, 72.869), destination),
        throwsA(isA<RouteUnavailableException>()),
      );
    },
  );

  test(
    'model metadata uses the checksum for the served GLB, not source upload',
    () {
      final record = InteriorRecord.fromJson({
        'id': 'floor-1',
        'model': {
          'file': 'model.glb',
          'bytes': 16,
          'sha256': 'source-hash',
          'glbSha256': 'served-glb-hash',
        },
      });
      expect(record.model!.sha256, 'served-glb-hash');
    },
  );

  test('GPS progress projects onto the route and advances monotonically', () {
    const route = RoutePlan(
      points: [GeoPoint(19.1, 72.8), GeoPoint(19.1, 72.801)],
      totalDistanceMeters: 111,
      steps: [],
      source: RouteSource.offlineOsm,
    );
    final tracker = RouteProgressTracker();
    final middle = tracker.update(const GeoPoint(19.1, 72.8005), route)!;
    final later = tracker.update(const GeoPoint(19.1, 72.8003), route)!;
    expect(middle.completedMeters, greaterThan(45));
    expect(later.completedMeters, greaterThanOrEqualTo(middle.completedMeters));
    expect(middle.distanceFromRouteMeters, lessThan(2));
  });
}
