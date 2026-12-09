class InteriorAsset {
  const InteriorAsset({required this.file, required this.bytes, this.sha256});

  final String file;
  final int bytes;
  final String? sha256;

  factory InteriorAsset.fromJson(Map<String, dynamic> json) => InteriorAsset(
    file: json['file'] as String? ?? '',
    bytes: json['bytes'] is num ? (json['bytes'] as num).toInt() : 0,
    sha256: json['sha256'] as String?,
  );

  Map<String, Object?> toJson() => {
    'file': file,
    'bytes': bytes,
    'sha256': sha256,
  };
}

class InteriorRecord {
  const InteriorRecord({
    required this.id,
    required this.buildingId,
    required this.buildingName,
    required this.floor,
    required this.floorLabel,
    required this.rooms,
    this.model,
    this.video,
  });

  final String id;
  final String buildingId;
  final String buildingName;
  final int floor;
  final String floorLabel;
  final List<Map<String, dynamic>> rooms;
  final InteriorAsset? model;
  final InteriorAsset? video;

  factory InteriorRecord.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? asset(String key) {
      final value = json[key];
      return value is Map ? Map<String, dynamic>.from(value) : null;
    }

    final modelJson = asset('model');
    if (modelJson != null) {
      // `sha256` can refer to the uploaded source; glbSha256 is the served model.
      modelJson['sha256'] = modelJson['glbSha256'];
    }
    final videoJson = asset('video');
    return InteriorRecord(
      id: json['id'] as String? ?? '',
      buildingId: json['buildingId'] as String? ?? '',
      buildingName: json['buildingName'] as String? ?? 'Building',
      floor: json['floor'] is num ? (json['floor'] as num).toInt() : 0,
      floorLabel: json['floorLabel'] as String? ?? 'Floor',
      rooms: (json['rooms'] as List? ?? const [])
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList(),
      model: modelJson == null ? null : InteriorAsset.fromJson(modelJson),
      video: videoJson == null ? null : InteriorAsset.fromJson(videoJson),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'buildingId': buildingId,
    'buildingName': buildingName,
    'floor': floor,
    'floorLabel': floorLabel,
    'rooms': rooms,
    'model': model?.toJson(),
    'video': video?.toJson(),
  };
}
