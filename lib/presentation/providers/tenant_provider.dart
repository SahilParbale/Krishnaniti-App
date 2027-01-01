import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_config.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/realtime_sync_service.dart';
import '../../core/services/supabase_service.dart';
import '../../core/utils/feature_matrix.dart';
import '../../data/models/tenant_model.dart';
import '../../data/repositories/tenant_repository.dart';
import 'auth_provider.dart';

final tenantRepositoryProvider = Provider<TenantRepository>((ref) {
  return TenantRepository();
});

class TenantState {
  final TenantModel? tenant;
  final Map<String, bool> featureOverrides;
  final bool isLoading;
  final bool featureAccessReady;
  final String? lastFetchedUserId;

  const TenantState({
    this.tenant,
    this.featureOverrides = const {},
    this.isLoading = true,
    this.featureAccessReady = false,
    this.lastFetchedUserId,
  });

  TenantState copyWith({
    TenantModel? tenant,
    Map<String, bool>? featureOverrides,
    bool? isLoading,
    bool? featureAccessReady,
    String? lastFetchedUserId,
  }) {
    return TenantState(
      tenant: tenant ?? this.tenant,
      featureOverrides: featureOverrides ?? this.featureOverrides,
      isLoading: isLoading ?? this.isLoading,
      featureAccessReady: featureAccessReady ?? this.featureAccessReady,
      lastFetchedUserId: lastFetchedUserId ?? this.lastFetchedUserId,
    );
  }

  String get tier => tenant?.tier ?? 'nagarsevak';
  String get plan => tenant?.plan ?? 'basic';
  bool get isNagarsevak => tier == 'nagarsevak';
  bool get isAmdar => tier == 'amdar';
  bool get isKhasdar => tier == 'khasdar';
  bool get isMinister => tier == 'minister';

  /// Evaluates feature access matching web TenantContext.tsx hasFeature exactly
  bool hasFeature(String featureKey) {
    if (!featureAccessReady) {
      return false;
    }
    if (featureOverrides.containsKey(featureKey)) {
      return featureOverrides[featureKey]!;
    }
    return FeatureMatrix.checkFeatureAccess(featureKey, plan);
  }
}

class TenantNotifier extends Notifier<TenantState> {
  StreamSubscription<String>? _tenantSyncSub;

  @override
  TenantState build() {
    ref.onDispose(() {
      _tenantSyncSub?.cancel();
      _tenantSyncSub = null;
    });
    _tenantSyncSub ??= RealtimeSyncService.instance.listen(
      const ['tenants', 'tenant_feature_overrides'],
      () {
        final user = ref.read(currentUserProvider);
        if (user != null) {
          _loadTenant(user.id, user.email, user.tenantId, silent: true);
        }
      },
    );
    // Re-fetch when current user profile changes
    final user = ref.watch(currentUserProvider);
    Future.microtask(() => _loadTenant(user?.id, user?.email, user?.tenantId));
    return const TenantState(isLoading: true, featureAccessReady: false);
  }

  Future<void> _loadTenant(
    String? userId,
    String? email,
    String? assignedTenantId, {
    bool silent = false,
  }) async {
    if (!silent) {
      state = state.copyWith(isLoading: true, featureAccessReady: false);
    }
    final repo = ref.read(tenantRepositoryProvider);

    try {
      String? targetTenantId;

      if (assignedTenantId != null && assignedTenantId.isNotEmpty) {
        targetTenantId = assignedTenantId;
      }

      if (targetTenantId == null && userId != null) {
        targetTenantId = await repo.getTenantIdForUser(userId);
      }

      targetTenantId ??= SupabaseService.instance.activeTenantId ?? AppConfig.defaultTenantId;

      TenantModel? tenant;
      if (targetTenantId.isNotEmpty) {
        tenant = await repo.getTenantById(targetTenantId);
      }

      tenant ??= await repo.getFallbackTenant();

      Map<String, bool> overrides = const {};
      final previousTenantId = state.tenant?.id;
      if (tenant != null) {
        overrides = await repo.getFeatureOverrides(tenant.id);
        SupabaseService.instance.setActiveTenant(tenant.id);
        if (userId != null) {
          RealtimeSyncService.instance.startForTenant(tenant.id);
          final tenantChanged =
              previousTenantId != null && previousTenantId != tenant.id;
          TenantModel.activeTenantSnapshot = tenant;
          if (!silent || tenantChanged) {
            RealtimeSyncService.instance.notifyTenantReady(
              tenant.id,
              tenantChanged: tenantChanged,
            );
          }
        }
      } else {
        RealtimeSyncService.instance.stop();
      }

      TenantModel.activeTenantSnapshot = tenant;
      state = TenantState(
        tenant: tenant,
        featureOverrides: overrides,
        isLoading: false,
        featureAccessReady: true,
        lastFetchedUserId: userId,
      );
    } catch (_) {
      final fallback = await repo.getFallbackTenant();
      TenantModel.activeTenantSnapshot = fallback;
      state = TenantState(
        tenant: fallback,
        featureOverrides: const {},
        isLoading: false,
        featureAccessReady: true,
        lastFetchedUserId: userId,
      );
    }
  }

  /// Applies updated profile fields immediately in memory so all UI screens,
  /// drawers, sidebars, and report generators reflect changes right away.
  void applyLocalProfileUpdate({
    String? name,
    required Map<String, dynamic> config,
  }) {
    final current = state.tenant;
    if (current == null) return;
    final next = current.copyWith(
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : current.name,
      config: Map<String, dynamic>.from(config),
    );
    TenantModel.activeTenantSnapshot = next;
    state = state.copyWith(tenant: next);
  }

  Future<void> refreshTenant() async {
    final user = ref.read(currentUserProvider);
    await _loadTenant(user?.id, user?.email, user?.tenantId);
  }
}

final tenantProvider = NotifierProvider<TenantNotifier, TenantState>(TenantNotifier.new);

/// Active political tier for the current session:
/// `'nagarsevak' | 'amdar' | 'khasdar' | 'minister'`.
final activeTierProvider = Provider<String>((ref) {
  final user = ref.watch(currentUserProvider);
  final tenantState = ref.watch(tenantProvider);
  final portalRole = ref.watch(authRepositoryProvider).activePortalRole?.toLowerCase().trim() ?? '';

  if (user == null) {
    AppTranslations.setAmdarMode(false);
    return 'nagarsevak';
  }

  final userRole = user.role.toLowerCase().trim();
  final tenantTier = tenantState.tier.toLowerCase().trim();
  final subdomain = tenantState.tenant?.subdomain.toLowerCase().trim() ?? '';

  String resolvedTier = 'nagarsevak';
  if (portalRole == 'amdar' ||
      userRole == 'amdar' ||
      tenantTier == 'amdar' ||
      subdomain == 'amdar' ||
      subdomain == 'amadar') {
    resolvedTier = 'amdar';
  } else if (portalRole == 'khasdar' || userRole == 'khasdar' || tenantTier == 'khasdar' || subdomain == 'khasdar') {
    resolvedTier = 'khasdar';
  } else if (portalRole == 'minister' || userRole == 'minister' || tenantTier == 'minister' || subdomain == 'minister') {
    resolvedTier = 'minister';
  }

  TenantModel.activeTenantSnapshot = tenantState.tenant;
  TenantModel.activeTierSnapshot = resolvedTier;
  AppTranslations.setAmdarMode(resolvedTier == 'amdar');
  return resolvedTier;
});

/// True whenever the active session or tenant corresponds to the Amdar role/tier.
/// Nagarsevak and other non-Amdar sessions always return false here.
final isAmdarProvider = Provider<bool>((ref) {
  return ref.watch(activeTierProvider) == 'amdar';
});
