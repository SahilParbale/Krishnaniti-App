import 'dart:io';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_config.dart';
import 'cloudflare_r2_storage_transport.dart';
import 'media_compression_service.dart';
import 'storage_cap_guard.dart';
import 'supabase_service.dart';

/// Identifies which object storage backend owns a stored attachment.
enum StorageProvider {
  supabase,
  cloudflareR2,
}

/// Result returned by [MediaStorageService] after compressing and uploading.
class StoredMediaReference {
  final String storageKey;
  final String url;
  final StorageProvider provider;
  final CompressedMediaResult compression;

  const StoredMediaReference({
    required this.storageKey,
    required this.url,
    required this.provider,
    required this.compression,
  });
}

/// Pluggable transport abstraction so Phase 1 (Supabase) and Phase 2
/// (Cloudflare R2 presigned uploads) share the exact same compression pipeline.
abstract class MediaStorageTransport {
  StorageProvider get provider;

  Future<StoredMediaReference> uploadCompressed({
    required String tenantId,
    required String module,
    required String bucket,
    required CompressedMediaResult media,
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
  });
}

/// Phase 1 transport backed by Supabase Storage with billing cap protection.
class SupabaseMediaStorageTransport implements MediaStorageTransport {
  final SupabaseClient? _clientOverride;

  const SupabaseMediaStorageTransport({SupabaseClient? client})
      : _clientOverride = client;

  @override
  StorageProvider get provider => StorageProvider.supabase;

  SupabaseClient get _client => _clientOverride ?? SupabaseService.instance.client;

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
    final safeName = _buildObjectName(
      mediaFileName: media.fileName,
      customFileName: customFileName,
    );
    final relativePath = useFilesPrefix
        ? '$tenantId/files/$module/$safeName'
        : '$tenantId/$module/$safeName';

    StorageCapGuard.instance.assertAllowed(
      additionalBytes: media.compressedSizeBytes,
    );

    await _client.storage.from(bucket).uploadBinary(
          relativePath,
          media.bytes,
          fileOptions: FileOptions(
            cacheControl: '3600',
            upsert: upsert,
            contentType: media.mimeType,
          ),
        );

    await StorageCapGuard.instance.recordUploadedBytes(media.compressedSizeBytes);

    var resolvedUrl = '';
    if (returnSignedUrl) {
      try {
        resolvedUrl = await SupabaseService.instance.getSignedStorageUrl(
          relativePath,
          bucket: bucket,
        );
      } catch (_) {}
    }
    if (resolvedUrl.isEmpty) {
      resolvedUrl = _client.storage.from(bucket).getPublicUrl(relativePath);
    }

    return StoredMediaReference(
      storageKey: relativePath,
      url: resolvedUrl,
      provider: StorageProvider.supabase,
      compression: media,
    );
  }

  static String _buildObjectName({
    required String mediaFileName,
    String? customFileName,
  }) {
    final source = (customFileName != null && customFileName.trim().isNotEmpty)
        ? customFileName.trim()
        : mediaFileName;
    final sanitized = source.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

    // Preserve the compressed extension (e.g. .jpg or .mp4) if custom name had an older ext.
    final mediaExt = _extOf(mediaFileName);
    final base = _stripExt(sanitized);
    final stamped = customFileName != null && customFileName.trim().isNotEmpty
        ? (mediaExt.isNotEmpty ? '$base.$mediaExt' : sanitized)
        : '${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecondsSinceEpoch % 10000}_${base.isEmpty ? 'file' : base}${mediaExt.isNotEmpty ? '.$mediaExt' : ''}';
    return stamped;
  }

  static String _extOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static String _stripExt(String name) {
    final dot = name.lastIndexOf('.');
    if (dot == -1) return name;
    return name.substring(0, dot);
  }
}

/// Unified attachment storage facade.
///
/// Phase 1: Always compresses images, videos, and documents via
/// [MediaCompressionService] before uploading through [MediaStorageTransport].
/// Phase 2: Swap/configure the transport for Cloudflare R2 without touching UI
/// or repository callers.
class MediaStorageService {
  MediaStorageService({
    MediaCompressionService? compressionService,
    MediaStorageTransport? transport,
  })  : _compression = compressionService ?? MediaCompressionService.instance,
        _transport = transport ??
            (AppConfig.enableCloudflareR2
                ? CloudflareR2MediaStorageTransport.instance
                : const SupabaseMediaStorageTransport());

  static final MediaStorageService instance = MediaStorageService();

  final MediaCompressionService _compression;
  MediaStorageTransport _transport;

  MediaStorageTransport get transport => _transport;

  /// Allows Phase 2 (Cloudflare R2) or tests to inject a custom storage transport.
  void setTransport(MediaStorageTransport transport) {
    _transport = transport;
  }

  CompressionConfig _effectiveConfig(CompressionConfig config) {
    if (_transport.provider == StorageProvider.cloudflareR2) {
      return CompressionConfig(
        maxImageDimension: config.maxImageDimension,
        imageQuality: config.imageQuality,
        pdfCompressionThresholdBytes: config.pdfCompressionThresholdBytes,
        pdfTargetDpi: config.pdfTargetDpi,
        pdfPageJpegQuality: config.pdfPageJpegQuality,
        officeEmbeddedImageMaxDim: config.officeEmbeddedImageMaxDim,
        enableGzipContentEncoding: true,
        maxImageBytes: config.maxImageBytes,
        maxVideoBytes: config.maxVideoBytes,
        maxDocumentBytes: config.maxDocumentBytes,
      );
    }
    return config;
  }

  /// Compresses and uploads an [XFile] (cross-platform: mobile, web, desktop).
  Future<StoredMediaReference> uploadXFile({
    required XFile xFile,
    required String module,
    String bucket = 'documents',
    String? tenantId,
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) async {
    final compressed = await _compression.compressXFile(
      xFile,
      config: _effectiveConfig(compressionConfig),
    );
    return _uploadCompressed(
      compressed: compressed,
      module: module,
      bucket: bucket,
      tenantId: tenantId,
      customFileName: customFileName,
      upsert: upsert,
      returnSignedUrl: returnSignedUrl,
      useFilesPrefix: useFilesPrefix,
    );
  }

  /// Compresses and uploads a local [File].
  Future<StoredMediaReference> uploadFile({
    required File file,
    required String module,
    String bucket = 'documents',
    String? tenantId,
    String? fileName,
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) async {
    final compressed = await _compression.compressFile(
      file,
      fileName: fileName,
      config: _effectiveConfig(compressionConfig),
    );
    return _uploadCompressed(
      compressed: compressed,
      module: module,
      bucket: bucket,
      tenantId: tenantId,
      customFileName: customFileName,
      upsert: upsert,
      returnSignedUrl: returnSignedUrl,
      useFilesPrefix: useFilesPrefix,
    );
  }

  /// Compresses and uploads raw [bytes].
  Future<StoredMediaReference> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    required String module,
    String bucket = 'documents',
    String? tenantId,
    String? customFileName,
    String? localPath,
    bool upsert = false,
    bool returnSignedUrl = false,
    bool useFilesPrefix = true,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) async {
    final compressed = await _compression.compressBytes(
      bytes: bytes,
      fileName: fileName,
      localPath: localPath,
      config: _effectiveConfig(compressionConfig),
    );
    return _uploadCompressed(
      compressed: compressed,
      module: module,
      bucket: bucket,
      tenantId: tenantId,
      customFileName: customFileName,
      upsert: upsert,
      returnSignedUrl: returnSignedUrl,
      useFilesPrefix: useFilesPrefix,
    );
  }

  Future<StoredMediaReference> _uploadCompressed({
    required CompressedMediaResult compressed,
    required String module,
    required String bucket,
    String? tenantId,
    String? customFileName,
    required bool upsert,
    required bool returnSignedUrl,
    required bool useFilesPrefix,
  }) async {
    final activeTenant =
        tenantId ?? SupabaseService.instance.activeTenantId ?? AppConfig.defaultTenantId;

    if (kDebugMode && compressed.wasCompressed) {
      debugPrint(
        'MediaStorageService: compressed ${compressed.fileName} '
        '(${compressed.originalSizeBytes} -> ${compressed.compressedSizeBytes} bytes, '
        '-${compressed.savingsPercent.toStringAsFixed(1)}%)',
      );
    }

    return _transport.uploadCompressed(
      tenantId: activeTenant,
      module: module,
      bucket: bucket,
      media: compressed,
      customFileName: customFileName,
      upsert: upsert,
      returnSignedUrl: returnSignedUrl,
      useFilesPrefix: useFilesPrefix,
    );
  }
}
