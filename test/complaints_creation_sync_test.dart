import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/complaints_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthNotifier extends AuthNotifier {
  @override
  AsyncValue<UserModel?> build() {
    return AsyncValue.data(
      UserModel(
        id: 'admin-1',
        name: 'Admin User',
        email: 'admin@test.gov',
        role: 'admin',
        tenantId: 'tenant-123',
      ),
    );
  }
}

class _FakeComplaintsRepo extends ComplaintsRepository {
  final List<ComplaintModel> complaints;
  final List<ComplaintModel> personalRequests;
  bool shouldThrowOnCreate = false;
  int createComplaintCalls = 0;
  int getComplaintsCalls = 0;

  _FakeComplaintsRepo({
    List<ComplaintModel>? initialComplaints,
    List<ComplaintModel>? initialPersonalRequests,
  })  : complaints = initialComplaints ?? <ComplaintModel>[],
        personalRequests = initialPersonalRequests ?? <ComplaintModel>[];

  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async => const [];

  @override
  Future<List<ComplaintModel>> getComplaints({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    getComplaintsCalls++;
    return List<ComplaintModel>.from(complaints);
  }

  @override
  Future<List<ComplaintModel>> getPersonalRequests({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    return List<ComplaintModel>.from(personalRequests);
  }

  @override
  Future<ComplaintModel> createComplaint({
    required String title,
    required String description,
    required String category,
    String? ward,
    String? area,
    String? society,
    String? citizenName,
    String? citizenMobile,
    String? voterId,
    String? addedByStaffId,
    String? priority,
    String? peopleAffected,
    List<String> photos = const [],
    List<ComplaintAttachment> attachments = const [],
  }) async {
    createComplaintCalls++;
    if (shouldThrowOnCreate) {
      throw Exception('Database insert rejected');
    }
    final created = ComplaintModel(
      id: 'cmp-${complaints.length + 1}',
      title: title,
      description: description,
      category: category,
      status: 'Pending',
      ward: ward,
      area: area,
      citizenName: citizenName,
      citizenMobile: citizenMobile,
      createdAt: DateTime.now(),
      tenantId: 'tenant-123',
    );
    complaints.insert(0, created);
    return created;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('createComplaint sends valid public.complaints columns and rethrows DB errors', () async {
    final recordedRequests = <({String method, Uri url, dynamic body})>[];

    final mockHttp = MockClient((request) async {
      final decodedBody = request.body.isNotEmpty ? jsonDecode(request.body) : null;
      recordedRequests.add((method: request.method, url: request.url, body: decodedBody));

      if (request.url.path.endsWith('/rest/v1/complaints') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id': 101,
            'tenant_id': 'tenant-123',
            'problem': 'Broken Pipe\nWater leaking near lane 2',
            'category': 'Water',
            'status': 'Pending',
            'priority': 'Medium',
            'location': 'Sector 5',
            'area': 'Ganesh Nagar',
            'source': 'Mobile App',
            'user_name': 'Ramesh Patil',
            'user_id': '+91 9876543210',
            'description_meta': {
              'submitter_name': 'Ramesh Patil',
              'submitter_mobile': '+91 9876543210',
              'original_title': 'Broken Pipe',
              'original_description': 'Water leaking near lane 2',
            },
            'created_at': DateTime.now().toUtc().toIso8601String(),
          }),
          201,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('[]', 200, request: request, headers: {'content-type': 'application/json'});
    });

    final supaClient = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: mockHttp,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = ComplaintsRepository(client: supaClient, tenantIdOverride: 'tenant-123');

    final created = await repo.createComplaint(
      title: 'Broken Pipe',
      description: 'Water leaking near lane 2',
      category: 'Water',
      ward: 'Sector 5',
      area: 'Ganesh Nagar',
      citizenName: 'Ramesh Patil',
      citizenMobile: '+91 9876543210',
      voterId: '', // empty string must not be sent under RLS
      addedByStaffId: 'not-a-uuid', // non-UUID must not be sent to UUID FK column
    );

    expect(created.id, '101');
    expect(created.title, 'Broken Pipe');

    final postReq = recordedRequests.singleWhere((r) => r.method == 'POST');
    final payload = Map<String, dynamic>.from(postReq.body as Map);
    expect(payload.containsKey('ward'), isFalse);
    expect(payload.containsKey('citizen_name'), isFalse);
    expect(payload.containsKey('citizen_mobile'), isFalse);
    expect(payload.containsKey('voter_id'), isFalse);
    expect(payload.containsKey('added_by_staff_id'), isFalse);
    expect(payload['location'], 'Sector 5');
    expect(payload['user_name'], 'Ramesh Patil');
    expect(payload['user_id'], '+91 9876543210');
    expect(payload['source'], 'Mobile App');
    expect(payload['tenant_id'], 'tenant-123');

    // Verify DB errors are surfaced instead of swallowed into fake REQ-* models
    final errorHttp = MockClient((request) async {
      return http.Response(
        jsonEncode({'code': 'PGRST204', 'message': 'Schema mismatch'}),
        400,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final failingRepo = ComplaintsRepository(
      client: SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: errorHttp,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
      tenantIdOverride: 'tenant-123',
    );
    await expectLater(
      failingRepo.createComplaint(
        title: 'Fail Check',
        description: 'Should throw',
        category: 'Other',
      ),
      throwsA(isA<PostgrestException>()),
    );
  });

  test('createPersonalRequest sends only valid personal_requests columns and rethrows errors', () async {
    final recordedRequests = <({String method, Uri url, dynamic body})>[];

    final mockHttp = MockClient((request) async {
      final decodedBody = request.body.isNotEmpty ? jsonDecode(request.body) : null;
      recordedRequests.add((method: request.method, url: request.url, body: decodedBody));
      return http.Response(
        jsonEncode({
          'id': 'uuid-pr-1',
          'tenant_id': 'tenant-123',
          'user_id': 'Manual',
          'reporter_name': 'Seema Kulkarni',
          'reporter_mobile': '+91 9988776655',
          'request_type': 'Personal Help',
          'category': 'Personal Help',
          'description': 'School admission letter needed',
          'status': 'Pending',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        }),
        201,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });

    final repo = ComplaintsRepository(
      client: SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: mockHttp,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
      tenantIdOverride: 'tenant-123',
    );

    final created = await repo.createPersonalRequest(
      reporterName: 'Seema Kulkarni',
      reporterMobile: '+91 9988776655',
      requestType: 'Personal Help',
      description: 'School admission letter needed',
      voterId: '452',
      addedByStaffId: 'staff-1',
    );

    expect(created.id, 'pr-uuid-pr-1');
    final payload = Map<String, dynamic>.from(recordedRequests.single.body as Map);
    expect(payload.containsKey('problem'), isFalse);
    expect(payload.containsKey('priority'), isFalse);
    expect(payload.containsKey('photos'), isFalse);
    expect(payload.containsKey('added_by_staff_id'), isFalse);
    expect(payload['voter_id'], 452);
    expect(payload['reporter_name'], 'Seema Kulkarni');
  });

  test('getComplaints queries without broken updated_at delta filter even when cache exists', () async {
    SharedPreferences.setMockInitialValues({
      'ns_delta_data_v1_complaints_tenant-123': jsonEncode([
        {'id': '1', 'problem': 'Old cached issue'}
      ]),
      'ns_delta_sync_v1_complaints_tenant-123': '2026-12-01T00:00:00Z',
    });

    final queriedUrls = <Uri>[];
    final mockHttp = MockClient((request) async {
      queriedUrls.add(request.url);
      return http.Response(
        jsonEncode([
          {
            'id': 202,
            'tenant_id': 'tenant-123',
            'problem': 'Fresh Client Complaint\nSubmitted via web client',
            'category': 'Road',
            'status': 'Pending',
            'location': 'Ward 5',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          }
        ]),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });

    final repo = ComplaintsRepository(
      client: SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: mockHttp,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
      tenantIdOverride: 'tenant-123',
    );

    final results = await repo.getComplaints();
    expect(results.length, 1);
    expect(results.first.title, 'Fresh Client Complaint');
    expect(queriedUrls.single.toString(), isNot(contains('updated_at')));
  });

  testWidgets('NewComplaintBottomSheet keeps sheet open on DB error and closes after real insert',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeComplaintsRepo()..shouldThrowOnCreate = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          complaintsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => NewComplaintBottomSheet.show(ctx),
                child: const Text('Open Form'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Form'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Garbage not collected'),
      'Streetlight failure',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Describe the issue in detail...'),
      'Pole 14 lamp has been dark for two days.',
    );
    await tester.pump(const Duration(milliseconds: 800));

    final submitBtn = find.text('Submit Complaint');
    await tester.scrollUntilVisible(
      submitBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(fakeRepo.createComplaintCalls, 1);
    // Sheet remains open when DB insert throws instead of falsely closing
    expect(find.text('Submit Complaint'), findsOneWidget);

    // Retry succeeds cleanly and closes the bottom sheet
    fakeRepo.shouldThrowOnCreate = false;
    await tester.tap(find.text('Submit Complaint'));
    await tester.pumpAndSettle();

    expect(fakeRepo.createComplaintCalls, 2);
    expect(fakeRepo.complaints.length, 1);
    expect(fakeRepo.complaints.first.title, 'Streetlight failure');
    expect(find.text('Submit Complaint'), findsNothing);
  });

  testWidgets('ComplaintsScreen renders restored classic UI and refreshes externally added complaints',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeComplaintsRepo(
      initialComplaints: [
        ComplaintModel(
          id: '1',
          title: 'Initial Issue',
          description: 'First complaint',
          category: 'Road',
          status: 'Pending',
          createdAt: DateTime.now(),
        ),
      ],
    );

    late WidgetRef capturedRef;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          complaintsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (ctx, ref, _) {
              capturedRef = ref;
              return const ComplaintsScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Initial Issue'), findsOneWidget);
    expect(find.text('Complaints Overview'), findsNothing);

    // Simulate an external client adding a complaint and returning to Complaints screen
    fakeRepo.complaints.insert(
      0,
      ComplaintModel(
        id: '2',
        title: 'Client Portal Issue',
        description: 'Added from web client',
        category: 'Water',
        status: 'Pending',
        createdAt: DateTime.now(),
      ),
    );

    capturedRef.read(activeScreenProvider.notifier).setScreen('dashboard');
    await tester.pump();
    capturedRef.read(activeScreenProvider.notifier).setScreen('complaints');
    await tester.pumpAndSettle();

    expect(find.text('Client Portal Issue'), findsOneWidget);
  });
}
