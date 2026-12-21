import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/cloudflare_r2_storage_transport.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/realtime_sync_service.dart';
import '../models/newspaper_clipping_model.dart';

final newspaperClippingsRepoProvider =
    Provider<NewspaperClippingsRepository>((ref) {
  return NewspaperClippingsRepository();
});

class NewspaperClippingsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId {
    final direct = _tenantId?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    try {
      final metaTenant = _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }
  String get _cacheKey => 'newspaper_clippings_$_resolvedTenantId';

  /// Strips R2/Supabase signed/public URL wrappers so DB always keeps the canonical storage key.
  static String normalizeStoragePathForDb(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';

    final r2Key = CloudflareR2MediaStorageTransport.tryExtractR2Key(trimmed);
    if (r2Key != null) return r2Key;

    for (final marker in const [
      '/storage/v1/object/sign/app-assets/',
      '/storage/v1/object/public/app-assets/',
    ]) {
      final idx = trimmed.indexOf(marker);
      if (idx != -1) {
        final rawPath = trimmed.substring(idx + marker.length).split('?').first;
        return Uri.decodeComponent(rawPath);
      }
    }
    if (trimmed.startsWith('app-assets/')) {
      return trimmed.substring('app-assets/'.length);
    }
    return trimmed;
  }

  static String _inferImageMimeType(XFile file) {
    final declared = (file.mimeType ?? '').trim().toLowerCase();
    if (declared.startsWith('image/')) return declared;
    final lower = file.name.trim().toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  /// Builds the `public.gallery` insert/update payload matching Web `GalleryService`.
  @visibleForTesting
  static Map<String, dynamic> buildClippingPayload(
    NewspaperClippingModel clipping, {
    String? tenantId,
    bool includeTenantId = true,
  }) {
    final effectiveTitle = clipping.title.trim().isNotEmpty
        ? clipping.title.trim()
        : clipping.titleMarathi.trim();
    final effectiveDesc = clipping.description.trim().isNotEmpty
        ? clipping.description.trim()
        : clipping.descriptionMarathi.trim();
    final effectiveSentiment = clipping.sentiment.trim().isNotEmpty
        ? clipping.sentiment.trim().toLowerCase()
        : 'positive';

    return {
      'title': effectiveTitle,
      'category': 'Newspaper',
      'image_url': normalizeStoragePathForDb(clipping.imageUrl),
      'description': effectiveDesc,
      'date': clipping.date.trim(),
      'sentiment': effectiveSentiment,
      if (includeTenantId && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  /// Uploads a clipping image to `app-assets/files/gallery/...` matching Web `GalleryService.uploadImage`.
  Future<String> uploadClippingImage(XFile file) async {
    final bytes = await file.readAsBytes();
    final fileName = file.name.trim().isNotEmpty
        ? file.name.trim()
        : 'clipping_${DateTime.now().millisecondsSinceEpoch}.jpg';
    return SupabaseService.instance.uploadBytes(
      bucket: 'app-assets',
      module: 'gallery',
      bytes: bytes,
      fileName: fileName,
      contentType: _inferImageMimeType(file),
    );
  }

  Future<NewspaperClippingModel> _toSignedClippingModel(
    Map<String, dynamic> rawMap,
  ) async {
    final map = Map<String, dynamic>.from(rawMap);
    final rawImg = map['image_url']?.toString() ?? '';
    if (rawImg.isNotEmpty) {
      map['image_url'] = await SupabaseService.instance.getSignedStorageUrl(
        rawImg,
        bucket: 'app-assets',
      );
    }
    return NewspaperClippingModel.fromJson(map);
  }

  Future<List<NewspaperClippingModel>> getClippings({
    String? sentiment,
    String? newspaper,
    String? query,
  }) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var dbQuery = _client.from('gallery').select('*').eq('category', 'Newspaper');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          dbQuery = dbQuery.eq('tenant_id', _tenantId!);
        }
        final res = await dbQuery.order('date', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      final rawList = response as List<dynamic>;

      final list = await Future.wait(
        rawList.map((item) => _toSignedClippingModel(Map<String, dynamic>.from(item as Map))),
      );

      var filtered = list;
      if (sentiment != null && sentiment.isNotEmpty && sentiment != 'all') {
        filtered = filtered
            .where((c) => c.sentiment.toLowerCase() == sentiment.toLowerCase())
            .toList();
      }
      if (newspaper != null && newspaper.isNotEmpty && newspaper != 'all') {
        filtered = filtered
            .where((c) => c.newspaper.toLowerCase() == newspaper.toLowerCase())
            .toList();
      }

      if (query != null && query.trim().isNotEmpty) {
        final q = query.trim().toLowerCase();
        filtered = filtered.where((c) {
          return c.title.toLowerCase().contains(q) ||
              c.titleMarathi.toLowerCase().contains(q) ||
              c.newspaper.toLowerCase().contains(q) ||
              c.description.toLowerCase().contains(q) ||
              c.descriptionMarathi.toLowerCase().contains(q);
        }).toList();
      }

      return filtered;
    } catch (_) {
      return [];
    }
  }

  Future<NewspaperClippingModel?> getClippingById(String id) async {
    try {
      var query = _client.from('gallery').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;

      return await _toSignedClippingModel(Map<String, dynamic>.from(response));
    } catch (_) {
      return null;
    }
  }

  Future<NewspaperClippingModel> addClipping(NewspaperClippingModel clipping) async {
    final payload = buildClippingPayload(
      clipping,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );

    final res = await _client.from('gallery').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['gallery']);
    return _toSignedClippingModel(Map<String, dynamic>.from(res));
  }

  Future<NewspaperClippingModel> updateClipping(NewspaperClippingModel clipping) async {
    final payload = buildClippingPayload(
      clipping,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );

    var query = _client.from('gallery').update(payload).eq('id', clipping.id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['gallery']);
    final storedPath = payload['image_url']?.toString() ?? '';
    final signedUrl = storedPath.isNotEmpty
        ? await SupabaseService.instance.getSignedStorageUrl(
            storedPath,
            bucket: 'app-assets',
          )
        : '';
    return clipping.copyWith(imageUrl: signedUrl);
  }

  Future<bool> deleteClipping(String id) async {
    try {
      var query = _client.from('gallery').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
      RealtimeSyncService.instance.notifyLocalMutation(const ['gallery']);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> getStatistics() async {
    final list = await getClippings();
    final total = list.length;
    final positive = list.where((c) => c.isPositive).length;
    final negative = list.where((c) => !c.isPositive).length;
    final positivePct = total > 0 ? ((positive / total) * 100).round() : 0;

    return {
      'total': total,
      'positive': positive,
      'negative': negative,
      'positivePct': positivePct,
    };
  }
}
