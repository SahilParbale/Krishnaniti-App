import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/baileys_bot_service.dart';
import '../../core/services/supabase_service.dart';
import 'tenant_provider.dart';

class BaileysBotNotifier extends Notifier<BaileysBotState> {
  final BaileysBotService _service = BaileysBotService.instance;
  bool _listenerAttached = false;

  @override
  BaileysBotState build() {
    if (!_listenerAttached) {
      _listenerAttached = true;
      _service.addListener(_handleServiceUpdate);
      ref.onDispose(() {
        _service.removeListener(_handleServiceUpdate);
      });
    }

    final tenantId = ref.watch(
      tenantProvider.select((s) => s.tenant?.id),
    );
    final effectiveTenant =
        (tenantId != null && tenantId.isNotEmpty)
            ? tenantId
            : SupabaseService.instance.activeTenantId;

    if (effectiveTenant != null && effectiveTenant.isNotEmpty) {
      Future.microtask(() => _service.syncTenant(effectiveTenant));
    }

    return _service.state;
  }

  void _handleServiceUpdate() {
    state = _service.state;
  }

  Future<bool> startDesktopSession() =>
      _service.startDesktopSession(state.tenantId);

  Future<bool> logoutDesktopSession() =>
      _service.logoutDesktopSession(state.tenantId);

  Future<void> refreshConnection() {
    final tid = state.tenantId ?? SupabaseService.instance.activeTenantId;
    return _service.syncTenant(tid);
  }
}

final baileysBotProvider =
    NotifierProvider<BaileysBotNotifier, BaileysBotState>(
  BaileysBotNotifier.new,
);

