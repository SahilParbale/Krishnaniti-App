import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/delta_sync_cache.dart';
import '../models/newspaper_clipping_model.dart';

final newspaperClippingsRepoProvider =
    Provider<NewspaperClippingsRepository>((ref) {
  return NewspaperClippingsRepository();
});

class NewspaperClippingsRepository {
  final SupabaseClient _client = SupabaseService.instance.client;
  String? get _tenantId => SupabaseService.instance.activeTenantId;
  String get _resolvedTenantId =>
      (_tenantId != null && _tenantId!.trim().isNotEmpty)
          ? _tenantId!.trim()
          : AppConfig.defaultTenantId;
  String get _cacheKey => 'newspaper_clippings_$_resolvedTenantId';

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
      'image_url': clipping.imageUrl.trim(),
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
    );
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

      final List<NewspaperClippingModel> list = [];
      for (final item in rawList) {
        final map = Map<String, dynamic>.from(item as Map);
        final rawImg = map['image_url']?.toString() ?? '';
        if (rawImg.isNotEmpty) {
          map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
        }
        list.add(NewspaperClippingModel.fromJson(map));
      }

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

      final map = Map<String, dynamic>.from(response);
      final rawImg = map['image_url']?.toString() ?? '';
      if (rawImg.isNotEmpty) {
        map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
      }
      return NewspaperClippingModel.fromJson(map);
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
    final map = Map<String, dynamic>.from(res);
    final rawImg = map['image_url']?.toString() ?? '';
    if (rawImg.isNotEmpty) {
      map['image_url'] = SupabaseService.instance.resolveStorageUrl(rawImg);
    }
    return NewspaperClippingModel.fromJson(map);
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
    return clipping;
  }

  Future<bool> deleteClipping(String id) async {
    try {
      var query = _client.from('gallery').delete().eq('id', id);
      if (_tenantId != null && _tenantId!.isNotEmpty) {
        query = query.eq('tenant_id', _tenantId!);
      }
      await query;
      await DeltaSyncCache.clear(_cacheKey);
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
