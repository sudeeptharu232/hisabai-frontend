import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/core/config/api_config.dart';
import 'package:hisabai/core/config/config_error_app.dart';

void main() {
  group('ApiConfig.resolve (F0.4)', () {
    test(
      'a debug build with no address uses the emulator host, never a hosted server',
      () {
        final config = ApiConfig.resolve(explicitBaseUrl: '', isRelease: false);

        expect(config.baseUrl, 'http://10.0.2.2:8000');
        expect(config.baseUrl, ApiConfig.developmentDefaultBaseUrl);
        expect(config.baseUrl, isNot(contains('onrender')));
      },
    );

    test('blank (whitespace only) counts as no address', () {
      final config = ApiConfig.resolve(
        explicitBaseUrl: '   ',
        isRelease: false,
      );

      expect(config.baseUrl, 'http://10.0.2.2:8000');
    });

    test(
      'an explicit LAN address is used as given, so a physical phone can connect',
      () {
        final config = ApiConfig.resolve(
          explicitBaseUrl: 'http://192.168.1.20:8000',
          isRelease: false,
        );

        expect(config.baseUrl, 'http://192.168.1.20:8000');
        expect(
          config.uri('/api/v1/health').toString(),
          'http://192.168.1.20:8000/api/v1/health',
        );
      },
    );

    test('an explicit https address is used in a release build', () {
      final config = ApiConfig.resolve(
        explicitBaseUrl: 'https://api.example.com',
        isRelease: true,
      );

      expect(config.baseUrl, 'https://api.example.com');
    });

    test(
      'a release build with no address refuses to start, and says how to fix it',
      () {
        expect(
          () => ApiConfig.resolve(explicitBaseUrl: '', isRelease: true),
          throwsA(
            isA<ApiConfigException>().having(
              (e) => e.message,
              'message',
              allOf(contains('API_BASE_URL'), contains('release')),
            ),
          ),
        );
      },
    );

    test('a release build refuses a plain http address', () {
      expect(
        () => ApiConfig.resolve(
          explicitBaseUrl: 'http://192.168.1.20:8000',
          isRelease: true,
        ),
        throwsA(
          isA<ApiConfigException>().having(
            (e) => e.message,
            'message',
            contains('https'),
          ),
        ),
      );
    });

    test('an address that is not a web address is refused in any build', () {
      for (final bad in [
        'not a url',
        'ftp://host',
        '192.168.1.20:8000',
        'http://',
      ]) {
        expect(
          () => ApiConfig.resolve(explicitBaseUrl: bad, isRelease: false),
          throwsA(isA<ApiConfigException>()),
          reason: bad,
        );
      }
    });

    test(
      'this test run is not a release build and passes no address, so the default applies',
      () {
        // `flutter test` passes no --dart-define, so nothing here can reach a hosted server.
        expect(ApiConfig.fromEnvironment.baseUrl, isNot(contains('onrender')));
      },
    );
  });

  group('ConfigErrorApp', () {
    testWidgets('shows the message on screen instead of the app', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ConfigErrorApp(message: 'Rebuild with API_BASE_URL.'),
      );

      expect(find.text('HisabAI is not configured'), findsOneWidget);
      expect(find.byKey(const Key('config-error-message')), findsOneWidget);
      expect(find.text('Rebuild with API_BASE_URL.'), findsOneWidget);
    });
  });
}
