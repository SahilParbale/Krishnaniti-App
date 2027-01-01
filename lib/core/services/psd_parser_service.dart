import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../data/models/psd_layer_model.dart';
import 'supabase_service.dart';
import '../utils/server_time_service.dart';

/// Parsed output returned by [PsdParserService] containing document canvas dimensions
/// and layers ordered top-to-bottom for the Layers Panel.
class ParsedPsdDocument {
  final PsdDocumentMetadata metadata;
  final List<PsdLayerModel> layers;

  const ParsedPsdDocument({
    required this.metadata,
    required this.layers,
  });
}

/// Restored per-tenant workspace snapshot containing metadata and full layer stack.
class RestoredPsdWorkspace {
  final PsdDocumentMetadata document;
  final List<PsdLayerModel> layers;
  final PsdToolType activeTool;
  final double scale;

  const RestoredPsdWorkspace({
    required this.document,
    required this.layers,
    this.activeTool = PsdToolType.select,
    this.scale = 1.0,
  });
}

/// Pure-Dart service that decodes Adobe `.psd` documents and raster images
/// (`.png`, `.jpg`, `.jpeg`, `.webp`) into editable [PsdLayerModel] stacks,
/// enforces tenant isolation and non-overwriting asset storage constraints,
/// and persists full per-tenant layer workspaces locally across sessions.
class PsdParserService {
  static const int maxUploadBytes = 50 * 1024 * 1024;
  static const int maxCanvasDimension = 16384;
  static const int maxLayerCount = 200;

  static int _assetSequence = 0;

  /// Normalizes any tenant ID into a safe filesystem directory segment,
  /// preventing cross-tenant collisions or path traversal.
  static String sanitizeTenantKey(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return 'default';
    final safe = trimmed.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return safe.isEmpty ? 'default' : safe;
  }

  /// Generates a strictly unique, immutable asset identifier scoped to [tenantId]
  /// so two clients or uploads with the same filename never overwrite each other.
  static String generateImmutableAssetId(
    String fileName, {
    String? tenantId,
  }) {
    _assetSequence += 1;
    final tenant = sanitizeTenantKey(tenantId);
    final safeName = SupabaseService.sanitizeStorageFileName(
      fileName,
      fallbackExt: 'png',
    );
    final stem = safeName.replaceAll(RegExp(r'\.[^.]+$'), '');
    final micro = DateTime.now().microsecondsSinceEpoch;
    return '${tenant}_${micro}_${_assetSequence}_$stem.png';
  }

  static void _validateFileConstraints(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const FormatException('Selected file is empty (0 bytes).');
    }
    if (bytes.length > maxUploadBytes) {
      throw const FormatException(
        'File exceeds maximum allowed size of 50 MB.',
      );
    }
  }

  static void _validateCanvasConstraints(int width, int height) {
    if (width <= 0 || height <= 0) {
      throw const FormatException('Invalid canvas dimensions (must be > 0 px).');
    }
    if (width > maxCanvasDimension || height > maxCanvasDimension) {
      throw const FormatException(
        'Canvas dimensions exceed maximum 16384 x 16384 px limit.',
      );
    }
  }

  /// Parses either a `.psd` file or a standard raster image into a [ParsedPsdDocument]
  /// scoped to [tenantId].
  ///
  /// Throws a [FormatException] if constraints fail or bytes cannot be decoded.
  static Future<ParsedPsdDocument> parseBytes(
    Uint8List bytes, {
    required String fileName,
    String tenantId = 'default',
  }) async {
    _validateFileConstraints(bytes);
    final scopedTenant = sanitizeTenantKey(tenantId);
    final lowerName = fileName.toLowerCase();
    final looksLikePsd =
        lowerName.endsWith('.psd') || _hasPsdSignature(bytes);

    if (looksLikePsd) {
      return _parsePsdBytes(
        bytes,
        fileName: fileName,
        tenantId: scopedTenant,
      );
    }
    return _parseRasterBytes(
      bytes,
      fileName: fileName,
      tenantId: scopedTenant,
    );
  }

  static bool _hasPsdSignature(Uint8List bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x38 && // '8'
        bytes[1] == 0x42 && // 'B'
        bytes[2] == 0x50 && // 'P'
        bytes[3] == 0x53; // 'S'
  }

  static ParsedPsdDocument _parsePsdBytes(
    Uint8List bytes, {
    required String fileName,
    required String tenantId,
  }) {
    final decoder = img.PsdDecoder();
    final psd = decoder.decodePsd(bytes);
    if (psd == null || psd.width <= 0 || psd.height <= 0) {
      throw const FormatException('Invalid or unsupported PSD file.');
    }
    _validateCanvasConstraints(psd.width, psd.height);

    final flattened = <img.PsdLayer>[];
    void flatten(List<img.PsdLayer> nodes) {
      for (final node in nodes) {
        if (node.children.isNotEmpty) {
          flatten(node.children);
        } else {
          // Skip folder section divider markers that carry no image or text data.
          final isDivider = node.additionalData.containsKey('lsct') &&
              node.layerImage == null &&
              !node.additionalData.containsKey('TySh');
          if (!isDivider) {
            flattened.add(node);
          }
        }
      }
    }

    flatten(psd.layers);

    final extracted = <PsdLayerModel>[];
    for (int i = 0; i < flattened.length && extracted.length < maxLayerCount; i++) {
      final layer = flattened[i];
      Uint8List? pngBytes;
      if (layer.layerImage != null &&
          layer.layerImage!.width > 0 &&
          layer.layerImage!.height > 0) {
        pngBytes = Uint8List.fromList(img.encodePng(layer.layerImage!));
      }

      final textData = _extractTextData(layer);
      if (pngBytes == null && textData == null) {
        continue;
      }

      final left = (layer.left ?? 0).toDouble();
      final top = (layer.top ?? 0).toDouble();
      final w = (layer.width > 0
              ? layer.width
              : (layer.layerImage?.width ?? 240))
          .toDouble();
      final h = (layer.height > 0
              ? layer.height
              : (layer.layerImage?.height ?? 80))
          .toDouble();
      final layerName = (layer.name?.trim().isNotEmpty ?? false)
          ? layer.name!.trim()
          : 'Layer ${i + 1}';

      extracted.add(
        PsdLayerModel(
          uniqueId: 'layer-${tenantId}_$i-${DateTime.now().microsecondsSinceEpoch}',
          name: layerName,
          imageBytes: pngBytes,
          assetId: pngBytes != null
              ? generateImmutableAssetId(layerName, tenantId: tenantId)
              : null,
          left: left,
          top: top,
          width: w,
          height: h,
          opacity: (layer.opacity / 255.0).clamp(0.0, 1.0),
          blendMode: _mapBlendMode(layer.blendMode),
          hidden: (layer.flags & img.PsdFlag.hidden) != 0,
          textData: textData,
        ),
      );
    }

    // Flattened PSDs with zero layer records still carry a composite mergedImage.
    if (extracted.isEmpty && psd.mergedImage != null) {
      final pngBytes = Uint8List.fromList(img.encodePng(psd.mergedImage!));
      extracted.add(
        PsdLayerModel(
          uniqueId: 'layer-${tenantId}_bg-${DateTime.now().microsecondsSinceEpoch}',
          name: 'Background',
          imageBytes: pngBytes,
          assetId: generateImmutableAssetId('Background', tenantId: tenantId),
          left: 0,
          top: 0,
          width: psd.width.toDouble(),
          height: psd.height.toDouble(),
          opacity: 1.0,
        ),
      );
    }

    // Reverse order so top-most Photoshop layers appear first in Layers Panel.
    final topToBottom = extracted.reversed.toList();

    return ParsedPsdDocument(
      metadata: PsdDocumentMetadata(
        tenantId: tenantId,
        width: psd.width,
        height: psd.height,
        channels: psd.channels,
        bitsPerChannel: psd.depth ?? 8,
        colorMode: psd.colorMode?.name.toUpperCase() ?? 'RGB',
        fileName: fileName,
      ),
      layers: topToBottom,
    );
  }

  static ParsedPsdDocument _parseRasterBytes(
    Uint8List bytes, {
    required String fileName,
    required String tenantId,
  }) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
      throw const FormatException('Unable to decode image file.');
    }
    _validateCanvasConstraints(decoded.width, decoded.height);

    final normalizedPng = fileName.toLowerCase().endsWith('.png')
        ? bytes
        : Uint8List.fromList(img.encodePng(decoded));

    final w = decoded.width.toDouble();
    final h = decoded.height.toDouble();

    return ParsedPsdDocument(
      metadata: PsdDocumentMetadata(
        tenantId: tenantId,
        width: decoded.width,
        height: decoded.height,
        channels: decoded.numChannels,
        bitsPerChannel: 8,
        colorMode: 'RGBA',
        fileName: fileName,
      ),
      layers: [
        PsdLayerModel(
          uniqueId: 'layer-${tenantId}_img-${DateTime.now().microsecondsSinceEpoch}',
          name: fileName,
          imageBytes: normalizedPng,
          assetId: generateImmutableAssetId(fileName, tenantId: tenantId),
          left: 0,
          top: 0,
          width: w,
          height: h,
        ),
      ],
    );
  }

  /// Extracts UTF-16BE string text embedded inside Photoshop's `TySh` descriptor
  /// when present in [img.PsdLayer.additionalData].
  static PsdTextData? _extractTextData(img.PsdLayer layer) {
    final rawTySh = layer.additionalData['TySh'];
    if (rawTySh is! img.PsdLayerAdditionalData) return null;

    final bytes = rawTySh.data.toUint8List();
    if (bytes.length < 24) return null;

    // Look for Photoshop Descriptor key 'Txt ' followed by OSType 'TEXT'.
    final extractedText = _findDescriptorText(bytes);
    if (extractedText == null || extractedText.isEmpty) {
      return null;
    }

    return PsdTextData(
      originalText: extractedText.replaceAll('\r', '\n').trim(),
      fontSize: 48.0,
      colorValue: 0xFF0F172A,
      fontFamily: 'Sans Serif',
    );
  }

  static String? _findDescriptorText(Uint8List bytes) {
    // Sequence: 'T','x','t',' ','T','E','X','T' (0x54 0x78 0x74 0x20 0x54 0x45 0x58 0x54)
    for (int i = 0; i <= bytes.length - 12; i++) {
      if (bytes[i] == 0x54 &&
          bytes[i + 1] == 0x78 &&
          bytes[i + 2] == 0x74 &&
          bytes[i + 3] == 0x20 &&
          bytes[i + 4] == 0x54 &&
          bytes[i + 5] == 0x45 &&
          bytes[i + 6] == 0x58 &&
          bytes[i + 7] == 0x54) {
        final countOffset = i + 8;
        final bd = ByteData.sublistView(bytes, countOffset, countOffset + 4);
        final charCount = bd.getUint32(0, Endian.big);
        final strStart = countOffset + 4;
        final byteLen = charCount * 2;
        if (charCount > 0 &&
            charCount < 10000 &&
            strStart + byteLen <= bytes.length) {
          final codeUnits = <int>[];
          for (int c = 0; c < charCount; c++) {
            final unit = (bytes[strStart + c * 2] << 8) |
                bytes[strStart + c * 2 + 1];
            if (unit != 0) codeUnits.add(unit);
          }
          if (codeUnits.isNotEmpty) {
            return String.fromCharCodes(codeUnits);
          }
        }
      }
    }
    return null;
  }

  static PsdCanvasBlendMode _mapBlendMode(int? mode) {
    switch (mode) {
      case img.PsdBlendMode.multiply:
        return PsdCanvasBlendMode.multiply;
      case img.PsdBlendMode.screen:
        return PsdCanvasBlendMode.screen;
      case img.PsdBlendMode.overlay:
        return PsdCanvasBlendMode.overlay;
      case img.PsdBlendMode.darken:
        return PsdCanvasBlendMode.darken;
      case img.PsdBlendMode.lighten:
        return PsdCanvasBlendMode.lighten;
      case img.PsdBlendMode.colorDodge:
        return PsdCanvasBlendMode.colorDodge;
      case img.PsdBlendMode.colorBurn:
        return PsdCanvasBlendMode.colorBurn;
      case img.PsdBlendMode.hardLight:
        return PsdCanvasBlendMode.hardLight;
      case img.PsdBlendMode.softLight:
        return PsdCanvasBlendMode.softLight;
      case img.PsdBlendMode.difference:
        return PsdCanvasBlendMode.difference;
      case img.PsdBlendMode.exclusion:
        return PsdCanvasBlendMode.exclusion;
      case img.PsdBlendMode.hue:
        return PsdCanvasBlendMode.hue;
      case img.PsdBlendMode.saturation:
        return PsdCanvasBlendMode.saturation;
      case img.PsdBlendMode.color:
        return PsdCanvasBlendMode.color;
      case img.PsdBlendMode.luminosity:
        return PsdCanvasBlendMode.luminosity;
      default:
        return PsdCanvasBlendMode.normal;
    }
  }

  /// Decodes a standalone image file (used for "Add Image Layer" and "Replace Image")
  /// while enforcing size and dimension constraints.
  static ({Uint8List pngBytes, int width, int height})? decodeStandaloneImage(
    Uint8List bytes,
  ) {
    if (bytes.isEmpty || bytes.length > maxUploadBytes) return null;
    final decoded = img.decodeImage(bytes);
    if (decoded == null ||
        decoded.width <= 0 ||
        decoded.height <= 0 ||
        decoded.width > maxCanvasDimension ||
        decoded.height > maxCanvasDimension) {
      return null;
    }
    return (
      pngBytes: Uint8List.fromList(img.encodePng(decoded)),
      width: decoded.width,
      height: decoded.height,
    );
  }

  static Future<Directory> _resolveTenantDir(
    String tenantId, {
    Directory? baseDirOverride,
  }) async {
    final base = baseDirOverride ?? await getApplicationSupportDirectory();
    final safeTenant = sanitizeTenantKey(tenantId);
    return Directory(
      '${base.path}${Platform.pathSeparator}psd_editor${Platform.pathSeparator}$safeTenant',
    );
  }

  /// Persists the active tenant's full layer stack and immutable image assets
  /// inside `<appSupportDir>/psd_editor/<tenantKey>/`.
  ///
  /// Existing layer image files are never overwritten (`existsSync()` check),
  /// matching the per-client non-overwrite architecture.
  static Future<void> saveTenantWorkspace(
    String tenantId, {
    required PsdDocumentMetadata document,
    required List<PsdLayerModel> layers,
    PsdToolType activeTool = PsdToolType.select,
    double scale = 1.0,
    Directory? baseDirOverride,
  }) async {
    if (kIsWeb && baseDirOverride == null) return;
    try {
      final safeTenant = sanitizeTenantKey(tenantId);
      final tenantDir = await _resolveTenantDir(
        safeTenant,
        baseDirOverride: baseDirOverride,
      );
      final layersDir =
          Directory('${tenantDir.path}${Platform.pathSeparator}layers');
      if (!layersDir.existsSync()) {
        await layersDir.create(recursive: true);
      }

      final normalizedLayers = <PsdLayerModel>[];
      for (final layer in layers) {
        var effectiveLayer = layer;
        if (layer.imageBytes != null) {
          final assetId = (layer.assetId != null && layer.assetId!.isNotEmpty)
              ? layer.assetId!
              : generateImmutableAssetId(layer.name, tenantId: safeTenant);
          final assetFile = File(
            '${layersDir.path}${Platform.pathSeparator}$assetId',
          );
          // Non-overwrite constraint: write each immutable asset file only once.
          if (!assetFile.existsSync()) {
            await assetFile.writeAsBytes(layer.imageBytes!, flush: true);
          }

          var storagePath = layer.storagePath;
          if ((storagePath == null || storagePath.isEmpty) &&
              baseDirOverride == null &&
              safeTenant != 'default') {
            storagePath = await uploadLayerAssetToCloud(
              tenantId: tenantId,
              pngBytes: layer.imageBytes!,
              assetId: assetId,
            );
          }

          effectiveLayer = layer.copyWith(
            assetId: assetId,
            storagePath: storagePath,
          );
        }
        normalizedLayers.add(effectiveLayer);
      }

      final scopedMeta = PsdDocumentMetadata(
        tenantId: safeTenant,
        width: document.width,
        height: document.height,
        channels: document.channels,
        bitsPerChannel: document.bitsPerChannel,
        colorMode: document.colorMode,
        fileName: document.fileName,
      );

      final updatedAt = await ServerTimeService.instance.getServerNowUtcIso();
      final payload = {
        'tenantId': safeTenant,
        'updatedAt': updatedAt,
        'activeTool': activeTool.name,
        'scale': scale,
        'document': scopedMeta.toJson(),
        'layers': normalizedLayers.map((l) => l.toJson()).toList(),
      };

      final manifestFile = File(
        '${tenantDir.path}${Platform.pathSeparator}workspace.json',
      );
      await manifestFile.writeAsString(jsonEncode(payload), flush: true);

      // Sync compact layer manifest to Supabase `tenants.config['psd_editor']`
      // so Desktop, Mobile, and Web stay synchronized per tenant.
      if (baseDirOverride == null &&
          safeTenant != 'default' &&
          SupabaseService.instance.client.auth.currentSession != null) {
        await _syncWorkspaceManifestRemote(
          rawTenantId: tenantId,
          payload: {
            'tenantId': tenantId,
            'updatedAt': updatedAt,
            'activeTool': activeTool.name,
            'scale': scale,
            'document': scopedMeta.toJson(),
            'layers': normalizedLayers.map((l) => l.toJson()).toList(),
          },
        );
      }
    } catch (_) {}
  }

  static Future<void> _syncWorkspaceManifestRemote({
    required String rawTenantId,
    required Map<String, dynamic>? payload,
  }) async {
    try {
      final client = SupabaseService.instance.client;
      if (client.auth.currentSession == null) return;
      final existing = await client
          .from('tenants')
          .select('config')
          .eq('id', rawTenantId)
          .maybeSingle();
      final currentConfig = existing?['config'] is Map
          ? Map<String, dynamic>.from(existing!['config'] as Map)
          : <String, dynamic>{};
      final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
      currentConfig['psd_editor'] = payload;
      currentConfig['updated_at'] = serverNow;
      await client
          .from('tenants')
          .update({'config': currentConfig}).eq('id', rawTenantId);
    } catch (_) {}
  }

  /// Restores ONLY the given [tenantId]'s isolated layer workspace, checking both
  /// local per-tenant storage and remote Supabase `tenants.config['psd_editor']`.
  static Future<RestoredPsdWorkspace?> loadTenantWorkspace(
    String tenantId, {
    Directory? baseDirOverride,
  }) async {
    if (kIsWeb && baseDirOverride == null) return null;
    try {
      final safeTenant = sanitizeTenantKey(tenantId);
      final tenantDir = await _resolveTenantDir(
        safeTenant,
        baseDirOverride: baseDirOverride,
      );
      final layersDir =
          Directory('${tenantDir.path}${Platform.pathSeparator}layers');
      final manifestFile = File(
        '${tenantDir.path}${Platform.pathSeparator}workspace.json',
      );

      Map<String, dynamic>? chosen;
      if (manifestFile.existsSync()) {
        final rawJson = jsonDecode(await manifestFile.readAsString());
        if (rawJson is Map &&
            sanitizeTenantKey(rawJson['tenantId']?.toString()) == safeTenant) {
          chosen = Map<String, dynamic>.from(rawJson);
        }
      }

      if (baseDirOverride == null &&
          safeTenant != 'default' &&
          SupabaseService.instance.client.auth.currentSession != null) {
        try {
          final res = await SupabaseService.instance.client
              .from('tenants')
              .select('config')
              .eq('id', tenantId)
              .maybeSingle();
          final cfg = res?['config'];
          if (cfg is Map && cfg['psd_editor'] is Map) {
            final remote = Map<String, dynamic>.from(cfg['psd_editor'] as Map);
            if (sanitizeTenantKey(remote['tenantId']?.toString()) == safeTenant) {
              final remoteDt =
                  DateTime.tryParse(remote['updatedAt']?.toString() ?? '');
              final localDt =
                  DateTime.tryParse(chosen?['updatedAt']?.toString() ?? '');
              if (chosen == null ||
                  (remoteDt != null &&
                      (localDt == null || remoteDt.isAfter(localDt)))) {
                chosen = remote;
              }
            }
          }
        } catch (_) {}
      }

      if (chosen == null) return null;
      final docRaw = chosen['document'];
      if (docRaw is! Map) return null;
      final document =
          PsdDocumentMetadata.fromJson(Map<String, dynamic>.from(docRaw));

      final rawLayers = chosen['layers'] as List<dynamic>? ?? const [];
      final layers = <PsdLayerModel>[];

      for (final entry in rawLayers) {
        if (entry is! Map) continue;
        final layerMap = Map<String, dynamic>.from(entry);
        final assetId = layerMap['assetId']?.toString();
        final storagePath = layerMap['storagePath']?.toString();
        Uint8List? bytes;

        if (assetId != null && assetId.isNotEmpty) {
          final safeAssetName = assetId.split(RegExp(r'[/\\]')).last;
          final assetFile = File(
            '${layersDir.path}${Platform.pathSeparator}$safeAssetName',
          );
          if (assetFile.existsSync()) {
            bytes = await assetFile.readAsBytes();
          } else if (baseDirOverride == null &&
              storagePath != null &&
              storagePath.startsWith('$tenantId/')) {
            try {
              final downloaded = await SupabaseService.instance.client.storage
                  .from('app-assets')
                  .download(storagePath);
              if (downloaded.isNotEmpty) {
                bytes = downloaded;
                if (!layersDir.existsSync()) {
                  await layersDir.create(recursive: true);
                }
                if (!assetFile.existsSync()) {
                  await assetFile.writeAsBytes(downloaded, flush: true);
                }
              }
            } catch (_) {}
          }
        }
        layers.add(PsdLayerModel.fromJson(layerMap, imageBytes: bytes));
      }

      final toolName = chosen['activeTool']?.toString() ?? 'select';
      final activeTool = PsdToolType.values.firstWhere(
        (t) => t.name == toolName,
        orElse: () => PsdToolType.select,
      );

      return RestoredPsdWorkspace(
        document: document,
        layers: layers,
        activeTool: activeTool,
        scale: (chosen['scale'] as num?)?.toDouble() ?? 1.0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Deletes ONLY the specified [tenantId]'s local workspace and clears its
  /// active `tenants.config['psd_editor']` reference without touching other tenants.
  static Future<void> clearTenantWorkspace(
    String tenantId, {
    Directory? baseDirOverride,
  }) async {
    if (kIsWeb && baseDirOverride == null) return;
    try {
      final tenantDir = await _resolveTenantDir(
        tenantId,
        baseDirOverride: baseDirOverride,
      );
      if (tenantDir.existsSync()) {
        await tenantDir.delete(recursive: true);
      }
      if (baseDirOverride == null &&
          sanitizeTenantKey(tenantId) != 'default') {
        await _syncWorkspaceManifestRemote(
          rawTenantId: tenantId,
          payload: null,
        );
      }
    } catch (_) {}
  }

  /// Uploads an immutable layer PNG asset to Supabase Storage under
  /// `{activeTenantId}/files/psd_editor/{immutableAssetId}` with `upsert: false`
  /// so prior client assets can never be overwritten.
  static Future<String?> uploadLayerAssetToCloud({
    required String tenantId,
    required Uint8List pngBytes,
    required String assetId,
  }) async {
    try {
      if (SupabaseService.instance.client.auth.currentSession == null) {
        return null;
      }
      if (sanitizeTenantKey(tenantId) == 'default') return null;

      return await SupabaseService.instance.uploadBytes(
        bucket: 'app-assets',
        module: 'psd_editor',
        bytes: pngBytes,
        fileName: assetId,
        customFileName: assetId,
        contentType: 'image/png',
        upsert: false,
      );
    } catch (_) {
      return null;
    }
  }
}
