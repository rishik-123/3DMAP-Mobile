import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:convert/convert.dart';
import 'package:path_provider/path_provider.dart';

import '../network/api_client.dart';

class AssetCache {
  AssetCache(this.api);
  final ApiClient api;
  static const maxModelBytes = 80 * 1024 * 1024;
  final Map<String, Future<File>> _inflight = {};
  Future<Directory>? _directory;

  Future<Directory> get directory => _directory ??= _openDirectory();

  Future<Directory> _openDirectory() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}interior-models',
    );
    await dir.create(recursive: true);
    return dir;
  }

  String _key(String value) => sha256.convert(utf8.encode(value)).toString();

  String _recordKey(String recordId, String fileName, String? digest) =>
      'interior:$recordId/$fileName:${digest ?? 'unhashed'}';

  Future<File?> cached(Uri uri) => cachedAsset(uri.toString());

  Future<File?> cachedInterior(
    String recordId,
    String fileName,
    String? digest,
  ) => cachedAsset(_recordKey(recordId, fileName, digest));

  Future<File?> cachedAsset(String stableKey) async {
    final file = File(
      '${(await directory).path}${Platform.pathSeparator}${_key(stableKey)}.glb',
    );
    return await file.exists() && await file.length() > 0 ? file : null;
  }

  Future<File> getOrDownload(
    Uri uri, {
    String? stableKey,
    String? expectedSha256,
    int? expectedBytes,
  }) {
    final cacheKey = stableKey == null
        ? uri.toString()
        : '$stableKey:${expectedSha256 ?? 'unhashed'}';
    final key = _key(cacheKey);
    return _inflight.putIfAbsent(key, () async {
      try {
        final existing = await cachedAsset(cacheKey);
        if (existing != null) return existing;
        final response = await api.streamFile(uri);
        if (response.statusCode != HttpStatus.ok) {
          await response.stream.drain<void>();
          throw ApiException(
            response.statusCode,
            'Could not download the interior model (${response.statusCode}).',
          );
        }
        final length = response.contentLength;
        if ((length != null && (length <= 0 || length > maxModelBytes)) ||
            (expectedBytes != null && expectedBytes > maxModelBytes)) {
          await response.stream.drain<void>();
          throw const ApiException(
            413,
            'The model is empty or larger than the 80 MB mobile limit.',
          );
        }
        final dir = await directory;
        final target = File('${dir.path}${Platform.pathSeparator}$key.glb');
        final temporary = File('${target.path}.part');
        final sink = temporary.openWrite();
        final digestSink = AccumulatorSink<Digest>();
        final digestInput = sha256.startChunkedConversion(digestSink);
        var received = 0;
        try {
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 30),
          )) {
            received += chunk.length;
            if (received > maxModelBytes)
              throw const ApiException(
                413,
                'The model exceeds the 80 MB mobile limit.',
              );
            sink.add(chunk);
            digestInput.add(chunk);
          }
          digestInput.close();
          await sink.flush();
          await sink.close();
          if (received < 12)
            throw const FormatException(
              'The downloaded model is too small to be a valid GLB.',
            );
          final handle = await temporary.open();
          final header = await handle.read(4);
          await handle.close();
          if (ascii.decode(header, allowInvalid: true) != 'glTF')
            throw const FormatException(
              'The downloaded file is not a GLB model.',
            );
          if (await target.exists()) await target.delete();
          return await temporary.rename(target.path);
        } catch (_) {
          await sink.close();
          if (await temporary.exists()) await temporary.delete();
          rethrow;
        }
      } finally {
        _inflight.remove(key);
      }
    });
  }
}
