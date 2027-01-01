import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nagarsevak_mobile/core/services/app_update_service.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_update_card.dart';

void main() {
  test('AppUpdateService.compareSemver compares versions accurately', () {
    expect(AppUpdateService.compareSemver('1.0.4', '1.0.5'), lessThan(0));
    expect(AppUpdateService.compareSemver('v1.0.5', '1.0.5+12'), 0);
    expect(AppUpdateService.compareSemver('1.1.0', '1.0.9'), greaterThan(0));
    expect(AppUpdateService.compareSemver('1.0.5-beta.1', '1.0.5'), lessThan(0));
    expect(AppUpdateService.compareSemver('2.0.0', '1.9.9'), greaterThan(0));
  });

  test('AppUpdateService.pickPlatformAsset chooses exact installer per platform', () {
    const assets = [
      AppUpdateAsset(
        name: 'krishnaniti-desktop-windows-v1.0.6-setup.exe',
        downloadUrl: 'https://example.com/win.exe',
        sizeBytes: 25000000,
      ),
      AppUpdateAsset(
        name: 'krishnaniti-desktop-windows-v1.0.6.zip',
        downloadUrl: 'https://example.com/win.zip',
        sizeBytes: 35000000,
      ),
      AppUpdateAsset(
        name: 'krishnaniti-desktop-macos-v1.0.6.dmg',
        downloadUrl: 'https://example.com/mac.dmg',
        sizeBytes: 30000000,
      ),
      AppUpdateAsset(
        name: 'krishnaniti-mobile-v1.0.6.apk',
        downloadUrl: 'https://example.com/app.apk',
        sizeBytes: 40000000,
      ),
    ];

    expect(
      AppUpdateService.pickPlatformAsset(assets, platformOverride: 'windows')?.name,
      'krishnaniti-desktop-windows-v1.0.6-setup.exe',
    );
    expect(
      AppUpdateService.pickPlatformAsset(assets, platformOverride: 'macos')?.name,
      'krishnaniti-desktop-macos-v1.0.6.dmg',
    );
    expect(
      AppUpdateService.pickPlatformAsset(assets, platformOverride: 'android')?.name,
      'krishnaniti-mobile-v1.0.6.apk',
    );
    expect(
      AppUpdateService.pickPlatformAsset(assets, platformOverride: 'web'),
      isNull,
    );
  });

  test('checkForUpdate parses GitHub latest release and detects newer version', () async {
    final mockClient = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'tag_name': 'v1.0.6',
          'name': 'Krishnaniti v1.0.6 (Desktop + Mobile)',
          'body': '- Realtime sync fixes\n- Settings updater',
          'html_url': 'https://github.com/SahilParbale/Krishnaniti-App/releases/tag/v1.0.6',
          'published_at': '2027-01-01T12:00:00Z',
          'assets': [
            {
              'name': 'krishnaniti-desktop-windows-v1.0.6-setup.exe',
              'browser_download_url': 'https://example.com/setup.exe',
              'size': 20971520,
            },
            {
              'name': 'krishnaniti-desktop-macos-v1.0.6.dmg',
              'browser_download_url': 'https://example.com/app.dmg',
              'size': 26214400,
            },
          ],
        }),
        200,
      );
    });

    final info = await AppUpdateService.instance.checkForUpdate(
      client: mockClient,
      currentVersionOverride: '1.0.5',
      platformOverride: 'windows',
    );

    expect(info.status, AppUpdateStatus.updateAvailable);
    expect(info.latestVersion, '1.0.6');
    expect(info.platformAsset?.name, 'krishnaniti-desktop-windows-v1.0.6-setup.exe');
    expect(info.platformAsset?.formattedSize, '20.0 MB');
  });

  test('checkForUpdate fails softly on network error without throwing', () async {
    final mockClient = MockClient((req) async => http.Response('rate limited', 403));

    final info = await AppUpdateService.instance.checkForUpdate(
      client: mockClient,
      currentVersionOverride: '1.0.5',
    );

    expect(info.status, AppUpdateStatus.error);
    expect(info.hasUpdate, isFalse);
    expect(info.errorMessage, isNotEmpty);
  });

  testWidgets('AppUpdateCard renders version, check button, and releases button', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppUpdateCard(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('App Updates'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(find.text('Releases'), findsOneWidget);
    expect(find.textContaining('v1.0.5'), findsWidgets);
  });
}

