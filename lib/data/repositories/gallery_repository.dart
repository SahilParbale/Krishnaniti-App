import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/delta_sync_cache.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../models/gallery_model.dart';
import 'newspaper_clippings_repository.dart';

class GalleryRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId {
    final direct = _tenantId?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    try {
      final metaTenant =
          _client.auth.currentUser?.userMetadata?['tenant_id']?.toString().trim();
      if (metaTenant != null && metaTenant.isNotEmpty) return metaTenant;
    } catch (_) {}
    return AppConfig.defaultTenantId;
  }

  String get _cacheKey => 'gallery_$_resolvedTenantId';

  final Set<String> _localFavorites = {};
  final Map<String, int> _localViews = {};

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
  static Map<String, dynamic> buildGalleryPayload(
    GalleryItemModel item, {
    String? tenantId,
    bool includeTenantId = true,
  }) {
    final effectiveTitle = item.title.trim().isNotEmpty
        ? item.title.trim()
        : item.titleMr.trim();
    final effectiveDesc = item.description.trim().isNotEmpty
        ? item.description.trim()
        : item.descriptionMr.trim();
    return {
      'title': effectiveTitle,
      'category': item.displayCategoryId,
      'image_url':
          NewspaperClippingsRepository.normalizeStoragePathForDb(item.imageUrl),
      'description': effectiveDesc,
      'date': item.date.toIso8601String().split('T').first,
      if (includeTenantId && tenantId != null && tenantId.trim().isNotEmpty)
        'tenant_id': tenantId.trim(),
    };
  }

  /// Uploads a gallery photo to `app-assets/files/gallery/...` matching Web `GalleryService.uploadImage`.
  Future<String> uploadGalleryImage(XFile file) async {
    final bytes = await file.readAsBytes();
    final fileName = file.name.trim().isNotEmpty
        ? file.name.trim()
        : 'gallery_${DateTime.now().millisecondsSinceEpoch}.jpg';
    return SupabaseService.instance.uploadBytes(
      bucket: 'app-assets',
      module: 'gallery',
      bytes: bytes,
      fileName: fileName,
      contentType: _inferImageMimeType(file),
    );
  }

  Future<GalleryItemModel> _toSignedGalleryModel(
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
    final id = map['id']?.toString() ?? '';
    final model = GalleryItemModel.fromJson(map);
    return model.copyWith(
      isFavorite: _localFavorites.contains(id) ? true : model.isFavorite,
      viewsCount: model.viewsCount + (_localViews[id] ?? 0),
    );
  }

  Future<List<GalleryItemModel>> getGalleryItems({GalleryCategory? category}) async {
    List<Map<String, dynamic>> rawRows;
    try {
      var query = _client.from('gallery').select('*').neq('category', 'Newspaper');
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      } else {
        query = query.eq('tenant_id', _resolvedTenantId);
      }
      final res = await query.order('date', ascending: false);
      rawRows = (res as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      await DeltaSyncCache.clear(_cacheKey);
      await DeltaSyncCache.mergeAndSave(
        _cacheKey,
        const [],
        rawRows,
        updatedField: 'created_at',
      );
    } catch (_) {
      final cached = await DeltaSyncCache.load(_cacheKey);
      rawRows = cached.rows;
    }

    final nonNewspaperRows = rawRows.where(
      (row) => (row['category']?.toString() ?? '').toLowerCase() != 'newspaper',
    );
    final items = await Future.wait(nonNewspaperRows.map(_toSignedGalleryModel));
    if (category == null) return items;
    return items.where((model) => model.category == category).toList();
  }

  Future<GalleryItemModel?> getGalleryItemById(String id) async {
    try {
      var query = _client.from('gallery').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;
      return await _toSignedGalleryModel(Map<String, dynamic>.from(response));
    } catch (_) {
      return null;
    }
  }

  Future<GalleryItemModel> addGalleryItem(GalleryItemModel item) async {
    final payload = buildGalleryPayload(
      item,
      tenantId: _resolvedTenantId,
      includeTenantId: true,
    );
    final res = await _client.from('gallery').insert(payload).select().single();
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['gallery']);
    return _toSignedGalleryModel(Map<String, dynamic>.from(res));
  }

  Future<GalleryItemModel> updateGalleryItem(GalleryItemModel item) async {
    final payload = buildGalleryPayload(
      item,
      tenantId: _resolvedTenantId,
      includeTenantId: false,
    );
    var query = _client.from('gallery').update(payload).eq('id', item.id);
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
    return item.copyWith(imageUrl: signedUrl);
  }

  Future<void> deleteGalleryItem(String id) async {
    var query = _client.from('gallery').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
    RealtimeSyncService.instance.notifyLocalMutation(const ['gallery']);
  }

  Future<bool> toggleFavorite(String id) async {
    if (_localFavorites.contains(id)) {
      _localFavorites.remove(id);
      return false;
    } else {
      _localFavorites.add(id);
      return true;
    }
  }

  void incrementViews(String id) {
    _localViews[id] = (_localViews[id] ?? 0) + 1;
  }
}

final galleryRepoProvider = Provider<GalleryRepository>((ref) {
  return GalleryRepository();
});
