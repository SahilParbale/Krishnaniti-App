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
/// and Web/Chrome) to tenant-scoped `postgres_changes` events so any change
/// committed on Mobile immediately refreshes open Desktop/Web screens (and
/// vice-versa) without manual page reload.
class RealtimeSyncService {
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
  ];

  final StreamController<String> _tableController = StreamController<String>.broadcast();
  final Map<String, Timer> _debounceTimers = {};

  RealtimeChannel? _channel;
  String? _activeTenantId;
  bool _isJoined = false;
  Timer? _reconnectTimer;
  Timer? _fallbackPulseTimer;

  /// Broadcast stream emitting the normalized Postgres table name whenever
  /// an INSERT, UPDATE, or DELETE occurs for the active tenant.
  Stream<String> get tableChanges => _tableController.stream;

  bool get isSubscribed => _channel != null && _isJoined;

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
    if (_activeTenantId == normalized && _channel != null) {
      return;
    }
    _activeTenantId = normalized;
    _subscribeInternal(normalized);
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
        } else if (table == 'work_tracker_history' || table == 'event_rsvps' || table == 'survey_responses' || table == 'work_feedback') {
          // Child tables whose schema may link via foreign key instead of tenant_id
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

      // Fallback lightweight heartbeat only triggers soft listeners when the
      // WebSocket channel is offline (e.g. restrictive proxies / sleep wake).
      _fallbackPulseTimer?.cancel();
      _fallbackPulseTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (_activeTenantId != null && !_isJoined) {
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
    // Only emit core primary lists if socket is temporarily disconnected.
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
    _fallbackPulseTimer?.cancel();
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
    _disposeChannelOnly();
  }
}

/// Reusable state mixin that triggers [onRealtimeSync] whenever any table in
/// [realtimeTables] changes on Mobile, Desktop, or Web.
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

