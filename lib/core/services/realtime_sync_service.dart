import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'delta_sync_cache.dart';
import 'supabase_service.dart';

/// Centralized cross-device Supabase Realtime sync coordinator.
///
/// Subscribes on **all** platforms (Android, iOS, Windows/macOS/Linux Desktop,
/// and Web/Chrome) to tenant-scoped `postgres_changes` events, and coordinates:
///  1. Live WebSocket `postgres_changes` push across all tables.
///  2. Screen-switch auto-refetch (fixes KeepAlive / IndexedStack staleness).
///  3. Tenant-ready / tenant-switch broadcast (fixes startup race condition).
///  4. App-resume auto-refetch via [WidgetsBindingObserver].
///  5. Foreground active-screen periodic pulse (protects against unpublished
///     tables, silent socket drops, or proxy/firewall filtering without polling
///     background screens).
///  6. Instant local mutation notifications for sibling views.
class RealtimeSyncService with WidgetsBindingObserver {
  RealtimeSyncService._();

  static final RealtimeSyncService instance = RealtimeSyncService._();

  /// Tables synced across the Mobile, Desktop, and Web apps.
  static const List<String> syncedTables = [
    'complaints',
    'personal_requests',
    'area_problems',
    'letter_requests',
    'incoming_letters',
    'letter_types',
    'visitors',
    'tasks',
    'gb_diary',
    'works',
    'work_feedback',
    'work_trackers',
    'work_tracker_history',
    'improvements',
    'ward_provisions',
    'schemes',
    'scheme_applications',
    'events',
    'event_rsvps',
    'gallery',
    'government_offices',
    'voters',
    'sadasya',
    'voter_applications',
    'staff',
    'opposition_karyakartas',
    'social_organizations',
    'housing_societies',
    'conference_rooms',
    'surveys',
    'survey_responses',
    'election_results',
    'message_logs',
    'sms_campaigns',
    'ai_history',
    'tenants',
    'tenant_feature_overrides',
    'support_tickets',
    'login_logs',
  ];

  /// Maps every Flutter screen key to the Supabase tables it depends on.
  static const Map<String, List<String>> screenTablesMap = {
    'dashboard': [
      'complaints',
      'personal_requests',
      'area_problems',
      'letter_requests',
      'incoming_letters',
      'visitors',
      'tasks',
      'voters',
      'events',
      'works',
      'ward_provisions',
      'tenants',
    ],
    'complaints': ['complaints', 'personal_requests', 'area_problems', 'staff'],
    'ward_problems': ['area_problems', 'complaints', 'staff'],
    'letters': ['letter_requests', 'incoming_letters', 'letter_types'],
    'visitors': ['visitors', 'voters'],
    'tasks': ['tasks', 'staff'],
    'diary': ['tasks', 'gb_diary', 'staff'],
    'gb_register': ['gb_diary'],
    'schemes': ['schemes', 'scheme_applications'],
    'work_history': ['works', 'work_feedback'],
    'improvements': ['improvements'],
    'provisions': ['ward_provisions'],
    'ward_budget': ['ward_provisions'],
    'gov_office': ['government_offices', 'work_trackers', 'work_tracker_history', 'staff'],
    'newspaper': ['gallery'],
    'ai_content': ['ai_history'],
    'events': ['events', 'event_rsvps'],
    'gallery': ['gallery'],
    'result_analysis': ['election_results'],
    'sadasya': ['sadasya', 'voters'],
    'surveys': ['surveys', 'survey_responses'],
    'voters': ['voters'],
    'duplicate_voters': ['voters'],
    'voter_forms': ['voter_applications', 'voters'],
    'team': ['staff', 'tasks', 'complaints'],
    'opposition': ['opposition_karyakartas'],
    'ngo_mandals': ['social_organizations'],
    'housing_societies': ['housing_societies'],
    'karyakarta_work': ['staff', 'tasks', 'complaints'],
    'sms': ['sms_campaigns', 'voters'],
    'whatsapp_message': ['message_logs', 'voters'],
    'ai_voice_call': ['message_logs', 'voters'],
    'conference_room': ['conference_rooms', 'voters'],
    'analysis_strategy': [
      'complaints',
      'personal_requests',
      'voters',
      'staff',
      'events',
      'gallery',
      'ward_provisions',
      'election_results',
    ],
    'profile_settings': ['tenants', 'tenant_feature_overrides', 'support_tickets'],
    'ward_map': ['government_offices', 'complaints', 'area_problems'],
  };

  final StreamController<String> _tableController = StreamController<String>.broadcast();
  final Map<String, Timer> _debounceTimers = {};

  RealtimeChannel? _channel;
  String? _activeTenantId;
  String _activeScreen = 'dashboard';
  bool _isJoined = false;
  bool _observerAttached = false;
  bool _isForeground = true;
  Timer? _reconnectTimer;
  Timer? _activePulseTimer;

  /// Broadcast stream emitting the normalized Postgres table name whenever
  /// an INSERT, UPDATE, or DELETE occurs (or a refresh signal fires).
  Stream<String> get tableChanges => _tableController.stream;

  bool get isSubscribed => _channel != null && _isJoined;
  String get activeScreen => _activeScreen;

  static bool get _isFlutterTest {
    if (kIsWeb) return false;
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  /// Starts or switches the multiplexed tenant Realtime channel.
  void startForTenant(String? tenantId) {
    if (_isFlutterTest) return;
    final normalized = tenantId?.trim() ?? '';
    if (normalized.isEmpty) {
      stop();
      return;
    }
    _attachLifecycleObserver();
    if (_activeTenantId == normalized && _channel != null) {
      return;
    }
    _activeTenantId = normalized;
    _subscribeInternal(normalized);
  }

  void _attachLifecycleObserver() {
    if (_observerAttached || _isFlutterTest) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    } catch (_) {}
  }

  void _detachLifecycleObserver() {
    if (!_observerAttached) return;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _observerAttached = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      // Re-ensure channel is connected and refresh the active screen + tenant metadata.
      final tid = _activeTenantId;
      if (tid != null && tid.isNotEmpty && !_isJoined) {
        _subscribeInternal(tid);
      }
      _emitTablesForScreen(_activeScreen, includeTenant: true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isForeground = false;
    }
  }

  /// Tracks the currently visible screen and triggers a soft refresh of its
  /// backing tables so KeepAlive / IndexedStack screens never display stale data.
  void setActiveScreen(String screenKey, {bool triggerRefresh = true}) {
    final normalized = screenKey.trim().toLowerCase();
    if (normalized.isEmpty) return;
    final changed = _activeScreen != normalized;
    _activeScreen = normalized;
    if (triggerRefresh && changed) {
      scheduleMicrotask(() => _emitTablesForScreen(normalized));
    }
  }

  /// Broadcasts to all mounted screens when the tenant finishes loading or
  /// switches so startup `initState()` races recover immediately.
  /// Excludes `tenants` / `tenant_feature_overrides` to prevent re-triggering
  /// `TenantNotifier`'s own realtime subscription loop.
  void notifyTenantReady(String tenantId, {bool tenantChanged = false}) {
    final normalized = tenantId.trim();
    if (normalized.isEmpty) return;
    scheduleMicrotask(() async {
      if (tenantChanged) {
        await DeltaSyncCache.clearAll();
      }
      for (final t in syncedTables) {
        if (t == 'tenants' || t == 'tenant_feature_overrides') continue;
        _emitTable(t);
      }
    });
  }

  void _emitTablesForScreen(String screenKey, {bool includeTenant = false}) {
    final tables = screenTablesMap[screenKey.trim().toLowerCase()];
    final emitSet = <String>{
      if (tables != null) ...tables,
      if (includeTenant) ...const ['tenants', 'tenant_feature_overrides'],
    };
    for (final t in emitSet) {
      _emitTable(t);
    }
  }

  void _subscribeInternal(String tenantId) {
    _disposeChannelOnly();

    try {
      final client = SupabaseService.instance.client;
      var ch = client.channel('global-tenant-sync-$tenantId');

      for (final table in syncedTables) {
        if (table == 'tenants') {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: tenantId,
            ),
            callback: (_) => _handleTableEvent(table),
          );
        } else if (table == 'work_tracker_history' ||
            table == 'event_rsvps' ||
            table == 'survey_responses' ||
            table == 'work_feedback' ||
            table == 'login_logs' ||
            table == 'support_tickets') {
          // Child / auxiliary tables whose schema may link via FK or user_id instead of tenant_id
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => _handleTableEvent(table),
          );
        } else {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'tenant_id',
              value: tenantId,
            ),
            callback: (_) => _handleTableEvent(table),
          );
        }
      }

      _channel = ch.subscribe((status, [error]) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          _isJoined = true;
          _reconnectTimer?.cancel();
        } else if (status == RealtimeSubscribeStatus.closed ||
            status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          _isJoined = false;
          _scheduleReconnect();
        }
      });

      // Foreground pulse every 12s:
      // - Refreshes ONLY the currently active screen's tables even when the
      //   WebSocket reports subscribed (protects against unpublished tables or
      //   dropped events without wasting bandwidth on background screens).
      // - Also emits core fallback tables when the socket is disconnected.
      _activePulseTimer?.cancel();
      _activePulseTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (_activeTenantId == null || !_isForeground) return;
        _emitTablesForScreen(_activeScreen);
        if (!_isJoined) {
          _emitAllWatchedFallback();
        }
      });
    } catch (_) {
      _isJoined = false;
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 4), () {
      final tid = _activeTenantId;
      if (tid != null && tid.isNotEmpty && !_isJoined) {
        _subscribeInternal(tid);
      }
    });
  }

  void _emitAllWatchedFallback() {
    for (final t in const [
      'complaints',
      'personal_requests',
      'area_problems',
      'letter_requests',
      'incoming_letters',
      'visitors',
      'tasks',
      'works',
      'ward_provisions',
      'improvements',
      'events',
      'gallery',
    ]) {
      _emitTable(t);
    }
  }

  void _handleTableEvent(String table) {
    _debounceTimers[table]?.cancel();
    _debounceTimers[table] = Timer(const Duration(milliseconds: 220), () async {
      await DeltaSyncCache.clearForTable(table);
      _emitTable(table);
    });
  }

  void _emitTable(String table) {
    if (!_tableController.isClosed) {
      _tableController.add(table);
    }
  }

  /// Manually notifies listeners that [tables] changed locally (useful for instant
  /// sibling-view sync without waiting for network round-trip).
  void notifyLocalMutation(List<String> tables) {
    for (final table in tables) {
      DeltaSyncCache.clearForTable(table);
      _emitTable(table);
    }
  }

  /// Subscribes [onChanged] to changes on any table in [tables].
  /// Returns a [StreamSubscription] to cancel in `dispose()`.
  StreamSubscription<String> listen(
    Iterable<String> tables,
    VoidCallback onChanged,
  ) {
    final watched = tables.map((t) => t.trim().toLowerCase()).toSet();
    return _tableController.stream.listen((changedTable) {
      if (watched.contains(changedTable.toLowerCase())) {
        onChanged();
      }
    });
  }

  void _disposeChannelOnly() {
    _isJoined = false;
    try {
      if (_channel != null) {
        SupabaseService.instance.client.removeChannel(_channel!);
        _channel = null;
      }
    } catch (_) {
      _channel = null;
    }
  }

  /// Stops active subscriptions (e.g. on sign-out).
  void stop() {
    _activeTenantId = null;
    _reconnectTimer?.cancel();
    _activePulseTimer?.cancel();
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
    _disposeChannelOnly();
    _detachLifecycleObserver();
  }
}

/// Reusable state mixin that triggers [onRealtimeSync] whenever any table in
/// [realtimeTables] changes on Mobile, Desktop, or Web (via Realtime,
/// screen-switch, tenant-ready, app-resume, 12s foreground pulse, or local
/// mutations).
mixin RealtimeSyncMixin<T extends StatefulWidget> on State<T> {
  StreamSubscription<String>? _realtimeSyncMixinSub;

  List<String> get realtimeTables;
  void onRealtimeSync();

  @override
  void initState() {
    super.initState();
    _realtimeSyncMixinSub = RealtimeSyncService.instance.listen(
      realtimeTables,
      () {
        if (mounted) onRealtimeSync();
      },
    );
  }

  @override
  void dispose() {
    _realtimeSyncMixinSub?.cancel();
    _realtimeSyncMixinSub = null;
    super.dispose();
  }
}
