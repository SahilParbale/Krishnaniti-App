import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nagarsevak_mobile/core/localization/app_translations.dart';
import 'package:nagarsevak_mobile/core/services/psd_export_service.dart';
import 'package:nagarsevak_mobile/core/services/psd_parser_service.dart';
import 'package:nagarsevak_mobile/data/models/psd_layer_model.dart';
import 'package:nagarsevak_mobile/data/models/tenant_model.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/settings/desktop_ward_setup_section.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/psd_editor_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/psd_editor/psd_editor_screen.dart';

class _FixedLanguageNotifier extends AppLanguageNotifier {
  final String lang;
  _FixedLanguageNotifier(this.lang);

  @override
  String build() => lang;
}

class _FixedTenantNotifier extends TenantNotifier {
  final String tenantId;
  _FixedTenantNotifier(this.tenantId);

  @override
  TenantState build() => TenantState(
        tenant: TenantModel(
          id: tenantId,
          name: 'Test Tenant',
          subdomain: tenantId,
        ),
        isLoading: false,
        featureAccessReady: true,
      );
}

/// Builds a minimal valid uncompressed 2x2 RGBA `.psd` binary (version 1, 8-bit)
/// matching Adobe's PSD file specification (`8BPS` header -> merged image data).
Uint8List _buildMinimalPsdBytes({int width = 2, int height = 2}) {
  final out = BytesBuilder();

  void writeUint16(int v) =>
      out.add([(v >> 8) & 0xFF, v & 0xFF]);
  void writeUint32(int v) =>
      out.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);

  // File Header Section (26 bytes)
  out.add([0x38, 0x42, 0x50, 0x53]); // '8BPS'
  writeUint16(1); // Version 1 (PSD)
  out.add(List.filled(6, 0)); // Reserved
  writeUint16(4); // Channels: RGBA
  writeUint32(height);
  writeUint32(width);
  writeUint16(8); // Depth: 8 bits per channel
  writeUint16(3); // Color mode: RGB

  // Color Mode Data Section (0 length)
  writeUint32(0);

  // Image Resources Section (0 length)
  writeUint32(0);

  // Layer and Mask Information Section:
  // outer length = 8 bytes (layerInfoLen = 0 + globalLayerMaskInfoLen = 0)
  writeUint32(8);
  writeUint32(0);
  writeUint32(0);

  // Image Data Section: compression = 0 (Raw), then planar RGBA bytes
  writeUint16(0);
  final pixelCount = width * height;
  for (int ch = 0; ch < 4; ch++) {
    out.add(List.filled(pixelCount, ch == 3 ? 255 : 180));
  }

  return out.toBytes();
}

void main() {
  group('PsdParserService', () {
    test('parses valid .psd binary and extracts canvas dimensions and layer',
        () async {
      final psdBytes = _buildMinimalPsdBytes(width: 4, height: 3);
      final parsed = await PsdParserService.parseBytes(
        psdBytes,
        fileName: 'festival_banner.psd',
      );

      expect(parsed.metadata.width, 4);
      expect(parsed.metadata.height, 3);
      expect(parsed.metadata.fileName, 'festival_banner.psd');
      expect(parsed.layers, isNotEmpty);
      expect(parsed.layers.first.imageBytes, isNotNull);
    });

    test('parses raster .png image into editable single-layer document',
        () async {
      final sample = img.Image(width: 32, height: 24);
      img.fill(sample, color: img.ColorRgb8(2, 132, 199));
      final pngBytes = Uint8List.fromList(img.encodePng(sample));

      final parsed = await PsdParserService.parseBytes(
        pngBytes,
        fileName: 'poster.png',
      );

      expect(parsed.metadata.width, 32);
      expect(parsed.metadata.height, 24);
      expect(parsed.layers.length, 1);
      expect(parsed.layers.first.name, 'poster.png');
    });
  });

  group('PsdExportService', () {
    test('builds valid single-page PDF and packs multiple PDFs into ZIP',
        () async {
      final sample = img.Image(width: 20, height: 20);
      img.fill(sample, color: img.ColorRgb8(15, 23, 42));
      final pngBytes = Uint8List.fromList(img.encodePng(sample));

      final pdf1 = await PsdExportService.buildPdfFromPng(
        pngBytes,
        width: 800,
        height: 600,
      );
      final pdf2 = await PsdExportService.buildPdfFromPng(
        pngBytes,
        width: 800,
        height: 600,
      );

      expect(String.fromCharCodes(pdf1.take(4)), '%PDF');
      expect(String.fromCharCodes(pdf2.take(4)), '%PDF');

      final zipBytes = PsdExportService.buildZipArchive([
        (fileName: 'banner_1.pdf', bytes: pdf1),
        (fileName: 'banner_2.pdf', bytes: pdf2),
      ]);

      final decodedZip = ZipDecoder().decodeBytes(zipBytes);
      expect(decodedZip.files.map((f) => f.name).toList(), [
        'banner_1.pdf',
        'banner_2.pdf',
      ]);
      expect(decodedZip.findFile('banner_1.pdf')?.size, pdf1.length);
      expect(decodedZip.findFile('banner_2.pdf')?.size, pdf2.length);
    });
  });

  group('PsdEditorNotifier state management', () {
    test('supports createBlankCanvas, text/duplicate/visibility/undo/redo/strokes',
        () {
      final container = ProviderContainer(
        overrides: [
          tenantProvider.overrideWith(() => _FixedTenantNotifier('test_tenant')),
          currentUserProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(psdEditorProvider.notifier);
      expect(container.read(psdEditorProvider).tenantId, 'test_tenant');
      notifier.createBlankCanvas(width: 1080, height: 1080);

      var state = container.read(psdEditorProvider);
      expect(state.document?.width, 1080);
      expect(state.layers.length, 1);

      notifier.addTextLayer(initialText: 'Ward 12 Rally');
      state = container.read(psdEditorProvider);
      expect(state.layers.length, 2);
      expect(state.layers.first.effectiveText, 'Ward 12 Rally');
      expect(state.canUndo, isTrue);

      final addedId = state.layers.first.uniqueId;
      notifier.duplicateLayer(addedId);
      state = container.read(psdEditorProvider);
      expect(state.layers.length, 3);

      notifier.toggleLayerVisibility(0);
      state = container.read(psdEditorProvider);
      expect(state.layers.first.hidden, isTrue);

      notifier.undo();
      state = container.read(psdEditorProvider);
      expect(state.layers.first.hidden, isFalse);

      notifier.redo();
      state = container.read(psdEditorProvider);
      expect(state.layers.first.hidden, isTrue);

      notifier.setActiveTool(PsdToolType.brush);
      notifier.startStroke(addedId, const Offset(10, 10));
      notifier.appendStrokePoint(addedId, const Offset(30, 40));
      state = container.read(psdEditorProvider);
      final target = state.layers.firstWhere((l) => l.uniqueId == addedId);
      expect(target.strokes.length, 1);
      expect(target.strokes.first.points.length, 2);
    });
  });

  group('Multi-tenant isolation & non-overwrite constraints', () {
    test(
        'isolates layer workspaces per tenant and never overwrites client images',
        () async {
      final tempRoot = await Directory.systemTemp.createTemp('psd_tenant_test_');
      addTearDown(() async {
        if (tempRoot.existsSync()) {
          await tempRoot.delete(recursive: true);
        }
      });

      final sampleA = img.Image(width: 16, height: 16);
      img.fill(sampleA, color: img.ColorRgb8(2, 132, 199));
      final pngA = Uint8List.fromList(img.encodePng(sampleA));

      final sampleB = img.Image(width: 24, height: 24);
      img.fill(sampleB, color: img.ColorRgb8(220, 38, 38));
      final pngB = Uint8List.fromList(img.encodePng(sampleB));

      // Same filename uploaded by two different clients + twice inside Client A
      final assetA1 = PsdParserService.generateImmutableAssetId(
        'leader.png',
        tenantId: 'tenant_alpha',
      );
      final assetA2 = PsdParserService.generateImmutableAssetId(
        'leader.png',
        tenantId: 'tenant_alpha',
      );
      final assetB1 = PsdParserService.generateImmutableAssetId(
        'leader.png',
        tenantId: '../tenant beta!',
      );

      expect(assetA1, isNot(equals(assetA2)));
      expect(assetA1, isNot(equals(assetB1)));
      expect(PsdParserService.sanitizeTenantKey('../tenant beta!'), '___tenant_beta_');

      // Save distinct layers for Tenant Alpha
      await PsdParserService.saveTenantWorkspace(
        'tenant_alpha',
        baseDirOverride: tempRoot,
        document: const PsdDocumentMetadata(
          tenantId: 'tenant_alpha',
          width: 1080,
          height: 1080,
          fileName: 'alpha.psd',
        ),
        layers: [
          PsdLayerModel(
            uniqueId: 'alpha-text',
            name: 'Alpha Headline',
            width: 500,
            height: 80,
            editableText: 'Alpha Corporator Banner',
          ),
          PsdLayerModel(
            uniqueId: 'alpha-photo',
            name: 'leader.png',
            imageBytes: pngA,
            assetId: assetA1,
            width: 16,
            height: 16,
          ),
        ],
      );

      // Save distinct layers for Tenant Beta (same filename 'leader.png')
      await PsdParserService.saveTenantWorkspace(
        'tenant_beta',
        baseDirOverride: tempRoot,
        document: const PsdDocumentMetadata(
          tenantId: 'tenant_beta',
          width: 1920,
          height: 1080,
          fileName: 'beta.psd',
        ),
        layers: [
          PsdLayerModel(
            uniqueId: 'beta-photo',
            name: 'leader.png',
            imageBytes: pngB,
            assetId: assetB1,
            width: 24,
            height: 24,
          ),
        ],
      );

      final restoredAlpha = await PsdParserService.loadTenantWorkspace(
        'tenant_alpha',
        baseDirOverride: tempRoot,
      );
      final restoredBeta = await PsdParserService.loadTenantWorkspace(
        'tenant_beta',
        baseDirOverride: tempRoot,
      );

      expect(restoredAlpha, isNotNull);
      expect(restoredBeta, isNotNull);
      expect(restoredAlpha!.document.fileName, 'alpha.psd');
      expect(restoredAlpha.layers.length, 2);
      expect(restoredAlpha.layers.first.effectiveText, 'Alpha Corporator Banner');
      expect(restoredAlpha.layers.last.imageBytes, equals(pngA));

      expect(restoredBeta!.document.fileName, 'beta.psd');
      expect(restoredBeta.layers.length, 1);
      expect(restoredBeta.layers.first.imageBytes, equals(pngB));

      // Clearing Tenant Beta does not affect Tenant Alpha
      await PsdParserService.clearTenantWorkspace(
        'tenant_beta',
        baseDirOverride: tempRoot,
      );
      expect(
        await PsdParserService.loadTenantWorkspace(
          'tenant_beta',
          baseDirOverride: tempRoot,
        ),
        isNull,
      );
      expect(
        await PsdParserService.loadTenantWorkspace(
          'tenant_alpha',
          baseDirOverride: tempRoot,
        ),
        isNotNull,
      );

      // Client-scoped export names include tenant prefix & preserve timestamped identity
      final expA = PsdExportService.buildScopedExportName(
        base: 'banner',
        extension: 'png',
        tenantId: 'tenant_alpha',
        docName: 'rally poster.psd',
      );
      final expB = PsdExportService.buildScopedExportName(
        base: 'banner',
        extension: 'png',
        tenantId: 'tenant_beta',
        docName: 'rally poster.psd',
      );
      expect(expA, startsWith('banner_tenant_alpha_rally_poster_'));
      expect(expB, startsWith('banner_tenant_beta_rally_poster_'));

      // File constraints: reject 0-byte upload cleanly
      await expectLater(
        () => PsdParserService.parseBytes(
          Uint8List(0),
          fileName: 'empty.psd',
          tenantId: 'tenant_alpha',
        ),
        throwsFormatException,
      );
    });
  });

  group('PsdEditorScreen widget integration', () {
    testWidgets(
        'renders upload view, creates blank canvas, opens Bulk Generate modal',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PsdEditorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Upload a PSD or Image'), findsOneWidget);
      await tester.tap(find.text('Start Blank'));
      await tester.pumpAndSettle();

      expect(find.text('LAYERS'), findsOneWidget);
      expect(find.text('PROPERTIES') , findsNothing);
      expect(find.text('LAYER PROPERTIES'), findsOneWidget);
      expect(find.text('Bulk Generate'), findsOneWidget);

      await tester.tap(find.text('Bulk Generate'));
      await tester.pumpAndSettle();

      expect(find.text('Bulk Banner Generation'), findsOneWidget);
      expect(find.text('1. Select Target Layers:'), findsOneWidget);

      await tester.tap(find.text('Headline Text').last);
      await tester.pumpAndSettle();

      expect(find.text('Banner 1'), findsOneWidget);
      expect(find.text('Add Another Job'), findsOneWidget);
    });

    testWidgets(
        'renders Marathi & Hindi translations in PSD Editor and Complete Profile settings',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      expect(AppTranslations.getNavTitle('psd_editor', 'en'), 'PSD & Banner Editor');
      expect(AppTranslations.getNavTitle('psd_editor', 'mr'), 'PSD व बॅनर एडिटर');
      expect(AppTranslations.getNavTitle('psd_editor', 'hi'), 'PSD एवं बैनर एडिटर');

      // Marathi PSD Editor
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('mr-scope'),
          overrides: [
            appLanguageProvider.overrideWith(() => _FixedLanguageNotifier('mr')),
          ],
          child: const MaterialApp(
            home: PsdEditorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('PSD व बॅनर एडिटर'), findsOneWidget);
      expect(find.text('PSD किंवा इमेज अपलोड करा'), findsOneWidget);
      expect(find.text('बल्क निर्मिती'), findsOneWidget);

      // Hindi Complete Profile (Ward Setup inside Settings)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('hi-scope'),
          overrides: [
            appLanguageProvider.overrideWith(() => _FixedLanguageNotifier('hi')),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DesktopWardSetupSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('शिकायतें और अनुरोध — शिकायत प्रकार'), findsOneWidget);
      expect(find.text('वार्ड नंबर'), findsOneWidget);
      expect(find.text('पत्र व्यवहार — पत्र प्रकार'), findsOneWidget);
    });

    testWidgets(
        'renders cleanly on Mobile viewport (390x844) with compact toolbar and bottom sheet pills',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          key: ValueKey('mobile-390-scope'),
          child: MaterialApp(
            home: PsdEditorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open PSD'), findsOneWidget);
      expect(find.text('Properties'), findsOneWidget);
      expect(find.text('Layers (0)'), findsOneWidget);

      await tester.tap(find.text('Start Blank'));
      await tester.pumpAndSettle();

      expect(find.text('Layers (1)'), findsOneWidget);
      await tester.tap(find.text('Layers (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Headline Text'), findsOneWidget);
    });
  });
}
