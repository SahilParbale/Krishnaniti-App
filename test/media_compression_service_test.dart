import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nagarsevak_mobile/core/services/media_compression_service.dart';
import 'package:nagarsevak_mobile/core/services/media_storage_service.dart';

class _FakeMediaTransport implements MediaStorageTransport {
  @override
  final StorageProvider provider;

  String? lastTenantId;
  String? lastModule;
  String? lastBucket;
  CompressedMediaResult? lastMedia;

  _FakeMediaTransport(this.provider);

  @override
  Future<StoredMediaReference> uploadCompressed({
    required String tenantId,
    required String module,
    required String bucket,
    required CompressedMediaResult media,
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
  }) async {
    lastTenantId = tenantId;
    lastModule = module;
    lastBucket = bucket;
    lastMedia = media;
    return StoredMediaReference(
      storageKey: '$tenantId/$module/${media.fileName}',
      url: 'https://example.test/$tenantId/$module/${media.fileName}',
      provider: provider,
      compression: media,
    );
  }
}

Uint8List _makeTestImageBytes({
  required int width,
  required int height,
  bool withTransparency = false,
  bool encodeAsBmp = false,
}) {
  final image = img.Image(
    width: width,
    height: height,
    numChannels: withTransparency ? 4 : 3,
  );
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final r = (x * 255) ~/ width;
      final g = (y * 255) ~/ height;
      final b = ((x + y) * 127) ~/ (width + height);
      if (withTransparency) {
        final a = x < width ~/ 2 ? 0 : 255;
        image.setPixelRgba(x, y, r, g, b, a);
      } else {
        image.setPixelRgb(x, y, r, g, b);
      }
    }
  }
  if (encodeAsBmp) {
    return img.encodeBmp(image);
  }
  return img.encodePng(image);
}

void main() {
  group('MediaCompressionService', () {
    test('resizes large opaque images and converts to smaller JPEG', () async {
      final original = _makeTestImageBytes(
        width: 2400,
        height: 1800,
        encodeAsBmp: true,
      );
      final service = MediaCompressionService();

      final res = await service.compressBytes(
        bytes: original,
        fileName: 'site_photo.bmp',
      );

      expect(res.kind, MediaKind.image);
      expect(res.wasCompressed, isTrue);
      expect(res.fileName, 'site_photo.jpg');
      expect(res.mimeType, 'image/jpeg');
      expect(res.compressedSizeBytes, lessThan(res.originalSizeBytes));

      final decoded = img.decodeImage(res.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 1920);
      expect(decoded.height, 1440);
    });

    test('preserves PNG format when image has real transparency', () async {
      final original = _makeTestImageBytes(
        width: 1200,
        height: 1200,
        withTransparency: true,
      );
      final service = MediaCompressionService();

      final res = await service.compressBytes(
        bytes: original,
        fileName: 'party_logo.png',
        config: CompressionConfig.branding,
      );

      expect(res.kind, MediaKind.image);
      expect(res.fileName, 'party_logo.png');
      expect(res.mimeType, 'image/png');
      expect(res.compressedSizeBytes, lessThan(res.originalSizeBytes));

      final decoded = img.decodeImage(res.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 800);
      expect(decoded.height, 800);
    });

    test('compresses oversized PDF when rasterized result is smaller', () async {
      // Simulate a bloated 600 KB scanned PDF payload
      final bloatedPdf = Uint8List.fromList([
        ...utf8.encode('%PDF-1.4\n'),
        ...List<int>.filled(600 * 1024, 32),
      ]);

      final rgba = Uint8List(200 * 280 * 4);
      for (var i = 0; i < rgba.length; i += 4) {
        rgba[i] = 245;
        rgba[i + 1] = 245;
        rgba[i + 2] = 245;
        rgba[i + 3] = 255;
      }

      final service = MediaCompressionService(
        pdfRasterizer: (bytes, dpi) async* {
          yield RasterizedPdfPage(width: 200, height: 280, rgbaPixels: rgba);
        },
      );

      final res = await service.compressBytes(
        bytes: bloatedPdf,
        fileName: 'scanned_letter.pdf',
      );

      expect(res.kind, MediaKind.document);
      expect(res.wasCompressed, isTrue);
      expect(res.mimeType, 'application/pdf');
      expect(res.compressedSizeBytes, lessThan(bloatedPdf.length));
      expect(utf8.decode(res.bytes.sublist(0, 5)), '%PDF-');
    });

    test('keeps small PDF untouched below threshold', () async {
      final smallPdf = Uint8List.fromList(utf8.encode('%PDF-1.4\nsmall'));
      var rasterCalled = false;
      final service = MediaCompressionService(
        pdfRasterizer: (bytes, dpi) async* {
          rasterCalled = true;
        },
      );

      final res = await service.compressBytes(
        bytes: smallPdf,
        fileName: 'small.pdf',
      );

      expect(rasterCalled, isFalse);
      expect(res.wasCompressed, isFalse);
      expect(res.bytes, smallPdf);
    });

    test('compresses embedded images inside .docx OOXML document', () async {
      final embeddedBmp = _makeTestImageBytes(
        width: 1800,
        height: 1200,
        encodeAsBmp: true,
      );
      final archive = Archive()
        ..addFile(ArchiveFile('[Content_Types].xml', 12, utf8.encode('<Types/>')))
        ..addFile(
          ArchiveFile(
            'word/media/image1.bmp',
            embeddedBmp.length,
            embeddedBmp,
          ),
        );
      final originalDocx = ZipEncoder().encodeBytes(
        archive,
        level: DeflateLevel.none,
      );

      final service = MediaCompressionService();
      final res = await service.compressBytes(
        bytes: originalDocx,
        fileName: 'ward_report.docx',
      );

      expect(res.kind, MediaKind.document);
      expect(res.wasCompressed, isTrue);
      expect(res.compressedSizeBytes, lessThan(res.originalSizeBytes));

      // Output remains a valid readable ZIP/DOCX archive
      final decodedArchive = ZipDecoder().decodeBytes(res.bytes);
      expect(decodedArchive.files.any((f) => f.name == '[Content_Types].xml'), isTrue);
      expect(decodedArchive.files.any((f) => f.name == 'word/media/image1.bmp'), isTrue);
    });

    test('minifies JSON and optionally GZips text documents for R2', () async {
      const prettyJson = '{\n  "ward": "Ward 12",\n  "items": [1, 2, 3, 4, 5]\n}';
      final input = Uint8List.fromList(utf8.encode(prettyJson));
      final service = MediaCompressionService();

      final supabaseMode = await service.compressBytes(
        bytes: input,
        fileName: 'data.json',
        config: const CompressionConfig(enableGzipContentEncoding: false),
      );
      expect(supabaseMode.wasCompressed, isTrue);
      expect(supabaseMode.contentEncoding, isNull);
      expect(utf8.decode(supabaseMode.bytes), '{"ward":"Ward 12","items":[1,2,3,4,5]}');

      final repeatedText = Uint8List.fromList(
        utf8.encode(List.filled(200, 'Nagarsevak ward grievance log line\n').join()),
      );
      final r2Mode = await service.compressBytes(
        bytes: repeatedText,
        fileName: 'logs.txt',
        config: const CompressionConfig(enableGzipContentEncoding: true),
      );
      expect(r2Mode.wasCompressed, isTrue);
      expect(r2Mode.contentEncoding, 'gzip');
      expect(r2Mode.compressedSizeBytes, lessThan(repeatedText.length ~/ 5));
      final restored = const GZipDecoder().decodeBytes(r2Mode.bytes);
      expect(restored, repeatedText);
    });

    test('compresses video via compressor callback and falls back gracefully on error', () async {
      final rawVideo = Uint8List.fromList(List<int>.filled(4096, 7));
      final smallerMp4 = Uint8List.fromList(List<int>.filled(1024, 9));

      final serviceOk = MediaCompressionService(
        videoCompressor: (path) async => smallerMp4,
      );
      final okRes = await serviceOk.compressBytes(
        bytes: rawVideo,
        fileName: 'clip.mov',
        localPath: '/tmp/clip.mov',
      );
      expect(okRes.kind, MediaKind.video);
      expect(okRes.wasCompressed, isTrue);
      expect(okRes.fileName, 'clip.mp4');
      expect(okRes.mimeType, 'video/mp4');
      expect(okRes.compressedSizeBytes, 1024);

      final serviceFail = MediaCompressionService(
        videoCompressor: (path) async => throw Exception('Platform unsupported'),
      );
      final fallbackRes = await serviceFail.compressBytes(
        bytes: rawVideo,
        fileName: 'clip.mov',
        localPath: '/tmp/clip.mov',
      );
      expect(fallbackRes.wasCompressed, isFalse);
      expect(fallbackRes.bytes, rawVideo);
    });

    test('throws MediaCompressionException when file exceeds max limit', () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final service = MediaCompressionService();

      await expectLater(
        () => service.compressBytes(
          bytes: bytes,
          fileName: 'huge.jpg',
          config: const CompressionConfig(maxImageBytes: 3),
        ),
        throwsA(isA<MediaCompressionException>()),
      );
    });
  });

  group('MediaStorageService', () {
    test('compresses before delegating to active transport and sets gzip for R2', () async {
      final r2Transport = _FakeMediaTransport(StorageProvider.cloudflareR2);
      final storage = MediaStorageService(transport: r2Transport);

      final textBytes = Uint8List.fromList(
        utf8.encode(List.filled(100, 'Ward letter attachment text\n').join()),
      );

      final ref = await storage.uploadBytes(
        bytes: textBytes,
        fileName: 'notice.txt',
        module: 'letters',
        tenantId: 'tenant-123',
      );

      expect(ref.provider, StorageProvider.cloudflareR2);
      expect(ref.storageKey, 'tenant-123/letters/notice.txt');
      expect(r2Transport.lastTenantId, 'tenant-123');
      expect(r2Transport.lastModule, 'letters');
      expect(r2Transport.lastMedia?.contentEncoding, 'gzip');
      expect(r2Transport.lastMedia?.compressedSizeBytes, lessThan(textBytes.length));
    });
  });
}
