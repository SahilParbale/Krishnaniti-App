import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Cross-platform export service for PNG, PDF, and Bulk Banner ZIP generation.
class PsdExportService {
  /// Captures a [RepaintBoundary] referenced by [boundaryKey] into a PNG byte array.
  static Future<Uint8List?> captureBoundaryPng(
    GlobalKey boundaryKey, {
    double pixelRatio = 2.0,
  }) async {
    final renderObject = boundaryKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) return null;

    final image = await renderObject.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  /// Builds a single-page full-bleed PDF wrapping rendered canvas [pngBytes].
  static Future<Uint8List> buildPdfFromPng(
    Uint8List pngBytes, {
    required int width,
    required int height,
  }) async {
    final doc = pw.Document();
    final safeW = width.clamp(100, 10000).toDouble();
    final safeH = height.clamp(100, 10000).toDouble();
    final pageFormat = PdfPageFormat(safeW, safeH);
    final memImage = pw.MemoryImage(pngBytes);

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.SizedBox(
          width: safeW,
          height: safeH,
          child: pw.Image(memImage, fit: pw.BoxFit.fill),
        ),
      ),
    );

    return doc.save();
  }

  /// Packages generated PDFs (`banner_1.pdf`, ...) into a ZIP archive.
  static Uint8List buildZipArchive(
    List<({String fileName, Uint8List bytes})> entries,
  ) {
    final archive = Archive();
    for (final entry in entries) {
      archive.addFile(
        ArchiveFile(entry.fileName, entry.bytes.length, entry.bytes),
      );
    }
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Generates a client/tenant-scoped, collision-resistant filename so exports
  /// never overwrite another tenant's or earlier banner output.
  static String buildScopedExportName({
    required String base,
    required String extension,
    String? tenantId,
    String? docName,
  }) {
    final safeTenant = _sanitizeSegment(tenantId ?? 'default', maxLen: 12);
    final rawDoc = (docName ?? 'design')
        .replaceAll(RegExp(r'\.[^.]+$'), '')
        .trim();
    final safeDoc = _sanitizeSegment(rawDoc, maxLen: 24);
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
        '_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    return '${base}_${safeTenant}_${safeDoc}_$stamp.$extension';
  }

  static String _sanitizeSegment(String input, {int maxLen = 24}) {
    final cleaned = input
        .trim()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    if (cleaned.isEmpty) return 'item';
    return cleaned.length > maxLen ? cleaned.substring(0, maxLen) : cleaned;
  }

  /// Ensures a unique file path inside [dir] by appending `_1`, `_2`, ...
  /// whenever [fileName] already exists (non-overwrite guarantee).
  static File _resolveNonOverwritingFile(Directory dir, String fileName) {
    final dotIdx = fileName.lastIndexOf('.');
    final stem = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;
    final ext = dotIdx > 0 ? fileName.substring(dotIdx) : '';

    var candidate = File('${dir.path}${Platform.pathSeparator}$fileName');
    var suffix = 1;
    while (candidate.existsSync()) {
      candidate = File(
        '${dir.path}${Platform.pathSeparator}${stem}_$suffix$ext',
      );
      suffix++;
    }
    return candidate;
  }

  /// Saves [bytes] to a user-selected path (or non-overwriting Downloads / Documents
  /// fallback) and returns a human-readable destination path or status string.
  static Future<String?> saveBinaryFile({
    required Uint8List bytes,
    required String suggestedName,
    required List<String> allowedExtensions,
    bool allowPrintingFallbackOnPdf = false,
  }) async {
    if (kIsWeb) return null;

    try {
      final pickedUri = await FilePicker.saveFile(
        dialogTitle: 'Save $suggestedName',
        fileName: suggestedName,
        bytes: bytes,
      );
      if (pickedUri != null) {
        final path = pickedUri.scheme == 'file'
            ? pickedUri.toFilePath()
            : pickedUri.toString();
        if (pickedUri.scheme == 'file') {
          final file = File(path);
          if (!file.existsSync() || file.lengthSync() != bytes.length) {
            await file.writeAsBytes(bytes, flush: true);
          }
        }
        return path;
      }
    } catch (_) {}

    // Fallback to Windows Downloads directory or App Documents directory
    // without overwriting any existing client export.
    try {
      Directory? targetDir;
      if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile != null) {
          final downloads = Directory('$userProfile\\Downloads');
          if (downloads.existsSync()) targetDir = downloads;
        }
      } else if (Platform.isMacOS || Platform.isLinux) {
        final home = Platform.environment['HOME'];
        if (home != null) {
          final downloads = Directory('$home/Downloads');
          if (downloads.existsSync()) targetDir = downloads;
        }
      }
      targetDir ??= await getApplicationDocumentsDirectory();

      final targetFile = _resolveNonOverwritingFile(targetDir, suggestedName);
      final actualName =
          targetFile.path.split(Platform.pathSeparator).last;
      await targetFile.writeAsBytes(bytes, flush: true);

      if (allowPrintingFallbackOnPdf) {
        try {
          await Printing.sharePdf(bytes: bytes, filename: actualName);
        } catch (_) {}
      }
      return targetFile.path;
    } catch (_) {
      return null;
    }
  }
}
