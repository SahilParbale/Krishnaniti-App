import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;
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

  const BaileysBotState({
    this.status = 'disconnected',
    this.qrCode = '',
    this.tenantId,
    this.socketConnected = false,
  });

  bool get isConnected => status == 'connected';
  bool get isScanning => status == 'scanning' && qrCode.isNotEmpty;

  BaileysBotState copyWith({
    String? status,
    String? qrCode,
    String? tenantId,
    bool clearTenant = false,
    bool? socketConnected,
  }) {
    return BaileysBotState(
      status: status ?? this.status,
      qrCode: qrCode ?? this.qrCode,
      tenantId: clearTenant ? null : (tenantId ?? this.tenantId),
      socketConnected: socketConnected ?? this.socketConnected,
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

  static bool get isDesktopDevice {
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  }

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
  bool _allowAutoStartOnDesktop = false;
  Completer<void>? _statusReadyCompleter;

  void _setState(BaileysBotState next) {
    if (_state.status == next.status &&
        _state.qrCode == next.qrCode &&
        _state.tenantId == next.tenantId &&
        _state.socketConnected == next.socketConnected) {
      return;
    }
    _state = next;
    notifyListeners();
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

    if (autoStartSessionIfDesktop && isDesktopDevice) {
      _allowAutoStartOnDesktop = true;
    }

    if (_state.tenantId == cleanTenant && _socket != null) {
      if (!_socket!.connected) {
        _socket!.connect();
      } else {
        _socket!.emit('join_tenant', {'tenantId': cleanTenant});
        if (_allowAutoStartOnDesktop &&
            isDesktopDevice &&
            _state.status == 'disconnected') {
          _socket!.emit('start_session', {'tenantId': cleanTenant});
        }
      }
      return;
    }

    _disposeSocket();
    _statusReadyCompleter = Completer<void>();
    _setState(
      BaileysBotState(
        status: 'disconnected',
        qrCode: '',
        tenantId: cleanTenant,
        socketConnected: false,
      ),
    );

    try {
      final socket = io_client.io(
        baseUrl,
        io_client.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            .disableAutoConnect()
            .enableReconnection()
            .build(),
      );

      socket.onConnect((_) {
        _setState(_state.copyWith(socketConnected: true));
        socket.emit('join_tenant', {'tenantId': cleanTenant});
        if (_allowAutoStartOnDesktop && isDesktopDevice) {
          socket.emit('start_session', {'tenantId': cleanTenant});
        }
      });

      socket.onDisconnect((_) {
        _setState(
          _state.copyWith(
            socketConnected: false,
            status: 'disconnected',
            qrCode: '',
          ),
        );
      });

      socket.onConnectError((_) {
        if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
          _statusReadyCompleter!.complete();
        }
        _setState(
          _state.copyWith(
            socketConnected: false,
            status: 'disconnected',
          ),
        );
      });

      socket.on('status', (newStatus) {
        final s = (newStatus?.toString() ?? 'disconnected').trim();
        final shouldClearQr = s == 'connected' || s == 'disconnected';
        _setState(
          _state.copyWith(
            status: s,
            qrCode: shouldClearQr ? '' : _state.qrCode,
          ),
        );
        if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
          _statusReadyCompleter!.complete();
        }
        // Only Desktop Bot Manager may trigger Baileys QR/session startup.
        if (s == 'disconnected' && _allowAutoStartOnDesktop && isDesktopDevice) {
          socket.emit('start_session', {'tenantId': cleanTenant});
        }
      });

      socket.on('qr', (qr) {
        if (!isDesktopDevice) return;
        final qrStr = qr?.toString() ?? '';
        _setState(
          _state.copyWith(
            qrCode: qrStr,
            status: qrStr.isNotEmpty ? 'scanning' : _state.status,
          ),
        );
      });

      socket.on('logged_out', (_) {
        _setState(_state.copyWith(status: 'disconnected', qrCode: ''));
        if (_allowAutoStartOnDesktop && isDesktopDevice) {
          socket.emit('start_session', {'tenantId': cleanTenant});
        }
      });

      _socket = socket;
      socket.connect();
    } catch (_) {
      if (_statusReadyCompleter != null && !_statusReadyCompleter!.isCompleted) {
        _statusReadyCompleter!.complete();
      }
      _setState(_state.copyWith(status: 'failed', socketConnected: false));
    }
  }

  /// Desktop-only: starts or refreshes the WhatsApp QR session for [tenantId].
  Future<bool> startDesktopSession([String? tenantId]) async {
    if (!isDesktopDevice) return false;
    final target = (tenantId ?? _state.tenantId)?.trim();
    if (target == null || target.isEmpty) return false;
    _allowAutoStartOnDesktop = true;
    await syncTenant(target, autoStartSessionIfDesktop: true);
    _socket?.emit('start_session', {'tenantId': target});
    return true;
  }

  /// Desktop-only: disconnects & resets the tenant's Baileys session.
  Future<bool> logoutDesktopSession([String? tenantId]) async {
    if (!isDesktopDevice) return false;
    final target = (tenantId ?? _state.tenantId)?.trim();
    if (target == null || target.isEmpty) return false;
    await syncTenant(target);
    _socket?.emit('logout_session', {'tenantId': target});
    _setState(_state.copyWith(status: 'disconnected', qrCode: ''));
    return true;
  }

  void disconnect() {
    _allowAutoStartOnDesktop = false;
    _disposeSocket();
    _setState(const BaileysBotState());
  }

  void _disposeSocket() {
    final sock = _socket;
    _socket = null;
    if (sock != null) {
      try {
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

