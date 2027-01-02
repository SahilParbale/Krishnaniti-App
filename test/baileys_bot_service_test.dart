import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/services/baileys_bot_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/baileys_bot_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/mobile_bot_status_card.dart';

class _FakeBaileysBotNotifier extends BaileysBotNotifier {
  final BaileysBotState initial;
  _FakeBaileysBotNotifier(this.initial);

  @override
  BaileysBotState build() => initial;
}

void main() {
  test('BaileysBotService.normalizeWhatsAppNumber normalizes ASCII and Devanagari numbers', () {
    expect(BaileysBotService.normalizeWhatsAppNumber('9822011223'), '919822011223');
    expect(BaileysBotService.normalizeWhatsAppNumber('09822011223'), '919822011223');
    expect(BaileysBotService.normalizeWhatsAppNumber('+91 98220-11223'), '919822011223');
    expect(BaileysBotService.normalizeWhatsAppNumber('९८२२०११२२३'), '919822011223');
  });

  test('sendEventInvites posts authenticated payload and flags 503 offline cleanly', () async {
    Map<String, dynamic>? capturedBody;
    String? capturedAuth;

    final okClient = MockClient((req) async {
      capturedAuth = req.headers['Authorization'];
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'success': true, 'message': 'Queued'}), 200);
    });

    final okRes = await BaileysBotService.instance.sendEventInvites(
      tenantId: 'tenant-1',
      eventId: 'evt-42',
      mobiles: const [
        {'mobile': '9822011223', 'name': 'Ramesh'},
      ],
      client: okClient,
      accessTokenOverride: 'jwt-123',
    );

    expect(okRes.success, isTrue);
    expect(okRes.botOffline, isFalse);
    expect(capturedAuth, 'Bearer jwt-123');
    expect(capturedBody?['eventId'], 'evt-42');
    expect((capturedBody?['mobiles'] as List).first['mobile'], '919822011223');

    final offlineClient = MockClient(
      (req) async => http.Response(jsonEncode({'error': 'Bot not connected'}), 503),
    );
    final offRes = await BaileysBotService.instance.sendEventInvites(
      tenantId: 'tenant-1',
      eventId: 'evt-42',
      mobiles: const [
        {'mobile': '9822011223', 'name': 'Ramesh'},
      ],
      client: offlineClient,
      accessTokenOverride: 'jwt-123',
    );
    expect(offRes.success, isFalse);
    expect(offRes.botOffline, isTrue);
  });

  test('sendSurvey and notifyStaffAssignment post expected endpoints with JWT', () async {
    final paths = <String>[];
    final client = MockClient((req) async {
      paths.add(req.url.path);
      return http.Response(jsonEncode({'success': true}), 200);
    });

    final surveyRes = await BaileysBotService.instance.sendSurvey(
      tenantId: 'tenant-1',
      surveyId: 'srv-9',
      mobiles: const [
        {'mobile': '9822011223', 'name': 'Sita', 'voterId': 'v-7'},
      ],
      client: client,
      accessTokenOverride: 'jwt-abc',
    );

    final assignRes = await BaileysBotService.instance.notifyStaffAssignment(
      tenantId: 'tenant-1',
      complaintId: '44',
      table: 'complaints',
      staffId: 'staff-1',
      staffMobile: '9822011223',
      staffName: 'Ajay',
      client: client,
      accessTokenOverride: 'jwt-abc',
    );

    expect(surveyRes.success, isTrue);
    expect(assignRes.success, isTrue);
    expect(paths, containsAll(['/api/send-survey', '/api/assign-complaint']));
  });

  test('canManageDesktopSession allows Desktop/Web host while blocking mobile unit tests check', () {
    // Runs on Windows/macOS/Linux desktop VM or Web browser (`kIsWeb`).
    expect(BaileysBotService.canManageDesktopSession, isTrue);
  });

  testWidgets('MobileBotStatusCard stays read-only with no QR or session disconnect buttons', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          baileysBotProvider.overrideWith(
            () => _FakeBaileysBotNotifier(
              const BaileysBotState(status: 'connected', tenantId: 't-1'),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: MobileBotStatusCard(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp Bot (Baileys)'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Connected via Desktop'), findsOneWidget);
    expect(find.text('Refresh Status'), findsOneWidget);
    expect(find.text('Disconnect Bot'), findsNothing);
    expect(find.text('Reset Bot'), findsNothing);
    expect(find.text('Logout'), findsNothing);
  });
}

