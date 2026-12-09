import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/network/api_client.dart';
import '../../core/storage/asset_cache.dart';
import '../models/interior.dart';

class InteriorListResult {
  const InteriorListResult(this.items, {required this.isCached, this.message});
  final List<InteriorRecord> items;
  final bool isCached;
  final String? message;
}

class InteriorRepository {
  InteriorRepository({required this.api, required this.cache})
    : _metadata = _metadataFile();
  final ApiClient api;
  final AssetCache cache;
  final Future<File> _metadata;
  Future<InteriorListResult>? _inflight;

  static Future<File> _metadataFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}interiors-index.json');
  }

  Future<InteriorListResult> list({bool refresh = false}) {
    if (!refresh && _inflight != null) return _inflight!;
    final request = _load();
    _inflight = request;
    return request.whenComplete(() {
      if (identical(_inflight, request)) _inflight = null;
    });
  }

  Future<InteriorListResult> _load() async {
    try {
      final items = await api.interiors();
      final file = await _metadata;
      final temporary = File('${file.path}.part');
      await temporary.writeAsString(
        jsonEncode(items.map((item) => item.toJson()).toList()),
        flush: true,
      );
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
      return InteriorListResult(items, isCached: false);
    } catch (error) {
      try {
        final file = await _metadata;
        if (await file.exists()) {
          final decoded = jsonDecode(await file.readAsString());
          if (decoded is List) {
            final items = decoded
                .whereType<Map>()
                .map(
                  (item) =>
                      InteriorRecord.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList();
            return InteriorListResult(
              items,
              isCached: true,
              message:
                  'Showing saved interior information while the backend is unavailable.',
            );
          }
        }
      } catch (_) {
        // A damaged metadata cache is ignored; fresh data can replace it later.
      }
      return InteriorListResult(
        const [],
        isCached: false,
        message: error.toString(),
      );
    }
  }

  Future<File> modelFile(InteriorRecord record) async {
    final model = record.model;
    if (model == null || model.file.isEmpty)
      throw const FormatException('This floor has no 3D model.');
    final cached = await cache.cachedInterior(
      record.id,
      model.file,
      model.sha256,
    );
    if (cached != null) return cached;
    final uri = api.interiorFileUri(record, model);
    return cache.getOrDownload(
      uri,
      stableKey: 'interior:${record.id}/${model.file}',
      expectedSha256: model.sha256,
      expectedBytes: model.bytes,
    );
  }
}
