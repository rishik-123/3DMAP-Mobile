import 'dart:convert';
import 'dart:io';
import 'dart:math';

class LocalModelServer {
  HttpServer? _server;
  String? _modelUrl;

  Future<String> start(File model) async {
    await close();
    if (!await model.exists() || await model.length() == 0)
      throw const FileSystemException('Cached model is missing.');
    final tokenBytes = List<int>.generate(
      24,
      (_) => Random.secure().nextInt(256),
    );
    final token = base64Url.encode(tokenBytes).replaceAll('=', '');
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: false,
    );
    _server = server;
    _modelUrl = 'http://localhost:${server.port}/$token/model.glb';
    server.listen((request) async {
      final response = request.response;
      if ((request.method != 'GET' && request.method != 'HEAD') ||
          request.uri.path != '/$token/model.glb') {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      try {
        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType('model', 'gltf-binary');
        response.headers.contentLength = await model.length();
        response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        response.headers.set(HttpHeaders.accessControlAllowOriginHeader, '*');
        if (request.method == 'HEAD') {
          await response.close();
        } else {
          await response.addStream(model.openRead());
          await response.close();
        }
      } catch (_) {
        try {
          await response.close();
        } catch (_) {
          /* Connection already closed. */
        }
      }
    });
    return _modelUrl!;
  }

  String? get url => _modelUrl;

  Future<void> close() async {
    final server = _server;
    _server = null;
    _modelUrl = null;
    await server?.close(force: true);
  }
}
