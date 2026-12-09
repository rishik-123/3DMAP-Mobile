class AppConfig {
  AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static Uri? get apiBase {
    final value = apiBaseUrl.trim();
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      throw const FormatException(
        'API_BASE_URL must be a valid HTTPS base URL.',
      );
    }
    final local = const {
      'localhost',
      '127.0.0.1',
      '10.0.2.2',
      '::1',
    }.contains(uri.host);
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) {
      throw const FormatException(
        'Use HTTPS for the backend URL. HTTP is allowed only for local development.',
      );
    }
    return uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  static Uri endpoint(String path) {
    final base = apiBase;
    if (base == null)
      throw StateError(
        'Backend URL is not configured. Local map and offline routing remain available.',
      );
    final suffix = path.startsWith('/') ? path : '/$path';
    return Uri.parse('${base.toString()}$suffix');
  }
}
