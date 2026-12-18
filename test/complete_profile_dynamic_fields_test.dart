import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nagarsevak_mobile/core/services/ward_setup_service.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/tenant_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/settings/desktop_ward_setup_section.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeTenantNotifier extends TenantNotifier {
  final TenantModel initialTenant;
  _FakeTenantNotifier(this.initialTenant);

  @override
  TenantState build() {
    TenantModel.activeTenantSnapshot = initialTenant;
    return TenantState(
      tenant: initialTenant,
      isLoading: false,
      featureAccessReady: true,
    );
  }
}

class _EmptyComplaintsRepo extends ComplaintsRepository {
  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async => const [];

  @override
  Future<List<ComplaintModel>> getComplaints({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TenantModel resolved labels have no hardcoded Ward 12 overrides', () {
    const emptyTenant = TenantModel(
      id: 't-1',
      name: 'Office',
      subdomain: 'office',
      config: {},
    );
    expect(emptyTenant.resolvedWardBadge('en'), isNot(contains('12')));
    expect(emptyTenant.resolvedConstituencyLabel('en'), isNot(contains('12')));

    const customTenant = TenantModel(
      id: 't-2',
      name: 'Rajeshwari Office',
      subdomain: 'rajeshwari',
      config: {
        'ward_number': '42',
        'ward_name': 'Kothrud East',
        'assembly_constituency': '210 - Kothrud',
      },
    );
    expect(customTenant.resolvedWardBadge('en'), 'Ward 42');
    expect(customTenant.resolvedConstituencyLabel('en'), 'Ward 42 • Kothrud East');
    expect(customTenant.assemblyConstituency, '210 - Kothrud');

    final seeded = WardSetupConfig.fromTenantModel(customTenant);
    expect(seeded.wardNumbers, ['Ward 42']);
    expect(seeded.wardAreas, ['Kothrud East']);
    expect(seeded.wardNumbers, isNot(contains('Ward 1')));
    expect(seeded.wardAreas, isNot(contains('Dhankawadi')));
  });

  test('WardSetupService persists and reloads added Complete Profile fields in tenants.config', () async {
    SharedPreferences.setMockInitialValues({});

    Map<String, dynamic> storedConfig = {
      'nagarsevak_name_english': 'Test Office',
      'disabled_features': ['sms'],
    };
    final requests = <({String method, Uri url, dynamic body})>[];

    final mockHttp = MockClient((request) async {
      final body = request.body.isNotEmpty ? jsonDecode(request.body) : null;
      requests.add((method: request.method, url: request.url, body: body));
      if (request.method == 'PATCH') {
        final map = Map<String, dynamic>.from(body as Map);
        storedConfig = Map<String, dynamic>.from(map['config'] as Map);
        return http.Response(
          jsonEncode({'config': storedConfig}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({'config': storedConfig}),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });

    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: mockHttp,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

    final updated = const WardSetupConfig(
      isComplete: true,
      complaintTypes: ['Water Supply', 'Tree Fall'],
      wardNumbers: ['Ward 77A'],
      wardSocieties: {'Ward 77A': ['Greenwoods CHS']},
      letterTypes: ['Residence Certificate', 'No Objection Letter'],
      visitPurposes: ['Meeting', 'Pension Inquiry'],
      schemeCategories: ['Housing', 'Senior Welfare'],
      meetingTypes: ['General Body', 'Zone Committee'],
      officeDepartments: ['Municipal', 'Fire Brigade'],
      eventTypes: ['Public Meeting', 'Blood Donation Camp'],
      galleryCategories: ['Event', 'Inauguration'],
      ngoTypes: ['NGO', 'Mahila Bachat Gat'],
      voterFormTypes: ['Form 6', 'Form 8A'],
      wardAreas: ['Model Colony'],
    );

    final merged = await WardSetupService.save('tenant-77', updated, client: client);
    expect(merged, isNotNull);
    expect(merged!['nagarsevak_name_english'], 'Test Office');
    expect(merged['disabled_features'], ['sms']);
    expect(requests.any((r) => r.method == 'PATCH'), isTrue);

    final reloaded = await WardSetupService.load('tenant-77', client: client);
    expect(reloaded.isComplete, isTrue);
    expect(reloaded.complaintTypes, contains('Tree Fall'));
    expect(reloaded.wardNumbers, ['Ward 77A']);
    expect(reloaded.wardSocieties['Ward 77A'], ['Greenwoods CHS']);
    expect(reloaded.letterTypes, contains('No Objection Letter'));
    expect(reloaded.visitPurposes, contains('Pension Inquiry'));
    expect(reloaded.schemeCategories, contains('Senior Welfare'));
    expect(reloaded.meetingTypes, contains('Zone Committee'));
    expect(reloaded.officeDepartments, contains('Fire Brigade'));
    expect(reloaded.eventTypes, contains('Blood Donation Camp'));
    expect(reloaded.galleryCategories, contains('Inauguration'));
    expect(reloaded.ngoTypes, contains('Mahila Bachat Gat'));
    expect(reloaded.voterFormTypes, contains('Form 8A'));
    expect(reloaded.wardAreas, ['Model Colony']);
  });

  testWidgets('Adding fields in Complete Profile updates module forms without hardcoded overrides', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const tenant = TenantModel(
      id: 'tenant-custom-99',
      name: 'Kothrud Office',
      subdomain: 'kothrud',
      config: {
        'ward_number': '99',
        'ward_name': 'Kothrud',
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tenantProvider.overrideWith(() => _FakeTenantNotifier(tenant)),
          complaintsRepoProvider.overrideWithValue(_EmptyComplaintsRepo()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  DesktopWardSetupSection(),
                  Divider(),
                  NewComplaintBottomSheet(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Seeded ward from tenant profile must appear immediately, without Sector 5
    expect(find.text('Ward 99'), findsWidgets);
    expect(find.text('Sector 5'), findsNothing);

    // Add a new Complaint Type via Complete Profile input
    await tester.enterText(
      find.widgetWithText(TextField, 'Add complaint type (e.g. Water Supply)'),
      'Fallen Tree Removal',
    );
    await tester.tap(find.text('Add Type'));
    await tester.pumpAndSettle();

    // Add a new Ward Number via Complete Profile input
    await tester.enterText(
      find.widgetWithText(TextField, 'Add ward number / sector (e.g. Ward 5)'),
      'Prabhag 99B',
    );
    await tester.tap(find.text('Add Ward'));
    await tester.pumpAndSettle();

    expect(find.text('Fallen Tree Removal'), findsWidgets);
    expect(find.text('Prabhag 99B'), findsWidgets);

    // Confirm NewComplaintBottomSheet Complaint Type & Ward dropdowns contain the newly added items
    final otherFinder = find.text('Other').first;
    await tester.ensureVisible(otherFinder);
    await tester.pumpAndSettle();
    await tester.tap(otherFinder);
    await tester.pumpAndSettle();
    expect(find.text('Fallen Tree Removal'), findsWidgets);

    // Select newly added type from the open dropdown overlay cleanly
    final itemToSelect = find.text('Fallen Tree Removal').last;
    await tester.ensureVisible(itemToSelect);
    await tester.pumpAndSettle();
    await tester.tap(itemToSelect);
    await tester.pumpAndSettle();

    // Open Ward dropdown in NewComplaintBottomSheet
    final wardFinder = find.text('Ward 99').last;
    await tester.ensureVisible(wardFinder);
    await tester.pumpAndSettle();
    await tester.tap(wardFinder);
    await tester.pumpAndSettle();
    expect(find.text('Prabhag 99B'), findsWidgets);
    expect(find.text('Sector 5'), findsNothing);
  });

  test('WardSetupConfig equality ignores unrelated TenantModel profile updates', () {
    const t1 = TenantModel(
      id: 't-eq',
      name: 'Office',
      subdomain: 'office',
      config: {
        'profile_image_url': 'a.png',
        'ward_number': '10',
        'ward_name': 'Shivaji Nagar',
      },
    );
    const t2 = TenantModel(
      id: 't-eq',
      name: 'Office Renamed',
      subdomain: 'office',
      config: {
        'profile_image_url': 'b.png',
        'party_logo_url': 'party.png',
        'ward_number': '10',
        'ward_name': 'Shivaji Nagar',
      },
    );

    final c1 = WardSetupConfig.fromTenantModel(t1);
    final c2 = WardSetupConfig.fromTenantModel(t2);
    expect(c1, equals(c2));
    expect(c1.hashCode, equals(c2.hashCode));
  });

  testWidgets('Scrollable Complete Profile lazily virtualizes cards and caps long lists cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final manySocieties = List.generate(45, (i) => 'Society ${i + 1}');
    final tenant = TenantModel(
      id: 't-scroll-1',
      name: 'Test Office',
      subdomain: 'test',
      config: {
        'ward_setup': {
          'isComplete': true,
          'wardNumbers': ['Ward 5'],
          'wardSocieties': {'Ward 5': manySocieties},
        },
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tenantProvider.overrideWith(() => _FakeTenantNotifier(tenant)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DesktopWardSetupSection(
              scrollable: true,
              padding: const EdgeInsets.all(20),
              headerWidgets: const [
                Text('Header Banner'),
              ],
              footerWidgets: const [
                Text('Footer Action'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Header Banner'), findsOneWidget);
    expect(find.text('Requests & Complaints — Complaint Types'), findsOneWidget);
    // Later off-screen cards must NOT be eagerly built before scrolling.
    expect(find.text('Footer Action'), findsNothing);

    // Scroll down to Societies card and verify >30 items cap to +15 more
    await tester.scrollUntilVisible(
      find.text('+15 more'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('+15 more'), findsOneWidget);
    expect(find.text('Society 45'), findsNothing);

    await tester.tap(find.text('+15 more'));
    await tester.pump();
    expect(find.text('Society 45'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);
  });
}
