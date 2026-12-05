import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nagarsevak_mobile/core/services/storage_cap_guard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageCapGuard.instance.resetState(usedBytes: 0, blocked: false);
    StorageCapGuard.instance.isEnabled = true;
  });

  test('StorageCapGuard constants match 100 GB total and 50 GB cap', () {
    expect(StorageCapGuard.totalAllocatedBytes, 100 * 1024 * 1024 * 1024);
    expect(StorageCapGuard.safetyCapBytes, 50 * 1024 * 1024 * 1024);
  });

  test('Allows database and storage requests when usage is under 50 GB', () async {
    int networkCalls = 0;
    final mockInner = MockClient((request) async {
      networkCalls++;
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final client = StorageCapHttpClient(inner: mockInner);
    await StorageCapGuard.instance.resetState(
      usedBytes: 10 * 1024 * 1024 * 1024, // 10 GB
      blocked: false,
    );

    final response = await client.get(
      Uri.parse('https://example.supabase.co/rest/v1/complaints?select=*'),
    );

    expect(response.statusCode, 200);
    expect(networkCalls, 1);
    expect(StorageCapGuard.instance.isBlocked, isFalse);
  });

  test('Completely blocks all requests when 50 GB cap is reached or exceeded', () async {
    int networkCalls = 0;
    final mockInner = MockClient((request) async {
      networkCalls++;
      return http.Response('should not reach server', 200);
    });

    final client = StorageCapHttpClient(inner: mockInner);
    await StorageCapGuard.instance.resetState(
      usedBytes: StorageCapGuard.safetyCapBytes, // 50 GB
      blocked: false,
    );

    expect(StorageCapGuard.instance.isBlocked, isTrue);

    await expectLater(
      () => client.get(
        Uri.parse('https://example.supabase.co/rest/v1/voters?select=*'),
      ),
      throwsA(isA<StorageCapExceededException>()),
    );

    await expectLater(
      () => client.post(
        Uri.parse('https://example.supabase.co/rest/v1/complaints'),
        body: jsonEncode({'title': 'test'}),
      ),
      throwsA(isA<StorageCapExceededException>()),
    );

    expect(networkCalls, 0);
  });

  test('Blocks upload BEFORE sending if incoming upload pushes usage over 50 GB', () async {
    int networkCalls = 0;
    final mockInner = MockClient((request) async {
      networkCalls++;
      return http.Response(jsonEncode({'Key': 'uploaded'}), 200);
    });

    final client = StorageCapHttpClient(inner: mockInner);
    const almostFiftyGb = StorageCapGuard.safetyCapBytes - 1024; // 1 KB below 50 GB
    await StorageCapGuard.instance.resetState(
      usedBytes: almostFiftyGb,
      blocked: false,
    );

    // Attempt 4 KB upload -> exceeds 50 GB cap
    final payload = List<int>.filled(4096, 1);
    await expectLater(
      () => client.post(
        Uri.parse('https://example.supabase.co/storage/v1/object/documents/test.bin'),
        body: payload,
      ),
      throwsA(isA<StorageCapExceededException>()),
    );

    expect(networkCalls, 0);
    expect(StorageCapGuard.instance.isBlocked, isTrue);
  });
}
