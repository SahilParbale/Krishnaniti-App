import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io_client;
import '../constants/app_config.dart';
import '../localization/app_translations.dart';
import 'supabase_service.dart';

class BaileysBotState {
  final String status;
  final String qrCode;
  final String? tenantId;
  final bool socketConnected;
  final bool isLoading;

  const BaileysBotState({
    this.status = 'disconnected',
    this.qrCode = '',
    this.tenantId,
    this.socketConnected = false,
    this.isLoading = false,
  });

  bool get isConnected => status == 'connected';
  bool get isScanning => status == 'scanning' && qrCode.isNotEmpty;

  BaileysBotState copyWith({
    String? status,
    String? qrCode,
    String? tenantId,
    bool clearTenant = false,
    bool? socketConnected,
    bool? isLoading,
  }) {
    return BaileysBotState(
      status: status ?? this.status,
      qrCode: qrCode ?? this.qrCode,
      tenantId: clearTenant ? null : (tenantId ?? this.tenantId),
      socketConnected: socketConnected ?? this.socketConnected,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class BaileysBulkResult {
  final bool success;
  final int sent;
  final int failed;
  final bool botOffline;
  final String? error;

  const BaileysBulkResult({
    required this.success,
    this.sent = 0,
    this.failed = 0,
    this.botOffline = false,
    this.error,
  });
}

class BaileysRestResult {
  final bool success;
  final int statusCode;
  final bool botOffline;
  final String? message;
  final String? error;

  const BaileysRestResult({
    required this.success,
    this.statusCode = 0,
    this.botOffline = false,
    this.message,
    this.error,
  });
}

class BaileysBotOfflineException implements Exception {
  final String message;
  const BaileysBotOfflineException([
    this.message =
        'WhatsApp Bot is offline. Connect it from Desktop Settings first.',
  ]);

  @override
  String toString() => message;
}

/// Shared Baileys WhatsApp Bot client across Desktop & Mobile.
///
/// Architectural contract matching Nagarsevak-Managment:
/// - **Desktop-only session linking:** QR code generation, `start_session`,
///   and `logout_session` are restricted to Desktop devices so WhatsApp
///   linking happens only from Desktop Settings.
/// - **Cross-device execution:** Once Desktop connects the tenant's Baileys
///   session, both Desktop and Mobile join the tenant room read-only
///   (`join_tenant`) and dispatch real WhatsApp broadcasts, event invites,
///   surveys, and staff assignment notifications through the connected bot.
class BaileysBotService extends ChangeNotifier {
  BaileysBotService._();

  static final BaileysBotService instance = BaileysBotService._();

  /// Desktop (Windows/macOS/Linux) and Desktop Web portal are permitted to
  /// manage the QR session; native Android/iOS remain strictly read-only.
  static bool get canManageDesktopSession {
    if (kIsWeb) return true;
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

  static bool get isDesktopDevice => canManageDesktopSession;

  static String get baseUrl =>
      AppConfig.botBaseUrl.replaceAll(RegExp(r'/+$'), '');

  /// Normalizes phone digits to WhatsApp JID format (`91XXXXXXXXXX`).
  static String normalizeWhatsAppNumber(String raw) {
    final ascii = AppTranslations.normalizeAsciiDigits(raw);
    var digits = ascii.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      digits = '91$digits';
    }
    return digits;
  }

  BaileysBotState _state = const BaileysBotState();
  BaileysBotState get state => _state;

  io_client.Socket? _socket;
  bool _dashboardActive = false;
  bool _allowAutoStartOnDesktop = false;
  bool _sessionStartInFlight = false;
  bool _sawConnectingForAttempt = false;
  int _consecutiveFailures = 0;
  DateTime? _lastStartEmitAt;
  Timer? _retryTimer;
  Completer<void>? _statusReadyCompleter;

  void _setState(BaileysBotState next) {
    if (_state.status == next.status &&
        _state.qrCode == next.qrCode &&
        _state.tenantId == next.tenantId &&
        _state.socketConnected == next.socketConnected &&
        _state.isLoading == next.isLoading) {
      return;
    }
    _state = next;
    notifyListeners();
  }

  /// Mirrors React BotDashboard.tsx mount/unmount lifecycle so auto-starting
  /// QR sessions happens only while the Desktop Bot Manager screen is active.
  void setDashboardActive(bool active) {
    _dashboardActive = active;
    if (active && canManageDesktopSession) {
      _allowAutoStartOnDesktop = true;
    } else {
      _allowAutoStartOnDesktop = false;
      _retryTimer?.cancel();
      _retryTimer = null;
      _sessionStartInFlight = false;
      _sawConnectingForAttempt = false;
    }
  }

  /// Connects the Socket.IO client to the tenant room (`join_tenant`).
  /// Set [autoStartSessionIfDesktop] to `true` only on Desktop Bot Dashboard.
  Future<void> syncTenant(
    String? tenantId, {
    bool autoStartSessionIfDesktop = false,
  }) async {
    final cleanTenant = tenantId?.trim();
    if (cleanTenant == null || cleanTenant.isEmpty) {
      disconnect();
      return;
    }

    if (autoStartSessionIfDesktop && canManageDesktopSession) {
      _dashboardActive = true;
      _allowAutoStartOnDesktop = true;
    } else if (_dashboardActive && canManageDesktopSession) {
      _allowAutoStartOnDesktop = true;
    }

    if (_state.tenantId == cleanTenant && _socket != null) {
      if (!_socket!.connected) {
        _socket!.connect();
      } else {
        _socket!.emit('join_tenant', {'tenantId': cleanTenant});
        if (_allowAutoStartOnDesktop &&
            canManageDesktopSession &&
            (_state.status == 'disconnected' || _state.status == 'failed')) {
          _emitStartSessionDebounced(cleanTenant);
        }
      }
      return;
    }

    _disposeSocket();
    _retryTimer?.cancel();
    _retryTimer = null;
    _consecutiveFailures = 0;
    _sessionStartInFlight = false;
    _sawConnectingForAttempt = false;
    _lastStartEmitAt = null;
    _allowAutoStartOnDesktop =
        canManageDesktopSession && (autoStartSessionIfDesktop || _dashboardActive);
    _statusReadyCompleter = Completer<void>();
    _setState(
      BaileysBotState(
        status: 'disconnected',
        qrCode: '',
        tenantId: cleanTenant,
        socketConnected: false,
        isLoading: true,
      ),
    );

    try {
      final socket = io_client.io(
        baseUrl,
        io_client.OptionBuilder()
            .setTransports(['polling', 'websocket'])
            .disableAutoConnect()
            .disableMultiplex()
            .enableReconnection()
            .build(),
      );

      socket.onConnect((_) {
        if (!identical(_socket, socket)) return;
        debugPrint('[BaileysBot] Connected to $baseUrl (tenant: $cleanTenant)');
        _setState(_state.copyWith(socketConnected: true));
        socket.emit('join_tenant', {'tenantId': cleanTenant});
        if (_allowAutoStartOnDesktop && canManageDesktopSession) {
          _emitStartSessionDebounced(cleanTenant);
        }
      });

      socket.onDisconnect((_) {
        if (!identical(_socket, socket)) return;
        debugPrint('[BaileysBot] Disconnected from $baseUrl');
        _sessionStartInFlight = false;
        _setState(
          _state.copyWith(
            socketConnected: false,
            status: 'disconnected',
            qrCode: '',
            isLoading: false,
          ),
        );
      });

      socket.onConnectError((err) {
        if (!identical(_socket, socket)) return;
        debugPrint('[BaileysBot] Socket connect error: $err');
        _sessionStartInFlight = false;
        if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
          _statusReadyCompleter!.complete();
        }
        _setState(
          _state.copyWith(
            socketConnected: false,
            status: 'failed',
            isLoading: false,
          ),
        );
      });

      socket.on('status', (newStatus) {
        if (!identical(_socket, socket)) return;
        final s = (newStatus?.toString() ?? 'disconnected').trim();
        debugPrint('[BaileysBot] Status -> $s (tenant: $cleanTenant)');

        if (s == 'connecting') {
          _sawConnectingForAttempt = true;
        }
        if (s == 'connected' || s == 'scanning') {
          _consecutiveFailures = 0;
          _sessionStartInFlight = false;
          _sawConnectingForAttempt = false;
          _retryTimer?.cancel();
          _retryTimer = null;
        }

        final shouldClearQr = s == 'connected' || s == 'disconnected' || s == 'failed';
        final ignoreTrailingDisconnect =
            s == 'disconnected' && _state.status == 'failed' && _consecutiveFailures >= 2;
        if (!ignoreTrailingDisconnect) {
          _setState(
            _state.copyWith(
              status: s,
              qrCode: shouldClearQr ? '' : _state.qrCode,
              isLoading: false,
            ),
          );
        }
        if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
          _statusReadyCompleter!.complete();
        }

        if (s == 'disconnected') {
          // Ignore the initial 'disconnected' status echoed by join_tenant before
          // start_session even starts connecting on the server.
          if (_sessionStartInFlight && !_sawConnectingForAttempt) {
            return;
          }
          _handleDesktopDisconnectOrLogout(cleanTenant);
        }
      });

      socket.on('qr', (qr) {
        if (!identical(_socket, socket)) return;
        if (!canManageDesktopSession) return;
        final qrStr = qr?.toString() ?? '';
        debugPrint('[BaileysBot] QR received (tenant: $cleanTenant, len=${qrStr.length})');
        if (qrStr.isNotEmpty) {
          _consecutiveFailures = 0;
          _sessionStartInFlight = false;
          _sawConnectingForAttempt = false;
          _retryTimer?.cancel();
          _retryTimer = null;
        }
        _setState(
          _state.copyWith(
            qrCode: qrStr,
            status: qrStr.isNotEmpty ? 'scanning' : _state.status,
            isLoading: false,
          ),
        );
      });

      socket.on('logged_out', (_) {
        if (!identical(_socket, socket)) return;
        debugPrint('[BaileysBot] Session logged out by WhatsApp/server (tenant: $cleanTenant)');
        if (_sessionStartInFlight && !_sawConnectingForAttempt) {
          return;
        }
        if (!(_state.status == 'failed' && _consecutiveFailures >= 2)) {
          _setState(
            _state.copyWith(
              status: 'disconnected',
              qrCode: '',
              isLoading: false,
            ),
          );
        }
        _handleDesktopDisconnectOrLogout(cleanTenant);
      });

      socket.on('session_error', (err) {
        if (!identical(_socket, socket)) return;
        debugPrint('[BaileysBot] Server session_error: $err');
      });

      _socket = socket;
      socket.connect();
    } catch (e) {
      debugPrint('[BaileysBot] Socket init error: $e');
      if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
        _statusReadyCompleter!.complete();
      }
      _setState(
        _state.copyWith(
          status: 'failed',
          socketConnected: false,
          isLoading: false,
        ),
      );
    }
  }

  void _emitStartSessionDebounced(String tenantId) {
    if (!canManageDesktopSession) return;
    final sock = _socket;
    if (sock == null || !sock.connected) return;
    final now = DateTime.now();
    if (_lastStartEmitAt != null &&
        now.difference(_lastStartEmitAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastStartEmitAt = now;
    _sessionStartInFlight = true;
    _sawConnectingForAttempt = false;
    debugPrint('[BaileysBot] Emitting start_session (tenant: $tenantId)');
    sock.emit('start_session', {'tenantId': tenantId});
  }

  void _handleDesktopDisconnectOrLogout(String tenantId) {
    if (!_allowAutoStartOnDesktop || !canManageDesktopSession) return;

    // If a start attempt just failed without producing QR/connected, count it
    // once and debounce retries so we never hammer WhatsApp/Render in a tight loop.
    if (_sessionStartInFlight) {
      _sessionStartInFlight = false;
      _sawConnectingForAttempt = false;
      _consecutiveFailures++;
    } else if (_retryTimer?.isActive == true) {
      return;
    }

    if (_consecutiveFailures >= 2) {
      debugPrint('[BaileysBot] Stopping auto-retry after $_consecutiveFailures failed attempts.');
      _allowAutoStartOnDesktop = false;
      _retryTimer?.cancel();
      _setState(_state.copyWith(status: 'failed', qrCode: ''));
      return;
    }

    if (_retryTimer?.isActive == true) return;
    final delaySeconds = _consecutiveFailures == 0 ? 1 : 4;
    _retryTimer = Timer(Duration(seconds: delaySeconds), () {
      if (_allowAutoStartOnDesktop &&
          _state.tenantId == tenantId &&
          _state.status != 'connected' &&
          _state.status != 'scanning') {
        _emitStartSessionDebounced(tenantId);
      }
    });
  }

  /// Desktop/Web-only: starts or refreshes the WhatsApp QR session for [tenantId].
  Future<bool> startDesktopSession([String? tenantId]) async {
    if (!canManageDesktopSession) return false;
    final target = (tenantId ?? _state.tenantId)?.trim();
    if (target == null || target.isEmpty) return false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _consecutiveFailures = 0;
    _lastStartEmitAt = null;
    _dashboardActive = true;
    _allowAutoStartOnDesktop = true;
    await syncTenant(target, autoStartSessionIfDesktop: true);
    if (_socket?.connected == true &&
        _state.tenantId == target &&
        _state.status != 'connected' &&
        _state.status != 'scanning') {
      _emitStartSessionDebounced(target);
    }
    return true;
  }

  /// Desktop/Web-only: resets server session & starts a fresh QR for [tenantId],
  /// matching Nagarsevak-Managment BotDashboard.tsx Retry Connection flow.
  Future<bool> resetAndStartDesktopSession([String? tenantId]) async {
    if (!canManageDesktopSession) return false;
    final target = (tenantId ?? _state.tenantId)?.trim();
    if (target == null || target.isEmpty) return false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _consecutiveFailures = 0;
    _lastStartEmitAt = null;
    _sessionStartInFlight = false;
    _sawConnectingForAttempt = false;
    _dashboardActive = true;
    _allowAutoStartOnDesktop = true;
    await syncTenant(target, autoStartSessionIfDesktop: false);
    _socket?.emit('logout_session', {'tenantId': target});
    _setState(_state.copyWith(status: 'disconnected', qrCode: ''));
    await Future.delayed(const Duration(milliseconds: 600));
    _lastStartEmitAt = null;
    if (_socket?.connected == true && _state.tenantId == target && _dashboardActive) {
      _emitStartSessionDebounced(target);
    }
    return true;
  }

  /// Desktop/Web-only: disconnects & resets the tenant's Baileys session.
  Future<bool> logoutDesktopSession([String? tenantId]) async {
    if (!canManageDesktopSession) return false;
    final target = (tenantId ?? _state.tenantId)?.trim();
    if (target == null || target.isEmpty) return false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _allowAutoStartOnDesktop = false;
    _sessionStartInFlight = false;
    _sawConnectingForAttempt = false;
    await syncTenant(target);
    _socket?.emit('logout_session', {'tenantId': target});
    _setState(_state.copyWith(status: 'disconnected', qrCode: ''));
    return true;
  }

  void disconnect() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _dashboardActive = false;
    _allowAutoStartOnDesktop = false;
    _sessionStartInFlight = false;
    _sawConnectingForAttempt = false;
    _consecutiveFailures = 0;
    _lastStartEmitAt = null;
    _disposeSocket();
    _setState(const BaileysBotState());
  }

  void _disposeSocket() {
    final sock = _socket;
    _socket = null;
    if (sock != null) {
      try {
        sock.clearListeners();
        sock.disconnect();
        sock.dispose();
      } catch (_) {}
    }
  }

  Future<void> _ensureJoinedAndStatus(String tenantId) async {
    await syncTenant(tenantId);
    final pending = _statusReadyCompleter;
    if (pending != null && !pending.isCompleted) {
      try {
        await pending.future.timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
  }

  /// Sends bulk WhatsApp messages through the Desktop-connected Baileys bot
  /// via Socket.IO `send_bulk_message`. Works on both Desktop & Mobile.
  Future<BaileysBulkResult> sendBulkMessage({
    required String tenantId,
    required List<String> rawNumbers,
    required String message,
  }) async {
    final numbers = rawNumbers
        .map(normalizeWhatsAppNumber)
        .where((n) => n.length >= 11)
        .toSet()
        .toList();

    if (numbers.isEmpty) {
      return const BaileysBulkResult(
        success: false,
        error: 'No valid WhatsApp phone numbers selected.',
      );
    }

    await _ensureJoinedAndStatus(tenantId);

    final sock = _socket;
    if (sock == null || !_state.socketConnected || !_state.isConnected) {
      return BaileysBulkResult(
        success: false,
        sent: 0,
        failed: numbers.length,
        botOffline: true,
        error:
            'WhatsApp Bot is offline. Please connect it from Desktop Settings first.',
      );
    }

    final completer = Completer<BaileysBulkResult>();

    sock.once('bulk_message_result', (data) {
      if (completer.isCompleted) return;
      if (data is Map) {
        final success = data['success'] == true;
        final sent = (data['sent'] as num?)?.toInt() ?? 0;
        final failed = (data['failed'] as num?)?.toInt() ?? 0;
        final err = data['error']?.toString();
        completer.complete(
          BaileysBulkResult(
            success: success,
            sent: sent,
            failed: failed,
            botOffline: (err ?? '').toLowerCase().contains('not connected'),
            error: err,
          ),
        );
      } else {
        completer.complete(
          BaileysBulkResult(
            success: true,
            sent: numbers.length,
            failed: 0,
          ),
        );
      }
    });

    sock.emit('send_bulk_message', {
      'numbers': numbers,
      'message': message,
      'tenantId': tenantId,
    });

    final timeoutSeconds = math.max(45, numbers.length * 3 + 25);
    try {
      return await completer.future.timeout(Duration(seconds: timeoutSeconds));
    } on TimeoutException {
      return BaileysBulkResult(
        success: true,
        sent: numbers.length,
        failed: 0,
        error: null,
      );
    }
  }

  String? _resolveAccessToken(String? override) {
    final direct = override?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    try {
      return SupabaseService.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  Future<BaileysRestResult> _postBotEndpoint(
    String path,
    Map<String, dynamic> body, {
    http.Client? client,
    String? accessTokenOverride,
  }) async {
    final token = _resolveAccessToken(accessTokenOverride);
    if (token == null || token.isEmpty) {
      return const BaileysRestResult(
        success: false,
        statusCode: 401,
        error: 'Authentication required to contact WhatsApp Bot.',
      );
    }

    final effectiveClient = client ?? http.Client();
    final shouldCloseClient = client == null;
    try {
      final res = await effectiveClient
          .post(
            Uri.parse('$baseUrl$path'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic>? decoded;
      try {
        final raw = jsonDecode(res.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}

      final ok = res.statusCode >= 200 && res.statusCode < 300;
      return BaileysRestResult(
        success: ok && (decoded?['success'] != false),
        statusCode: res.statusCode,
        botOffline: res.statusCode == 503,
        message: decoded?['message']?.toString(),
        error: decoded?['error']?.toString() ??
            (ok ? null : 'Bot server returned HTTP ${res.statusCode}'),
      );
    } catch (e) {
      return BaileysRestResult(
        success: false,
        botOffline: true,
        error: 'WhatsApp Bot server unreachable.',
      );
    } finally {
      if (shouldCloseClient) effectiveClient.close();
    }
  }

  /// Sends selective event invitations via Baileys (`/api/send-event-invites`).
  Future<BaileysRestResult> sendEventInvites({
    required String tenantId,
    required String eventId,
    required List<Map<String, String>> mobiles,
    http.Client? client,
    String? accessTokenOverride,
  }) {
    final normalizedMobiles = mobiles
        .map((m) => {
              'mobile': normalizeWhatsAppNumber(m['mobile'] ?? ''),
              'name': (m['name'] ?? '').trim(),
            })
        .where((m) => (m['mobile'] ?? '').length >= 11)
        .toList();

    if (normalizedMobiles.isEmpty) {
      return Future.value(
        const BaileysRestResult(
          success: false,
          error: 'No valid mobile numbers provided.',
        ),
      );
    }

    return _postBotEndpoint(
      '/api/send-event-invites',
      {
        'tenantId': tenantId,
        'eventId': eventId,
        'mobiles': normalizedMobiles,
      },
      client: client,
      accessTokenOverride: accessTokenOverride,
    );
  }

  /// Starts an interactive WhatsApp survey via Baileys (`/api/send-survey`).
  Future<BaileysRestResult> sendSurvey({
    required String tenantId,
    required String surveyId,
    required List<Map<String, dynamic>> mobiles,
    http.Client? client,
    String? accessTokenOverride,
  }) {
    final normalizedMobiles = mobiles
        .map((m) => <String, dynamic>{
              'mobile': normalizeWhatsAppNumber(m['mobile']?.toString() ?? ''),
              'name': (m['name']?.toString() ?? '').trim(),
              if (m['voterId'] != null) 'voterId': m['voterId'],
            })
        .where((m) => (m['mobile'] as String).length >= 11)
        .toList();

    if (normalizedMobiles.isEmpty) {
      return Future.value(
        const BaileysRestResult(
          success: false,
          error: 'No valid mobile numbers provided.',
        ),
      );
    }

    return _postBotEndpoint(
      '/api/send-survey',
      {
        'tenantId': tenantId,
        'surveyId': surveyId,
        'mobiles': normalizedMobiles,
      },
      client: client,
      accessTokenOverride: accessTokenOverride,
    );
  }

  /// Sends staff complaint assignment WhatsApp alert via Baileys (`/api/assign-complaint`).
  Future<BaileysRestResult> notifyStaffAssignment({
    required String tenantId,
    required String complaintId,
    required String table,
    required String staffId,
    String? staffMobile,
    String? staffName,
    http.Client? client,
    String? accessTokenOverride,
  }) {
    return _postBotEndpoint(
      '/api/assign-complaint',
      {
        'tenantId': tenantId,
        'complaintId': complaintId,
        'table': table,
        'staffId': staffId,
        if (staffMobile != null && staffMobile.trim().isNotEmpty)
          'staffMobile': staffMobile.trim(),
        if (staffName != null && staffName.trim().isNotEmpty)
          'staffName': staffName.trim(),
      },
      client: client,
      accessTokenOverride: accessTokenOverride,
    );
  }
}

