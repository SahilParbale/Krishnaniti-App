import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:mime/mime.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:video_compress/video_compress.dart';

/// Broad media category used for compression strategy & upload limits.
enum MediaKind {
  image,
  video,
  document,
  other,
}

/// Thrown when an attachment violates pre-upload size constraints.
class MediaCompressionException implements Exception {
  final String message;
  const MediaCompressionException(this.message);

  @override
  String toString() => 'MediaCompressionException: $message';
}

/// Configurable thresholds and quality targets for Phase 1 compression.
class CompressionConfig {
  /// Maximum width or height (px) for general attachments (complaints, letters, gallery).
  final int maxImageDimension;

  /// JPEG quality (1-100) for photo/scan re-encoding.
  final int imageQuality;

  /// Only rasterize & recompress PDFs larger than this threshold (bytes).
  final int pdfCompressionThresholdBytes;

  /// Target DPI when recompressing oversized scanned PDFs.
  final double pdfTargetDpi;

  /// JPEG quality (1-100) for PDF page images.
  final int pdfPageJpegQuality;

  /// Max dimension for images embedded inside .docx / .xlsx / .pptx files.
  final int officeEmbeddedImageMaxDim;

  /// Whether compressible text/legacy documents should be GZip-encoded with
  /// `contentEncoding: 'gzip'` (enabled for Phase 2 Cloudflare R2 uploads;
  /// keep false for direct Supabase Storage links without Content-Encoding).
  final bool enableGzipContentEncoding;

  /// Hard pre-compression limits to prevent OOM on mobile/web devices.
  final int maxImageBytes;
  final int maxVideoBytes;
  final int maxDocumentBytes;

  const CompressionConfig({
    this.maxImageDimension = 1920,
    this.imageQuality = 85,
    this.pdfCompressionThresholdBytes = 512 * 1024,
    this.pdfTargetDpi = 150.0,
    this.pdfPageJpegQuality = 80,
    this.officeEmbeddedImageMaxDim = 1600,
    this.enableGzipContentEncoding = false,
    this.maxImageBytes = 25 * 1024 * 1024,
    this.maxVideoBytes = 150 * 1024 * 1024,
    this.maxDocumentBytes = 35 * 1024 * 1024,
  });

  /// Preset for small branding assets like profile avatars and party logos.
  static const CompressionConfig branding = CompressionConfig(
    maxImageDimension: 800,
    imageQuality: 88,
  );
}

/// Output of compressing an attachment prior to upload.
class CompressedMediaResult {
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final MediaKind kind;
  final int originalSizeBytes;
  final int compressedSizeBytes;
  final String? contentEncoding;
  final bool wasCompressed;

  const CompressedMediaResult({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    required this.kind,
    required this.originalSizeBytes,
    required this.compressedSizeBytes,
    this.contentEncoding,
    required this.wasCompressed,
  });

  int get savedBytes =>
      originalSizeBytes > compressedSizeBytes ? originalSizeBytes - compressedSizeBytes : 0;

  double get savingsPercent =>
      originalSizeBytes == 0 ? 0.0 : (savedBytes / originalSizeBytes) * 100.0;
}

/// Lightweight PDF rasterized page representation (decoupled for unit testing).
class RasterizedPdfPage {
  final int width;
  final int height;
  final Uint8List rgbaPixels;

  const RasterizedPdfPage({
    required this.width,
    required this.height,
    required this.rgbaPixels,
  });
}

typedef PdfRasterizerFn = Stream<RasterizedPdfPage> Function(
  Uint8List pdfBytes,
  double dpi,
);

typedef VideoCompressorFn = Future<Uint8List?> Function(String localPath);

/// Phase 1 client-side compression pipeline for images, videos, and documents.
///
/// Compresses every attachment on-device before upload while keeping container
/// formats valid (JPEG/PNG for images, MP4 for videos, valid PDF/OOXML/text
/// for documents) and never replacing a file with a larger output.
class MediaCompressionService {
  MediaCompressionService({
    PdfRasterizerFn? pdfRasterizer,
    VideoCompressorFn? videoCompressor,
  })  : _pdfRasterizer = pdfRasterizer ?? _defaultPdfRasterizer,
        _videoCompressor = videoCompressor ?? _defaultVideoCompressor;

  static final MediaCompressionService instance = MediaCompressionService();

  final PdfRasterizerFn _pdfRasterizer;
  final VideoCompressorFn _videoCompressor;

  static const Set<String> _imageExts = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'tga',
    'tif',
    'tiff',
    'gif',
    'ico',
    'heic',
    'heif',
  };

  static const Set<String> _videoExts = {
    'mp4',
    'mov',
    'm4v',
    'avi',
    'mkv',
    'webm',
    '3gp',
  };

  static const Set<String> _ooxmlExts = {'docx', 'xlsx', 'pptx'};

  static const Set<String> _textDocExts = {
    'txt',
    'csv',
    'json',
    'xml',
    'svg',
    'md',
    'log',
  };

  static const Set<String> _otherDocExts = {
    'pdf',
    'doc',
    'xls',
    'ppt',
    'rtf',
    'odt',
    'ods',
    'odp',
  };

  static String _extensionOf(String fileName) {
    final clean = fileName.split('?').first.trim().toLowerCase();
    final dot = clean.lastIndexOf('.');
    if (dot == -1 || dot == clean.length - 1) return '';
    return clean.substring(dot + 1);
  }

  static String _replaceExtension(String fileName, String newExt) {
    final dot = fileName.lastIndexOf('.');
    if (dot == -1) return '$fileName.$newExt';
    return '${fileName.substring(0, dot)}.$newExt';
  }

  /// Classifies a filename into image, video, document, or other.
  static MediaKind classifyFile(String fileName) {
    final ext = _extensionOf(fileName);
    if (_imageExts.contains(ext)) return MediaKind.image;
    if (_videoExts.contains(ext)) return MediaKind.video;
    if (_ooxmlExts.contains(ext) ||
        _textDocExts.contains(ext) ||
        _otherDocExts.contains(ext)) {
      return MediaKind.document;
    }
    final detected = lookupMimeType(fileName) ?? '';
    if (detected.startsWith('image/')) return MediaKind.image;
    if (detected.startsWith('video/')) return MediaKind.video;
    if (detected.startsWith('text/') || detected.contains('pdf') || detected.contains('document')) {
      return MediaKind.document;
    }
    return MediaKind.other;
  }

  /// Compresses an [XFile] (cross-platform: works on Mobile, Desktop, and Web).
  Future<CompressedMediaResult> compressXFile(
    XFile xFile, {
    CompressionConfig config = const CompressionConfig(),
  }) async {
    final bytes = await xFile.readAsBytes();
    final name = xFile.name.isNotEmpty
        ? xFile.name
        : (xFile.path.split(RegExp(r'[/\\]')).last);
    return compressBytes(
      bytes: bytes,
      fileName: name,
      localPath: kIsWeb ? null : xFile.path,
      config: config,
    );
  }

  /// Compresses a local [File] by path.
  Future<CompressedMediaResult> compressFile(
    File file, {
    String? fileName,
    CompressionConfig config = const CompressionConfig(),
  }) async {
    final bytes = await file.readAsBytes();
    final name = fileName ?? file.path.split(RegExp(r'[/\\]')).last;
    return compressBytes(
      bytes: bytes,
      fileName: name,
      localPath: file.path,
      config: config,
    );
  }

  /// Compresses raw [bytes] according to the detected media type.
  Future<CompressedMediaResult> compressBytes({
    required Uint8List bytes,
    required String fileName,
    String? localPath,
    CompressionConfig config = const CompressionConfig(),
  }) async {
    if (bytes.isEmpty) {
      throw const MediaCompressionException('Cannot compress an empty file.');
    }

    final kind = classifyFile(fileName);
    _assertWithinMaxLimit(kind, bytes.length, config);

    switch (kind) {
      case MediaKind.image:
        return _compressImage(bytes: bytes, fileName: fileName, config: config);
      case MediaKind.video:
        return _compressVideo(
          bytes: bytes,
          fileName: fileName,
          localPath: localPath,
        );
      case MediaKind.document:
        return _compressDocument(bytes: bytes, fileName: fileName, config: config);
      case MediaKind.other:
        return _compressOther(bytes: bytes, fileName: fileName, config: config);
    }
  }

  void _assertWithinMaxLimit(MediaKind kind, int length, CompressionConfig config) {
    final int limit;
    final String label;
    switch (kind) {
      case MediaKind.image:
        limit = config.maxImageBytes;
        label = 'Image';
      case MediaKind.video:
        limit = config.maxVideoBytes;
        label = 'Video';
      case MediaKind.document:
      case MediaKind.other:
        limit = config.maxDocumentBytes;
        label = 'Document';
    }
    if (length > limit) {
      final limitMb = (limit / (1024 * 1024)).toStringAsFixed(0);
      throw MediaCompressionException('$label exceeds maximum allowed size of $limitMb MB.');
    }
  }

  Future<CompressedMediaResult> _compressImage({
    required Uint8List bytes,
    required String fileName,
    required CompressionConfig config,
  }) async {
    final ext = _extensionOf(fileName);
    final payload = _ImageCompressTask(
      bytes: bytes,
      ext: ext,
      maxDimension: config.maxImageDimension,
      quality: config.imageQuality,
    );

    final out = await compute(_compressImageInIsolate, payload);
    if (out == null || out.bytes.length >= bytes.length) {
      return CompressedMediaResult(
        bytes: bytes,
        fileName: fileName,
        mimeType: lookupMimeType(fileName) ?? 'image/jpeg',
        kind: MediaKind.image,
        originalSizeBytes: bytes.length,
        compressedSizeBytes: bytes.length,
        wasCompressed: false,
      );
    }

    final updatedName = _replaceExtension(fileName, out.ext);
    return CompressedMediaResult(
      bytes: out.bytes,
      fileName: updatedName,
      mimeType: out.ext == 'png' ? 'image/png' : 'image/jpeg',
      kind: MediaKind.image,
      originalSizeBytes: bytes.length,
      compressedSizeBytes: out.bytes.length,
      wasCompressed: true,
    );
  }

  Future<CompressedMediaResult> _compressVideo({
    required Uint8List bytes,
    required String fileName,
    String? localPath,
  }) async {
    final fallbackMime = lookupMimeType(fileName) ?? 'video/mp4';

    if (localPath != null && localPath.isNotEmpty) {
      try {
        final compressedBytes = await _videoCompressor(localPath);
        if (compressedBytes != null &&
            compressedBytes.isNotEmpty &&
            compressedBytes.length < bytes.length) {
          return CompressedMediaResult(
            bytes: compressedBytes,
            fileName: _replaceExtension(fileName, 'mp4'),
            mimeType: 'video/mp4',
            kind: MediaKind.video,
            originalSizeBytes: bytes.length,
            compressedSizeBytes: compressedBytes.length,
            wasCompressed: true,
          );
        }
      } catch (e) {
        debugPrint('MediaCompressionService: video compression fallback ($e)');
      }
    }

    return CompressedMediaResult(
      bytes: bytes,
      fileName: fileName,
      mimeType: fallbackMime,
      kind: MediaKind.video,
      originalSizeBytes: bytes.length,
      compressedSizeBytes: bytes.length,
      wasCompressed: false,
    );
  }

  Future<CompressedMediaResult> _compressDocument({
    required Uint8List bytes,
    required String fileName,
    required CompressionConfig config,
  }) async {
    final ext = _extensionOf(fileName);
    final mime = lookupMimeType(fileName) ?? 'application/octet-stream';

    // 1. Oversized scanned PDFs -> rasterize + JPEG page recompression if smaller.
    if (ext == 'pdf' && bytes.length >= config.pdfCompressionThresholdBytes) {
      final compressedPdf = await _tryCompressPdf(bytes, config);
      if (compressedPdf != null &&
          compressedPdf.length < (bytes.length * 0.90).round()) {
        return CompressedMediaResult(
          bytes: compressedPdf,
          fileName: fileName,
          mimeType: 'application/pdf',
          kind: MediaKind.document,
          originalSizeBytes: bytes.length,
          compressedSizeBytes: compressedPdf.length,
          wasCompressed: true,
        );
      }
    }

    // 2. Office OOXML (.docx, .xlsx, .pptx) -> compress embedded media + best Deflate.
    if (_ooxmlExts.contains(ext)) {
      final compressedOoxml = await compute(
        _compressOoxmlInIsolate,
        _OoxmlCompressTask(
          bytes: bytes,
          maxImageDimension: config.officeEmbeddedImageMaxDim,
          imageQuality: config.imageQuality,
        ),
      );
      if (compressedOoxml != null && compressedOoxml.length < bytes.length) {
        return CompressedMediaResult(
          bytes: compressedOoxml,
          fileName: fileName,
          mimeType: mime,
          kind: MediaKind.document,
          originalSizeBytes: bytes.length,
          compressedSizeBytes: compressedOoxml.length,
          wasCompressed: true,
        );
      }
      return CompressedMediaResult(
        bytes: bytes,
        fileName: fileName,
        mimeType: mime,
        kind: MediaKind.document,
        originalSizeBytes: bytes.length,
        compressedSizeBytes: bytes.length,
        wasCompressed: false,
      );
    }

    // 3. Text / JSON / CSV / SVG / XML documents.
    var workingBytes = bytes;
    var modified = false;

    if (ext == 'json') {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        final compacted = Uint8List.fromList(utf8.encode(jsonEncode(decoded)));
        if (compacted.length < workingBytes.length) {
          workingBytes = compacted;
          modified = true;
        }
      } catch (_) {}
    }

    if (config.enableGzipContentEncoding && _textDocExts.contains(ext)) {
      final gzipped = const GZipEncoder().encodeBytes(
        workingBytes,
        level: DeflateLevel.bestCompression,
      );
      if (gzipped.length < workingBytes.length) {
        return CompressedMediaResult(
          bytes: gzipped,
          fileName: fileName,
          mimeType: mime,
          kind: MediaKind.document,
          originalSizeBytes: bytes.length,
          compressedSizeBytes: gzipped.length,
          contentEncoding: 'gzip',
          wasCompressed: true,
        );
      }
    }

    return CompressedMediaResult(
      bytes: workingBytes,
      fileName: fileName,
      mimeType: mime,
      kind: MediaKind.document,
      originalSizeBytes: bytes.length,
      compressedSizeBytes: workingBytes.length,
      wasCompressed: modified,
    );
  }

  Future<CompressedMediaResult> _compressOther({
    required Uint8List bytes,
    required String fileName,
    required CompressionConfig config,
  }) async {
    final mime = lookupMimeType(fileName) ?? 'application/octet-stream';
    if (config.enableGzipContentEncoding) {
      final gzipped = const GZipEncoder().encodeBytes(
        bytes,
        level: DeflateLevel.bestCompression,
      );
      if (gzipped.length < bytes.length) {
        return CompressedMediaResult(
          bytes: gzipped,
          fileName: fileName,
          mimeType: mime,
          kind: MediaKind.other,
          originalSizeBytes: bytes.length,
          compressedSizeBytes: gzipped.length,
          contentEncoding: 'gzip',
          wasCompressed: true,
        );
      }
    }
    return CompressedMediaResult(
      bytes: bytes,
      fileName: fileName,
      mimeType: mime,
      kind: MediaKind.other,
      originalSizeBytes: bytes.length,
      compressedSizeBytes: bytes.length,
      wasCompressed: false,
    );
  }

  Future<Uint8List?> _tryCompressPdf(
    Uint8List pdfBytes,
    CompressionConfig config,
  ) async {
    try {
      final pdfDoc = pw.Document(compress: true);
      var pageCount = 0;

      await for (final page in _pdfRasterizer(pdfBytes, config.pdfTargetDpi)) {
        pageCount++;
        final jpegBytes = await compute(
          _encodeRgbaPageAsJpeg,
          _PdfPageEncodeTask(
            width: page.width,
            height: page.height,
            rgbaPixels: page.rgbaPixels,
            quality: config.pdfPageJpegQuality,
          ),
        );
        if (jpegBytes == null) return null;

        final pageImage = pw.MemoryImage(jpegBytes);
        final widthPts = page.width * (PdfPageFormat.inch / config.pdfTargetDpi);
        final heightPts = page.height * (PdfPageFormat.inch / config.pdfTargetDpi);

        pdfDoc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(widthPts, heightPts, marginAll: 0),
            build: (_) => pw.Image(pageImage, fit: pw.BoxFit.fill),
          ),
        );
      }

      if (pageCount == 0) return null;
      return await pdfDoc.save();
    } catch (e) {
      debugPrint('MediaCompressionService: PDF compression skipped ($e)');
      return null;
    }
  }

  static Stream<RasterizedPdfPage> _defaultPdfRasterizer(
    Uint8List pdfBytes,
    double dpi,
  ) async* {
    await for (final page in Printing.raster(pdfBytes, dpi: dpi)) {
      yield RasterizedPdfPage(
        width: page.width,
        height: page.height,
        rgbaPixels: page.pixels,
      );
    }
  }

  static Future<Uint8List?> _defaultVideoCompressor(String localPath) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return null;
    }
    final info = await VideoCompress.compressVideo(
      localPath,
      quality: VideoQuality.MediumQuality,
      deleteOrigin: false,
      includeAudio: true,
    );
    final outFile = info?.file;
    if (outFile == null || !outFile.existsSync()) return null;
    final bytes = await outFile.readAsBytes();
    try {
      await VideoCompress.deleteAllCache();
    } catch (_) {}
    return bytes;
  }
}

class _ImageCompressTask {
  final Uint8List bytes;
  final String ext;
  final int maxDimension;
  final int quality;

  const _ImageCompressTask({
    required this.bytes,
    required this.ext,
    required this.maxDimension,
    required this.quality,
  });
}

class _ImageCompressOutput {
  final Uint8List bytes;
  final String ext;

  const _ImageCompressOutput({required this.bytes, required this.ext});
}

_ImageCompressOutput? _compressImageInIsolate(_ImageCompressTask task) {
  try {
    final decoded = img.decodeImage(task.bytes);
    if (decoded == null) return null;
    // Preserve animated GIFs/WebPs without stripping frames.
    if (decoded.numFrames > 1) return null;

    img.Image working = decoded;
    if (working.width > task.maxDimension || working.height > task.maxDimension) {
      if (working.width >= working.height) {
        working = img.copyResize(
          working,
          width: task.maxDimension,
          interpolation: img.Interpolation.cubic,
        );
      } else {
        working = img.copyResize(
          working,
          height: task.maxDimension,
          interpolation: img.Interpolation.cubic,
        );
      }
    }

    final preserveAlpha = task.ext == 'png' && _hasMeaningfulTransparency(working);
    if (preserveAlpha) {
      final pngBytes = img.encodePng(working, level: 9);
      return _ImageCompressOutput(bytes: pngBytes, ext: 'png');
    }

    if (working.hasAlpha) {
      final whiteCanvas = img.Image(width: working.width, height: working.height);
      img.fill(whiteCanvas, color: img.ColorRgb8(255, 255, 255));
      working = img.compositeImage(whiteCanvas, working);
    }

    final jpgBytes = img.encodeJpg(working, quality: task.quality);
    return _ImageCompressOutput(bytes: jpgBytes, ext: 'jpg');
  } catch (_) {
    return null;
  }
}

bool _hasMeaningfulTransparency(img.Image image) {
  if (!image.hasAlpha) return false;
  // Sample pixels across a grid to avoid scanning every pixel on huge PNGs.
  final stepX = (image.width / 64).ceil().clamp(1, image.width);
  final stepY = (image.height / 64).ceil().clamp(1, image.height);
  for (var y = 0; y < image.height; y += stepY) {
    for (var x = 0; x < image.width; x += stepX) {
      if (image.getPixel(x, y).a < 250) {
        return true;
      }
    }
  }
  return false;
}

class _OoxmlCompressTask {
  final Uint8List bytes;
  final int maxImageDimension;
  final int imageQuality;

  const _OoxmlCompressTask({
    required this.bytes,
    required this.maxImageDimension,
    required this.imageQuality,
  });
}

Uint8List? _compressOoxmlInIsolate(_OoxmlCompressTask task) {
  try {
    final inputArchive = ZipDecoder().decodeBytes(task.bytes);
    final outputArchive = Archive();

    for (final entry in inputArchive) {
      if (!entry.isFile) {
        outputArchive.addFile(entry);
        continue;
      }

      var content = Uint8List.fromList(entry.content as List<int>);
      final lower = entry.name.toLowerCase();
      final isEmbeddedMedia =
          lower.startsWith('word/media/') ||
          lower.startsWith('ppt/media/') ||
          lower.startsWith('xl/media/');

      if (isEmbeddedMedia &&
          (lower.endsWith('.png') ||
              lower.endsWith('.jpg') ||
              lower.endsWith('.jpeg') ||
              lower.endsWith('.bmp'))) {
        final ext = lower.split('.').last;
        final compressedImg = _compressImageInIsolate(
          _ImageCompressTask(
            bytes: content,
            ext: ext,
            maxDimension: task.maxImageDimension,
            quality: task.imageQuality,
          ),
        );
        if (compressedImg != null && compressedImg.bytes.length < content.length) {
          // Keep original entry name inside OOXML XML references; only replace if format stays compatible.
          if (compressedImg.ext == ext ||
              ((ext == 'jpg' || ext == 'jpeg') && compressedImg.ext == 'jpg')) {
            content = compressedImg.bytes;
          }
        }
      }

      outputArchive.addFile(ArchiveFile(entry.name, content.length, content));
    }

    return ZipEncoder().encodeBytes(
      outputArchive,
      level: DeflateLevel.bestCompression,
    );
  } catch (_) {
    return null;
  }
}

class _PdfPageEncodeTask {
  final int width;
  final int height;
  final Uint8List rgbaPixels;
  final int quality;

  const _PdfPageEncodeTask({
    required this.width,
    required this.height,
    required this.rgbaPixels,
    required this.quality,
  });
}

Uint8List? _encodeRgbaPageAsJpeg(_PdfPageEncodeTask task) {
  try {
    final image = img.Image.fromBytes(
      width: task.width,
      height: task.height,
      bytes: task.rgbaPixels.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final whiteCanvas = img.Image(width: image.width, height: image.height);
    img.fill(whiteCanvas, color: img.ColorRgb8(255, 255, 255));
    final flattened = img.compositeImage(whiteCanvas, image);
    return img.encodeJpg(flattened, quality: task.quality);
  } catch (_) {
    return null;
  }
}
