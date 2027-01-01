import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../presentation/providers/tenant_provider.dart';
import '../../presentation/widgets/app_storage_image.dart';
import 'media_compression_service.dart';
import 'supabase_service.dart';
import '../utils/server_time_service.dart';

class PickedBrandingImage {
  final Uint8List bytes;
  final String fileName;
  final String contentType;

  const PickedBrandingImage({
    required this.bytes,
    required this.fileName,
    required this.contentType,
  });
}

/// Shared upload, delete, and Supabase `tenants.config` persistence helpers
/// for Profile Photo (`profile_image_url`) and Party Logo (`party_logo_url`).
///
/// Stores relative paths (`{tenantId}/files/profile/{tenantId}_{type}_{ts}.{ext}`)
/// in private bucket `'app-assets'` to match Web (`ProfileSettings.tsx`) cleanly.
class TenantBrandingHelper {
  TenantBrandingHelper._();

  static final ImagePicker _picker = ImagePicker();

  static String inferExtension(String fileName) {
    final clean = fileName.split('?').first.trim();
    final dot = clean.lastIndexOf('.');
    if (dot != -1 && dot < clean.length - 1) {
      final ext = clean.substring(dot + 1).toLowerCase();
      if (ext.isNotEmpty && ext.length <= 5) return ext;
    }
    return 'png';
  }

  static String inferMimeType(String fileName) {
    switch (inferExtension(fileName)) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      default:
        return 'image/png';
    }
  }

  static Future<PickedBrandingImage?> pickImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    final isDesktopPlatform =
        kIsWeb ||
        (!kIsWeb &&
            (Platform.isWindows || Platform.isMacOS || Platform.isLinux));

    if (source == ImageSource.gallery || isDesktopPlatform) {
      try {
        final picked = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'],
        );
        if (picked == null) return null;
        final Uint8List bytes = await picked.xFile.readAsBytes();
        if (bytes.isEmpty) return null;
        final name =
            picked.name.trim().isNotEmpty ? picked.name.trim() : 'image.png';
        return PickedBrandingImage(
          bytes: bytes,
          fileName: name,
          contentType: inferMimeType(name),
        );
      } catch (_) {
        // Fall through to ImagePicker if FilePicker throws on this platform.
      }
    }

    final xFile = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (xFile == null) return null;
    final bytes = await xFile.readAsBytes();
    if (bytes.isEmpty) return null;
    final name = xFile.name.trim().isNotEmpty ? xFile.name.trim() : 'image.png';
    return PickedBrandingImage(
      bytes: bytes,
      fileName: name,
      contentType: inferMimeType(name),
    );
  }

  static Future<({String storagePath, Map<String, dynamic> updatedConfig})>
  uploadAndSave({
    required WidgetRef ref,
    required String tenantId,
    required String configKey,
    required String assetType,
    required Uint8List bytes,
    required String fileName,
    String? contentType,
    String? previousPathOrUrl,
    Map<String, dynamic> baseConfig = const {},
  }) async {
    final ext = inferExtension(fileName);
    final customFileName =
        '${tenantId}_${assetType}_${DateTime.now().millisecondsSinceEpoch}.$ext';

    final storagePath = await SupabaseService.instance.uploadBytes(
      bucket: 'app-assets',
      module: 'branding',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType ?? inferMimeType(fileName),
      customFileName: customFileName,
      upsert: true,
      compressionConfig: CompressionConfig.branding,
    );

    if (previousPathOrUrl != null &&
        previousPathOrUrl.trim().isNotEmpty &&
        previousPathOrUrl.trim() != storagePath) {
      await SupabaseService.instance.deleteStorageObject(
        previousPathOrUrl,
        bucket: 'app-assets',
      );
      AppStorageImage.invalidateCache(previousPathOrUrl);
    }

    final updatedConfig = await _persistConfigField(
      ref: ref,
      tenantId: tenantId,
      configKey: configKey,
      value: storagePath,
      baseConfig: baseConfig,
    );

    return (storagePath: storagePath, updatedConfig: updatedConfig);
  }

  static Future<Map<String, dynamic>> removeAndClear({
    required WidgetRef ref,
    required String tenantId,
    required String configKey,
    String? previousPathOrUrl,
    Map<String, dynamic> baseConfig = const {},
  }) async {
    if (previousPathOrUrl != null && previousPathOrUrl.trim().isNotEmpty) {
      await SupabaseService.instance.deleteStorageObject(
        previousPathOrUrl,
        bucket: 'app-assets',
      );
      AppStorageImage.invalidateCache(previousPathOrUrl);
    }

    return _persistConfigField(
      ref: ref,
      tenantId: tenantId,
      configKey: configKey,
      value: '',
      baseConfig: baseConfig,
    );
  }

  static Future<Map<String, dynamic>> saveUrl({
    required WidgetRef ref,
    required String tenantId,
    required String configKey,
    required String url,
    String? previousPathOrUrl,
    Map<String, dynamic> baseConfig = const {},
  }) async {
    final trimmed = url.trim();
    if (previousPathOrUrl != null &&
        previousPathOrUrl.trim().isNotEmpty &&
        previousPathOrUrl.trim() != trimmed) {
      await SupabaseService.instance.deleteStorageObject(
        previousPathOrUrl,
        bucket: 'app-assets',
      );
      AppStorageImage.invalidateCache(previousPathOrUrl);
    }

    return _persistConfigField(
      ref: ref,
      tenantId: tenantId,
      configKey: configKey,
      value: trimmed,
      baseConfig: baseConfig,
    );
  }

  static Future<Map<String, dynamic>> _persistConfigField({
    required WidgetRef ref,
    required String tenantId,
    required String configKey,
    required String value,
    required Map<String, dynamic> baseConfig,
  }) async {
    final client = SupabaseService.instance.client;
    Map<String, dynamic> latestRemote = {};
    try {
      final row = await client
          .from('tenants')
          .select('config')
          .eq('id', tenantId)
          .maybeSingle();
      if (row != null && row['config'] is Map) {
        latestRemote = Map<String, dynamic>.from(row['config'] as Map);
      }
    } catch (_) {}

    final serverNow = await ServerTimeService.instance.getServerNowUtcIso();
    final providerCfg = ref.read(tenantProvider).tenant?.config ?? const {};
    final mergedConfig = <String, dynamic>{
      ...providerCfg,
      ...baseConfig,
      ...latestRemote,
      configKey: value,
      'updated_at': serverNow,
    };

    await client
        .from('tenants')
        .update({'config': mergedConfig})
        .eq('id', tenantId);

    ref.read(tenantProvider.notifier).applyLocalProfileUpdate(config: mergedConfig);
    await ref.read(tenantProvider.notifier).refreshTenant();
    return mergedConfig;
  }
}
