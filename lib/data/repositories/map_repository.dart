import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../models/geo_point.dart';
import '../models/place.dart';

class RoadSegment {
  const RoadSegment(this.from, this.to, this.name);
  final GeoPoint from;
  final GeoPoint to;
  final String name;
}

class MapBounds {
  const MapBounds({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
  });
  final double minLat, maxLat, minLon, maxLon;

  bool contains(GeoPoint point, {double marginDegrees = 0}) =>
      point.latitude >= minLat - marginDegrees &&
      point.latitude <= maxLat + marginDegrees &&
      point.longitude >= minLon - marginDegrees &&
      point.longitude <= maxLon + marginDegrees;
}

class MapData {
  const MapData({
    required this.geoJson,
    required this.places,
    required this.roads,
    required this.bounds,
  });
  final Map<String, dynamic> geoJson;
  final List<Place> places;
  final List<RoadSegment> roads;
  final MapBounds bounds;

  static Future<MapData> load() async {
    final text = await rootBundle.loadString(
      'public/data/saifee_park_osm.geojson',
    );
    final parsed = await compute(_parseGeoJson, text);
    return MapData(
      geoJson: Map<String, dynamic>.from(parsed['geoJson'] as Map),
      places: (parsed['places'] as List)
          .map((v) => Place.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList(),
      roads: (parsed['roads'] as List).map((v) {
        final road = Map<String, dynamic>.from(v as Map);
        return RoadSegment(
          GeoPoint(
            (road['fromLat'] as num).toDouble(),
            (road['fromLon'] as num).toDouble(),
          ),
          GeoPoint(
            (road['toLat'] as num).toDouble(),
            (road['toLon'] as num).toDouble(),
          ),
          road['name'] as String? ?? 'Unnamed road',
        );
      }).toList(),
      bounds: MapBounds(
        minLat: (parsed['minLat'] as num).toDouble(),
        maxLat: (parsed['maxLat'] as num).toDouble(),
        minLon: (parsed['minLon'] as num).toDouble(),
        maxLon: (parsed['maxLon'] as num).toDouble(),
      ),
    );
  }
}

Map<String, dynamic> _parseGeoJson(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map ||
      decoded['type'] != 'FeatureCollection' ||
      decoded['features'] is! List) {
    throw const FormatException(
      'The bundled OSM file is not a GeoJSON FeatureCollection.',
    );
  }
  final geoJson = Map<String, dynamic>.from(decoded);
  final features = decoded['features'] as List;
  final places = <Map<String, Object?>>[];
  final roads = <Map<String, Object?>>[];
  final seen = <String>{};
  var minLat = double.infinity,
      maxLat = -double.infinity,
      minLon = double.infinity,
      maxLon = -double.infinity;

  void visitCoordinates(dynamic value) {
    if (value is List &&
        value.length >= 2 &&
        value[0] is num &&
        value[1] is num) {
      final lon = (value[0] as num).toDouble(),
          lat = (value[1] as num).toDouble();
      if (lat.isFinite && lon.isFinite) {
        minLat = lat < minLat ? lat : minLat;
        maxLat = lat > maxLat ? lat : maxLat;
        minLon = lon < minLon ? lon : minLon;
        maxLon = lon > maxLon ? lon : maxLon;
      }
      return;
    }
    if (value is List)
      for (final child in value) {
        visitCoordinates(child);
      }
  }

  List<double>? centerOf(dynamic geometry) {
    if (geometry is! Map) return null;
    final type = geometry['type'];
    final coordinates = geometry['coordinates'];
    if (type == 'Point' && coordinates is List && coordinates.length >= 2) {
      return [
        (coordinates[0] as num).toDouble(),
        (coordinates[1] as num).toDouble(),
      ];
    }
    dynamic ring;
    if (type == 'Polygon' && coordinates is List && coordinates.isNotEmpty)
      ring = coordinates.first;
    if (type == 'MultiPolygon' &&
        coordinates is List &&
        coordinates.isNotEmpty &&
        coordinates.first is List &&
        (coordinates.first as List).isNotEmpty)
      ring = (coordinates.first as List).first;
    if (ring is! List || ring.isEmpty) return null;
    var lon = 0.0, lat = 0.0, count = 0;
    for (final coordinate in ring) {
      if (coordinate is List &&
          coordinate.length >= 2 &&
          coordinate[0] is num &&
          coordinate[1] is num) {
        lon += (coordinate[0] as num).toDouble();
        lat += (coordinate[1] as num).toDouble();
        count++;
      }
    }
    return count == 0 ? null : [lon / count, lat / count];
  }

  for (var i = 0; i < features.length; i++) {
    final feature = features[i];
    if (feature is! Map) continue;
    final props = feature['properties'] is Map
        ? Map<String, dynamic>.from(feature['properties'] as Map)
        : <String, dynamic>{};
    final geometry = feature['geometry'];
    if (geometry is! Map) continue;
    visitCoordinates(geometry['coordinates']);
    final name = props['name']?.toString().trim() ?? '';
    final center = centerOf(geometry);
    if (name.isNotEmpty && center != null) {
      final id = (feature['id'] ?? props['@id'] ?? 'osm-$i').toString();
      final dedupeKey = '$id:$name';
      if (seen.add(dedupeKey)) {
        places.add({
          'id': id,
          'name': name,
          'category': _category(props, name),
          'longitude': center[0],
          'latitude': center[1],
          'isBuilding': props.containsKey('building'),
        });
      }
    }
    if (props['highway'] != null &&
        geometry['type'] == 'LineString' &&
        geometry['coordinates'] is List) {
      final line = geometry['coordinates'] as List;
      final blocked =
          props['foot'] == 'no' ||
          props['access'] == 'private' ||
          props['highway'] == 'motorway' ||
          props['highway'] == 'motorway_link';
      if (!blocked) {
        for (var j = 0; j + 1 < line.length; j++) {
          final a = line[j], b = line[j + 1];
          if (a is List && b is List && a.length >= 2 && b.length >= 2) {
            roads.add({
              'fromLon': (a[0] as num).toDouble(),
              'fromLat': (a[1] as num).toDouble(),
              'toLon': (b[0] as num).toDouble(),
              'toLat': (b[1] as num).toDouble(),
              'name':
                  props['name']?.toString() ??
                  props['highway']?.toString() ??
                  'Unnamed road',
            });
          }
        }
      }
    }
  }
  if (!minLat.isFinite)
    throw const FormatException('The bundled OSM map contains no coordinates.');
  return {
    'geoJson': geoJson,
    'places': places,
    'roads': roads,
    'minLat': minLat,
    'maxLat': maxLat,
    'minLon': minLon,
    'maxLon': maxLon,
  };
}

String _category(Map<String, dynamic> properties, String name) {
  final lower = name.toLowerCase();
  final amenity = properties['amenity']?.toString() ?? '';
  if (RegExp(r'masjid|mosque|worship').hasMatch(lower) ||
      amenity == 'place_of_worship')
    return 'Religious';
  if (RegExp(r'hospital|clinic|medical|chemist|pharmacy').hasMatch(lower) ||
      ['hospital', 'clinic', 'pharmacy'].contains(amenity))
    return 'Medical';
  if (RegExp(r'school|college|jamea').hasMatch(lower) || amenity == 'school')
    return 'Education';
  if (properties.containsKey('shop') ||
      ['restaurant', 'cafe', 'bank'].contains(amenity))
    return 'Commercial';
  return properties.containsKey('building') ? 'Building' : 'Place';
}
