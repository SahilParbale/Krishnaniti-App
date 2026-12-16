import 'dart:async';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/gallery_model.dart';

class GalleryRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'gallery_$_resolvedTenantId';

  final Set<String> _localFavorites = {};
  final Map<String, int> _localViews = {};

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
      'image_url': item.imageUrl.trim(),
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
    );
  }

  Future<List<GalleryItemModel>> getGalleryItems({GalleryCategory? category}) async {
    try {
      final response = await DeltaSyncCache.sync(_cacheKey, (_) async {
        var query = _client.from('gallery').select('*').neq('category', 'Newspaper');
        if (_tenantId != null && _tenantId!.isNotEmpty) {
          query = query.eq('tenant_id', _tenantId!);
        }
        final res = await query.order('date', ascending: false);
        return (res as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
      final rawList = response as List<dynamic>;

      final List<GalleryItemModel> items = [];
      for (final item in rawList) {
        final map = Map<String, dynamic>.from(item as Map);
        if ((map['category']?.toString() ?? '').toLowerCase() == 'newspaper') {
          continue;
        }
        final rawImg = map['image_url']?.toString() ?? '';
        if (rawImg.isNotEmpty) {
          map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
        }
        final id = map['id']?.toString() ?? '';
        final model = GalleryItemModel.fromJson(map);
        if (category != null && model.category != category) {
          continue;
        }
        items.add(model.copyWith(
          isFavorite: _localFavorites.contains(id) ? true : model.isFavorite,
          viewsCount: model.viewsCount + (_localViews[id] ?? 0),
        ));
      }

      return items;
    } catch (_) {
      return [];
    }
  }

  Future<GalleryItemModel?> getGalleryItemById(String id) async {
    try {
      var query = _client.from('gallery').select('*').eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      final response = await query.maybeSingle();
      if (response == null) return null;

      final map = Map<String, dynamic>.from(response);
      final rawImg = map['image_url']?.toString() ?? '';
      if (rawImg.isNotEmpty) {
        map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
      }
      return GalleryItemModel.fromJson(map);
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
    final map = Map<String, dynamic>.from(res);
    final rawImg = map['image_url']?.toString() ?? '';
    if (rawImg.isNotEmpty) {
      map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
    }
    return GalleryItemModel.fromJson(map);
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
    return item;
  }

  Future<void> deleteGalleryItem(String id) async {
    var query = _client.from('gallery').delete().eq('id', id);
    if (_tenantId != null && _tenantId!.isNotEmpty) {
      query = query.eq('tenant_id', _tenantId!);
    }
    await query;
    await DeltaSyncCache.clear(_cacheKey);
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
