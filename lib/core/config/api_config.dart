import 'package:flutter/foundation.dart' show kReleaseMode;

/// The API address could not be determined safely. [message] says what to do.
class ApiConfigException implements Exception {
  const ApiConfigException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the HisabAI API lives.
///
/// The address is chosen at build/run time, never by editing code:
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
///
/// Rules (see docs/F0-run-and-build-commands.md):
///  - An explicit `API_BASE_URL` is always used.
///  - Without one, a DEBUG or PROFILE build talks to the Android emulator's view of the host
///    machine (`http://10.0.2.2:8000`). It never silently falls back to a hosted server.
///  - A RELEASE build without one refuses to start ([ApiConfigException]); a release build
///    must also use `https`, because Android blocks plain HTTP in release builds.
///
/// No secrets belong in this file.
class ApiConfig {
  const ApiConfig({required this.baseUrl});

  /// What a debug build uses when no `API_BASE_URL` is given: the host machine as seen from
  /// the Android emulator. A physical phone must pass its own address (the host's LAN IP).
  static const String developmentDefaultBaseUrl = 'http://10.0.2.2:8000';

  static const String _explicitBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// The configuration for this build. Throws [ApiConfigException] when it cannot be
  /// determined safely (see the class comment); `main` shows that message on screen.
  static ApiConfig get fromEnvironment =>
      resolve(explicitBaseUrl: _explicitBaseUrl, isRelease: kReleaseMode);

  /// The decision behind [fromEnvironment], with its inputs as parameters so it can be tested.
  static ApiConfig resolve({
    required String explicitBaseUrl,
    required bool isRelease,
  }) {
    final explicit = explicitBaseUrl.trim();

    if (explicit.isEmpty) {
      if (isRelease) {
        throw const ApiConfigException(
          'This release build has no API address. Rebuild it with '
          '--dart-define=API_BASE_URL=https://your-api-host '
          '(the app never guesses a server for a release build).',
        );
      }
      return const ApiConfig(baseUrl: developmentDefaultBaseUrl);
    }

    final uri = Uri.tryParse(explicit);
    final usable =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (!usable) {
      throw ApiConfigException(
        'API_BASE_URL "$explicit" is not a valid address. Use a full address '
        'such as http://192.168.1.20:8000 or https://your-api-host.',
      );
    }
    if (isRelease && uri.scheme != 'https') {
      throw ApiConfigException(
        'API_BASE_URL "$explicit" is not https. Android blocks plain HTTP in '
        'release builds, so a release build must use an https address.',
      );
    }
    return ApiConfig(baseUrl: explicit);
  }

  final String baseUrl;

  /// Builds an absolute URI for an API path such as `/api/v1/health`.
  Uri uri(String path) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$base$normalizedPath');
  }
}
