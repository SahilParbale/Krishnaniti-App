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
        assetId: 10,
        name: 'krishnaniti-desktop-windows-v1.0.6-setup.exe',
        sizeBytes: 25000000,
      ),
      AppUpdateAsset(
        assetId: 11,
        name: 'krishnaniti-desktop-windows-v1.0.6.zip',
        sizeBytes: 35000000,
      ),
      AppUpdateAsset(
        assetId: 12,
        name: 'krishnaniti-desktop-macos-v1.0.6.dmg',
        sizeBytes: 30000000,
      ),
      AppUpdateAsset(
        assetId: 13,
        name: 'krishnaniti-mobile-v1.0.6.apk',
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

  test('checkForUpdate calls authenticated Edge Function proxy and parses asset IDs', () async {
    String? capturedAuth;
    Map<String, dynamic>? capturedBody;

    final mockClient = MockClient((req) async {
      capturedAuth = req.headers['Authorization'];
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'tag_name': 'v1.0.6',
          'name': 'Krishnaniti v1.0.6 (Desktop + Mobile)',
          'body': '- Private repo proxy\n- Settings updater',
          'html_url': 'https://github.com/SahilParbale/Krishnaniti-App/releases/tag/v1.0.6',
          'published_at': '2027-01-01T12:00:00Z',
          'assets': [
            {
              'id': 987654,
              'name': 'krishnaniti-desktop-windows-v1.0.6-setup.exe',
              'size': 20971520,
            },
            {
              'id': 987655,
              'name': 'krishnaniti-desktop-macos-v1.0.6.dmg',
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
      accessTokenOverride: 'jwt-test-token',
    );

    expect(capturedAuth, 'Bearer jwt-test-token');
    expect(capturedBody?['action'], 'latest');
    expect(info.status, AppUpdateStatus.updateAvailable);
    expect(info.latestVersion, '1.0.6');
    expect(info.platformAsset?.assetId, 987654);
    expect(info.platformAsset?.name, 'krishnaniti-desktop-windows-v1.0.6-setup.exe');
    expect(info.platformAsset?.formattedSize, '20.0 MB');
  });

  test('resolveSignedDownloadUrl exchanges asset ID for short-lived CDN URL', () async {
    Map<String, dynamic>? capturedBody;

    final mockClient = MockClient((req) async {
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'download_url': 'https://objects.githubusercontent.com/signed-temp-url',
          'expires_in_hint': 300,
        }),
        200,
      );
    });

    final url = await AppUpdateService.instance.resolveSignedDownloadUrl(
      const AppUpdateAsset(
        assetId: 987654,
        name: 'krishnaniti-desktop-windows-v1.0.6-setup.exe',
        sizeBytes: 20971520,
      ),
      client: mockClient,
      accessTokenOverride: 'jwt-test-token',
    );

    expect(capturedBody?['action'], 'download_url');
    expect(capturedBody?['asset_id'], 987654);
    expect(url, 'https://objects.githubusercontent.com/signed-temp-url');
  });

  test('checkForUpdate fails softly when Edge Function is unconfigured or offline', () async {
    final mockClient = MockClient(
      (req) async => http.Response(
        jsonEncode({'error': 'Update server is not configured yet.'}),
        503,
      ),
    );

    final info = await AppUpdateService.instance.checkForUpdate(
      client: mockClient,
      currentVersionOverride: '1.0.5',
      accessTokenOverride: 'jwt-test-token',
    );

    expect(info.status, AppUpdateStatus.error);
    expect(info.hasUpdate, isFalse);
    expect(info.errorMessage, 'Update server is not configured yet.');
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
