import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_config.dart';
import '../../data/models/tenant_model.dart';
import 'cloudflare_r2_storage_transport.dart';
import 'media_compression_service.dart';
import 'media_storage_service.dart';
import 'storage_cap_guard.dart';

class SupabaseService {
  SupabaseService._();

  static final SupabaseService instance = SupabaseService._();

  String? _activeTenantId = AppConfig.defaultTenantId;

  String? get activeTenantId {
    final direct = _activeTenantId?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final snap = TenantModel.activeTenantSnapshot?.id.trim();
    if (snap != null && snap.isNotEmpty) return snap;
    return null;
  }

  void setActiveTenant(String? tenantId) {
    final normalized = tenantId?.trim();
    _activeTenantId =
        (normalized != null && normalized.isNotEmpty) ? normalized : AppConfig.defaultTenantId;
  }

  void resetSession() {
    _activeTenantId = null;
    TenantModel.activeTenantSnapshot = null;
  }

  static SupabaseClient? _fallbackClient;
  static final StorageCapHttpClient _guardedHttpClient = StorageCapHttpClient();

  SupabaseClient get client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return _fallbackClient ??= SupabaseClient(
        AppConfig.supabaseUrl,
        AppConfig.supabaseAnonKey,
        httpClient: _guardedHttpClient,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
    }
  }

  static Future<void> initialize() async {
    await StorageCapGuard.instance.init();
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      // ignore: deprecated_member_use
      anonKey: AppConfig.supabaseAnonKey,
      httpClient: _guardedHttpClient,
    );
    StorageCapGuard.instance.refreshUsageInBackground();
  }

  /// Resolves a stored storage path or URL to a valid loadable URL
  /// Mirrors web version's SecureStorageService.getUrl
  String resolveStorageUrl(String? pathOrUrl, {String bucket = 'app-assets'}) {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return '';
    final clean = pathOrUrl.trim();
    if (CloudflareR2MediaStorageTransport.isR2Key(clean)) {
      if (AppConfig.r2PublicBaseUrl.isNotEmpty) {
        final base = AppConfig.r2PublicBaseUrl.replaceAll(RegExp(r'/+$'), '');
        return '$base/${CloudflareR2MediaStorageTransport.stripScheme(clean)}';
      }
      return clean;
    }
    if (clean.startsWith('http://') ||
        clean.startsWith('https://') ||
        clean.startsWith('data:') ||
        clean.startsWith('blob:')) {
      return clean;
    }

    try {
      String targetBucket = bucket;
      String targetPath = clean;

      // Strip leading slashes
      while (targetPath.startsWith('/')) {
        targetPath = targetPath.substring(1);
      }

      // Automatically identify bucket prefix if embedded in the path
      if (targetPath.startsWith('documents/')) {
        targetBucket = 'documents';
        targetPath = targetPath.substring('documents/'.length);
      } else if (targetPath.startsWith('app-assets/')) {
        targetBucket = 'app-assets';
        targetPath = targetPath.substring('app-assets/'.length);
      } else if (targetPath.contains('complaints/') || targetPath.contains('letters/')) {
        targetBucket = 'documents';
      }

      return client.storage.from(targetBucket).getPublicUrl(targetPath);
    } catch (_) {
      return clean;
    }
  }

  static final Map<String, ({String url, DateTime expiresAt})> _signedUrlCache = {};

  /// Asynchronously creates a signed URL for private buckets (e.g. 'documents')
  /// Mirrors web version's SecureStorageService.getUrl
  Future<String> getSignedStorageUrl(
    String? pathOrUrl, {
    String bucket = 'documents',
    int expiresInSeconds = 3600,
  }) async {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return '';
    String clean = pathOrUrl.trim();

    // 0. Route Cloudflare R2 keys (`r2://...`) through r2-storage presigned URLs
    if (CloudflareR2MediaStorageTransport.isR2Key(clean)) {
      try {
        return await CloudflareR2MediaStorageTransport.instance.getSignedUrl(
          clean,
          expiresInSeconds: expiresInSeconds,
        );
      } catch (_) {
        return resolveStorageUrl(clean, bucket: bucket);
      }
    }

    // 1. If it is already a signed URL with active token, return directly
    if ((clean.contains('/object/sign/') && clean.contains('token=')) ||
        clean.contains('X-Amz-Signature=')) {
      return clean;
    }

    final cacheKey = '$bucket::$clean';
    final cached = _signedUrlCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.url;
    }

    // 2. If it is a public URL pointing to Supabase storage, extract bucket & path
    if (clean.contains('/storage/v1/object/public/')) {
      final parts = clean.split('/storage/v1/object/public/');
      if (parts.length > 1) {
        final afterPublic = parts[1].split('?').first;
        final slashIndex = afterPublic.indexOf('/');
        if (slashIndex != -1) {
          bucket = afterPublic.substring(0, slashIndex);
          clean = afterPublic.substring(slashIndex + 1);
        } else {
          clean = afterPublic;
        }
      }
    } else if (clean.startsWith('http://') ||
        clean.startsWith('https://') ||
        clean.startsWith('data:') ||
        clean.startsWith('blob:')) {
      // Non-Supabase external URL (e.g. external CDN or blob)
      return clean;
    }

    // 3. Clean path: remove query parameters and slashes
    String targetPath = clean.split('?').first;
    while (targetPath.startsWith('/')) {
      targetPath = targetPath.substring(1);
    }
    if (targetPath.startsWith('public/')) {
      targetPath = targetPath.substring('public/'.length);
    }
    if (targetPath.startsWith('documents/')) {
      bucket = 'documents';
      targetPath = targetPath.substring('documents/'.length);
    } else if (targetPath.startsWith('app-assets/')) {
      bucket = 'app-assets';
      targetPath = targetPath.substring('app-assets/'.length);
    } else if (targetPath.contains('/files/gallery/') ||
        targetPath.startsWith('files/gallery/') ||
        targetPath.contains('/files/profile/') ||
        targetPath.startsWith('files/profile/') ||
        targetPath.contains('/branding/') ||
        targetPath.startsWith('branding/')) {
      bucket = 'app-assets';
    } else if (targetPath.contains('/files/complaints/') ||
        targetPath.contains('/files/letters/') ||
        targetPath.startsWith('complaints/') ||
        targetPath.startsWith('letters/')) {
      bucket = 'documents';
    }

    final tenant = activeTenantId ?? AppConfig.defaultTenantId;

    // 4. Build candidate paths to test
    final candidates = <String>[];
    void addCandidate(String c) {
      final trimmed = c.trim();
      if (trimmed.isNotEmpty && !candidates.contains(trimmed)) {
        candidates.add(trimmed);
      }
    }

    addCandidate(targetPath);
    if (!targetPath.contains('/')) {
      // Bare filename e.g. "1000068947.jpg"
      addCandidate('$tenant/files/complaints/$targetPath');
      addCandidate('$tenant/complaints/$targetPath');
      addCandidate('$tenant/$targetPath');
      addCandidate('files/complaints/$targetPath');
      addCandidate('complaints/$targetPath');
      addCandidate('default/files/complaints/$targetPath');
      addCandidate('default/complaints/$targetPath');
    } else if (!targetPath.startsWith(tenant) && !targetPath.startsWith('default')) {
      addCandidate('$tenant/$targetPath');
    }

    // 5. Try signing with Supabase client across candidate paths and buckets
    final bucketsToTry = [bucket, bucket == 'documents' ? 'app-assets' : 'documents'];
    for (final b in bucketsToTry) {
      for (final c in candidates) {
        try {
          final signed = await client.storage.from(b).createSignedUrl(c, expiresInSeconds);
          if (signed.isNotEmpty) {
            final full = signed.startsWith('http') ? signed : '${AppConfig.supabaseUrl}/storage/v1$signed';
            final ttl = expiresInSeconds > 120 ? expiresInSeconds - 120 : 60;
            _signedUrlCache[cacheKey] = (
              url: full,
              expiresAt: DateTime.now().add(Duration(seconds: ttl)),
            );
            return full;
          }
        } catch (_) {}
      }
    }

    // 6. Direct HTTP fallback using anonKey in case client auth session is null/expired
    for (final b in bucketsToTry) {
      for (final c in candidates) {
        try {
          StorageCapGuard.instance.assertAllowed();
          final uri = Uri.parse('${AppConfig.supabaseUrl}/storage/v1/object/sign/$b/$c');
          final response = await _guardedHttpClient.post(
            uri,
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'expiresIn': expiresInSeconds}),
          );
          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            final signedUrl = data['signedURL'] ?? data['signedUrl'];
            if (signedUrl != null) {
              final str = signedUrl.toString();
              final full = str.startsWith('http') ? str : '${AppConfig.supabaseUrl}/storage/v1$str';
              final ttl = expiresInSeconds > 120 ? expiresInSeconds - 120 : 60;
              _signedUrlCache[cacheKey] = (
                url: full,
                expiresAt: DateTime.now().add(Duration(seconds: ttl)),
              );
              return full;
            }
          }
        } catch (_) {}
      }
    }

    // 7. If everything failed, fallback to public URL (transitional)
    return resolveStorageUrl(pathOrUrl, bucket: bucket);
  }

  /// Sanitizes a filename into an ASCII-safe storage object segment.
  static String sanitizeStorageFileName(String rawName, {String fallbackExt = 'bin'}) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      return 'file.$fallbackExt';
    }
    final sanitized = trimmed
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return sanitized.isEmpty ? 'file.$fallbackExt' : sanitized;
  }

  /// Cross-platform compressed binary upload (works on Android, iOS, Windows Desktop, and Flutter Web).
  Future<String> uploadBytes({
    required String bucket,
    required String module,
    required Uint8List bytes,
    required String fileName,
    String? contentType,
    String? customFileName,
    bool upsert = true,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) async {
    final metaTenant = client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
    final tenant = (activeTenantId != null && activeTenantId!.trim().isNotEmpty)
        ? activeTenantId!.trim()
        : (metaTenant != null && metaTenant.isNotEmpty)
            ? metaTenant
            : AppConfig.defaultTenantId;

    final result = await MediaStorageService.instance.uploadBytes(
      bytes: bytes,
      fileName: fileName,
      module: module,
      bucket: bucket,
      tenantId: tenant,
      customFileName: customFileName,
      upsert: upsert,
      compressionConfig: compressionConfig,
    );
    return result.storageKey;
  }

  /// Compresses and uploads a local file to tenant-isolated storage path
  /// Mirrors web version's SecureStorageService.uploadFile
  Future<String> uploadFile({
    required String bucket,
    required String module,
    required File file,
    String? customFileName,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) async {
    final metaTenant = client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
    final tenant = (activeTenantId != null && activeTenantId!.trim().isNotEmpty)
        ? activeTenantId!.trim()
        : (metaTenant != null && metaTenant.isNotEmpty)
            ? metaTenant
            : AppConfig.defaultTenantId;

    final result = await MediaStorageService.instance.uploadFile(
      file: file,
      module: module,
      bucket: bucket,
      tenantId: tenant,
      customFileName: customFileName,
      compressionConfig: compressionConfig,
    );
    return result.storageKey;
  }

  /// Cross-platform compressed upload from an [XFile] (Mobile, Web, Desktop).
  Future<StoredMediaReference> uploadXFile({
    required XFile xFile,
    required String module,
    String bucket = 'documents',
    String? customFileName,
    bool upsert = false,
    bool returnSignedUrl = false,
    CompressionConfig compressionConfig = const CompressionConfig(),
  }) {
    final metaTenant = client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
    final tenant = (activeTenantId != null && activeTenantId!.trim().isNotEmpty)
        ? activeTenantId!.trim()
        : (metaTenant != null && metaTenant.isNotEmpty)
            ? metaTenant
            : AppConfig.defaultTenantId;

    return MediaStorageService.instance.uploadXFile(
      xFile: xFile,
      module: module,
      bucket: bucket,
      tenantId: tenant,
      customFileName: customFileName,
      upsert: upsert,
      returnSignedUrl: returnSignedUrl,
      compressionConfig: compressionConfig,
    );
  }

  /// Best-effort deletion of a stored object in Cloudflare R2 or Supabase Storage.
  /// Accepts an `r2://...` key, an R2 URL, a relative storage path, or a Supabase URL.
  Future<void> deleteStorageObject(
    String? pathOrUrl, {
    String bucket = 'app-assets',
  }) async {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return;
    final clean = pathOrUrl.trim();
    if (clean.startsWith('data:') ||
        clean.startsWith('blob:') ||
        clean.startsWith('file:')) {
      return;
    }

    final r2Key = CloudflareR2MediaStorageTransport.tryExtractR2Key(clean);
    if (r2Key != null) {
      try {
        await CloudflareR2MediaStorageTransport.instance.deleteObject(r2Key);
      } catch (_) {}
      return;
    }

    String targetBucket = bucket;
    String targetPath = clean;

    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      final parsed = Uri.tryParse(clean);
      if (parsed == null) return;
      final marker = '/storage/v1/object/';
      final idx = parsed.path.indexOf(marker);
      if (idx == -1) return;
      final remainder = parsed.path.substring(idx + marker.length);
      final parts = remainder.split('/').where((s) => s.isNotEmpty).toList();
      // Expected: [mode (public|sign|authenticated), bucket, ...pathSegments]
      if (parts.length < 3) return;
      targetBucket = Uri.decodeComponent(parts[1]);
      targetPath = parts.sublist(2).map(Uri.decodeComponent).join('/');
    } else {
      while (targetPath.startsWith('/')) {
        targetPath = targetPath.substring(1);
      }
      if (targetPath.startsWith('documents/')) {
        targetBucket = 'documents';
        targetPath = targetPath.substring('documents/'.length);
      } else if (targetPath.startsWith('app-assets/')) {
        targetBucket = 'app-assets';
        targetPath = targetPath.substring('app-assets/'.length);
      } else if (targetPath.contains('/files/complaints/') ||
          targetPath.contains('/files/letters/') ||
          targetPath.startsWith('complaints/') ||
          targetPath.startsWith('letters/')) {
        targetBucket = 'documents';
      } else if (targetPath.contains('/files/gallery/') ||
          targetPath.startsWith('files/gallery/') ||
          targetPath.contains('/files/profile/') ||
          targetPath.startsWith('files/profile/') ||
          targetPath.contains('/branding/') ||
          targetPath.startsWith('branding/')) {
        targetBucket = 'app-assets';
      }
    }

    if (targetPath.isEmpty) return;
    try {
      await client.storage.from(targetBucket).remove([targetPath]);
    } catch (_) {
      // Best-effort cleanup matching web ProfileSettings behavior.
    }
  }
}
