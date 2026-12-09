import 'geo_point.dart';

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.point,
    required this.isBuilding,
  });

  final String id;
  final String name;
  final String category;
  final GeoPoint point;
  final bool isBuilding;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'latitude': point.latitude,
    'longitude': point.longitude,
    'isBuilding': isBuilding,
  };

  factory Place.fromJson(Map<String, dynamic> json) => Place(
    id: json['id'] as String,
    name: json['name'] as String,
    category: json['category'] as String? ?? 'place',
    point: GeoPoint(
      (json['latitude'] as num).toDouble(),
      (json['longitude'] as num).toDouble(),
    ),
    isBuilding: json['isBuilding'] == true,
  );
}
