import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/baileys_bot_service.dart';
import 'auth_provider.dart';
import 'tenant_provider.dart';

class BaileysBotNotifier extends Notifier<BaileysBotState> {
  final BaileysBotService _service = BaileysBotService.instance;
  bool _listenerAttached = false;

  /// Resolves ONLY the currently authenticated user's synced tenant ID,
  /// matching Nagarsevak-Managment's TenantContext (`useTenant().tenantId`).
  /// Never falls back to `defaultTenantId` while a tenant switch/load is pending.
  String? _resolveTenantId() {
    final user = ref.read(currentUserProvider);
    final tenantState = ref.read(tenantProvider);
    if (user == null ||
        tenantState.isLoading ||
        tenantState.lastFetchedUserId != user.id) {
      return null;
    }
    final fromProvider = tenantState.tenant?.id.trim();
    if (fromProvider != null && fromProvider.isNotEmpty) {
      return fromProvider;
    }
    final fromUser = user.tenantId?.trim();
    if (fromUser != null && fromUser.isNotEmpty) {
      return fromUser;
    }
    return null;
  }

  @override
  BaileysBotState build() {
    if (!_listenerAttached) {
      _listenerAttached = true;
      _service.addListener(_handleServiceUpdate);
      ref.onDispose(() {
        _service.removeListener(_handleServiceUpdate);
      });
    }

    final user = ref.watch(currentUserProvider);
    final tenantState = ref.watch(tenantProvider);

    if (user == null) {
      Future.microtask(_service.disconnect);
      return const BaileysBotState();
    }

    final isReadyForUser = !tenantState.isLoading &&
        tenantState.lastFetchedUserId == user.id &&
        tenantState.tenant != null &&
        tenantState.tenant!.id.trim().isNotEmpty;

    if (isReadyForUser) {
      final effectiveTenant = tenantState.tenant!.id.trim();
      Future.microtask(() => _service.syncTenant(effectiveTenant));
    }

    return _service.state;
  }

  void _handleServiceUpdate() {
    state = _service.state;
  }

  void setDashboardActive(bool active) => _service.setDashboardActive(active);

  Future<bool> startDesktopSession([String? explicitTenantId]) async {
    final target = explicitTenantId?.trim().isNotEmpty == true
        ? explicitTenantId!.trim()
        : _resolveTenantId();
    if (target == null || target.isEmpty) return false;
    return _service.startDesktopSession(target);
  }

  Future<bool> resetAndStartDesktopSession([String? explicitTenantId]) async {
    final target = explicitTenantId?.trim().isNotEmpty == true
        ? explicitTenantId!.trim()
        : _resolveTenantId();
    if (target == null || target.isEmpty) return false;
    return _service.resetAndStartDesktopSession(target);
  }

  Future<bool> logoutDesktopSession([String? explicitTenantId]) async {
    final target = explicitTenantId?.trim().isNotEmpty == true
        ? explicitTenantId!.trim()
        : _resolveTenantId();
    if (target == null || target.isEmpty) return false;
    return _service.logoutDesktopSession(target);
  }

  Future<void> refreshConnection() async {
    final target = _resolveTenantId();
    if (target == null || target.isEmpty) return;
    await _service.syncTenant(target);
  }
}

final baileysBotProvider =
    NotifierProvider<BaileysBotNotifier, BaileysBotState>(
  BaileysBotNotifier.new,
);

