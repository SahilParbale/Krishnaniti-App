import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/services/tenant_branding_helper.dart';
import 'package:nagarsevak_mobile/data/models/tenant_model.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_storage_image.dart';
import 'package:nagarsevak_mobile/presentation/widgets/tenant_branding_images_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TenantModel profile & party image config', () {
    test('reads profile_image_url and party_logo_url from config', () {
      final tenant = TenantModel.fromJson({
        'id': 'tenant-1',
        'name': 'Shivaji Nagar Office',
        'subdomain': 'shivajinagar',
        'config': {
          'profile_image_url': 'tenant-1/files/profile/tenant-1_profile_1700000000.jpg',
          'party_logo_url': 'tenant-1/files/profile/tenant-1_party_1700000001.png',
        },
      });

      expect(
        tenant.profileImageUrl,
        'tenant-1/files/profile/tenant-1_profile_1700000000.jpg',
      );
      expect(
        tenant.partyLogoUrl,
        'tenant-1/files/profile/tenant-1_party_1700000001.png',
      );
    });

    test('returns null or empty safely when images are absent or cleared', () {
      const empty = TenantModel(
        id: 't-empty',
        name: 'Office',
        subdomain: 'office',
        config: {},
      );
      expect(empty.profileImageUrl, isNull);
      expect(empty.partyLogoUrl, isNull);

      const cleared = TenantModel(
        id: 't-cleared',
        name: 'Office',
        subdomain: 'office',
        config: {
          'profile_image_url': '',
          'party_logo_url': '',
        },
      );
      expect(cleared.profileImageUrl, '');
      expect(cleared.partyLogoUrl, '');
    });
  });

  group('TenantBrandingHelper metadata inference', () {
    test('infers image extension and MIME type accurately', () {
      expect(TenantBrandingHelper.inferExtension('portrait.JPG'), 'jpg');
      expect(TenantBrandingHelper.inferMimeType('portrait.JPG'), 'image/jpeg');

      expect(
        TenantBrandingHelper.inferExtension('emblem.webp?token=abc'),
        'webp',
      );
      expect(
        TenantBrandingHelper.inferMimeType('emblem.webp?token=abc'),
        'image/webp',
      );

      expect(TenantBrandingHelper.inferExtension('logo.png'), 'png');
      expect(TenantBrandingHelper.inferMimeType('logo.png'), 'image/png');

      expect(TenantBrandingHelper.inferExtension('noext'), 'png');
      expect(TenantBrandingHelper.inferMimeType('noext'), 'image/png');
    });
  });

  group('AppStorageImage widget', () {
    testWidgets('renders fallback when pathOrUrl is null or empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppStorageImage(
              pathOrUrl: '',
              width: 64,
              height: 64,
              isCircle: true,
              fallback: Icon(Icons.person_outline, key: Key('fallback-icon')),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('fallback-icon')), findsOneWidget);
    });

    testWidgets('renders valid data URI via Image.memory', (tester) async {
      // Minimal valid 1x1 transparent PNG
      const base64Png =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
      final uri = 'data:image/png;base64,${base64Encode(base64Decode(base64Png))}';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppStorageImage(
              pathOrUrl: uri,
              width: 48,
              height: 48,
              isCircle: true,
              fallback: const Icon(Icons.person, key: Key('data-fallback')),
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.byKey(const Key('data-fallback')), findsNothing);
      AppStorageImage.invalidateCache();
    });
  });

  group('TenantBrandingImagesCard widget', () {
    testWidgets('renders side-by-side on desktop and stacked cleanly on mobile', (
      tester,
    ) async {
      const base64Png =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
      final dataUri =
          'data:image/png;base64,${base64Encode(base64Decode(base64Png))}';

      Widget buildSubject(double width) {
        return ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: width,
                  child: TenantBrandingImagesCard(
                    lang: 'en',
                    tenantId: 'tenant-1',
                    profileImageUrl: dataUri,
                    partyLogoUrl: '',
                    rawConfig: const {},
                    onChanged: ({
                      required profileImageUrl,
                      required partyLogoUrl,
                      required updatedConfig,
                    }) {},
                  ),
                ),
              ),
            ),
          ),
        );
      }

      // Desktop wide width
      tester.view.physicalSize = const Size(1100, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(buildSubject(1000));
      await tester.pump();

      expect(find.text('Images (Profile Photo & Party Logo)'), findsOneWidget);
      expect(find.text('Profile Photo'), findsOneWidget);
      expect(find.text('Party Logo'), findsOneWidget);
      expect(find.text('Set'), findsOneWidget);
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('Upload'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('URL'), findsNothing);

      // Compact mobile width (360px)
      tester.view.physicalSize = const Size(360, 720);
      await tester.pumpWidget(buildSubject(336));
      await tester.pump();

      expect(find.text('Images (Profile Photo & Party Logo)'), findsOneWidget);
      expect(find.text('Profile Photo'), findsOneWidget);
      expect(find.text('Party Logo'), findsOneWidget);
    });
  });
}

