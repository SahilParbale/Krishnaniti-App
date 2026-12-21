import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nagarsevak_mobile/core/theme/app_theme.dart';
import 'package:nagarsevak_mobile/data/models/gb_register_entry_model.dart';
import 'package:nagarsevak_mobile/data/repositories/gb_register_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/gb_register/gb_register_screen.dart';
import 'package:nagarsevak_mobile/data/models/sadasya_model.dart';
import 'package:nagarsevak_mobile/data/repositories/sadasya_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/sadasya/sadasya_screen.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/presentation/desktop/shell/desktop_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/desktop/shell/desktop_sidebar.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/dashboard/desktop_dashboard_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/complaints/desktop_complaints_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/letters/desktop_letters_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/auth/desktop_login_screen.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/political/desktop_analysis_strategy_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/ward_budget/desktop_ward_budget_view.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_budget/ward_budget_screen.dart';
import 'package:nagarsevak_mobile/data/models/ward_budget_model.dart';
import 'package:nagarsevak_mobile/presentation/screens/newspaper/newspaper_clippings_screen.dart';
import 'package:nagarsevak_mobile/data/models/newspaper_clipping_model.dart';
import 'package:nagarsevak_mobile/data/repositories/newspaper_clippings_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/content_studio/ai_content_studio_screen.dart';
import 'package:nagarsevak_mobile/data/models/ai_content_model.dart';
import 'package:nagarsevak_mobile/data/repositories/ai_content_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/events/events_screen.dart';
import 'package:nagarsevak_mobile/data/models/event_model.dart';
import 'package:nagarsevak_mobile/data/repositories/events_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/gallery/gallery_screen.dart';
import 'package:nagarsevak_mobile/data/models/gallery_model.dart';
import 'package:nagarsevak_mobile/data/repositories/gallery_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/surveys/surveys_screen.dart';
import 'package:nagarsevak_mobile/data/models/survey_model.dart';
import 'package:nagarsevak_mobile/data/repositories/surveys_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/voters/voters_screen.dart';
import 'package:nagarsevak_mobile/data/models/paginated_result.dart';
import 'package:nagarsevak_mobile/data/models/voter_model.dart';
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/team/team_screen.dart';
import 'package:nagarsevak_mobile/data/models/team_model.dart';
import 'package:nagarsevak_mobile/data/repositories/team_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/opposition/opposition_screen.dart';
import 'package:nagarsevak_mobile/data/models/opposition_model.dart';
import 'package:nagarsevak_mobile/data/repositories/opposition_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/social_organizations/social_organizations_screen.dart';
import 'package:nagarsevak_mobile/data/models/social_organization_model.dart';
import 'package:nagarsevak_mobile/data/repositories/social_organization_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/housing_societies/housing_societies_screen.dart';
import 'package:nagarsevak_mobile/data/models/housing_society_model.dart';
import 'package:nagarsevak_mobile/data/repositories/housing_society_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/duplicate_voters/duplicate_voters_screen.dart';
import 'package:nagarsevak_mobile/data/models/duplicate_voter_group_model.dart';
import 'package:nagarsevak_mobile/data/repositories/duplicate_voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/voice/conference_room_screen.dart';
import 'package:nagarsevak_mobile/data/repositories/conference_repository.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_filter_pickers.dart';
import 'package:nagarsevak_mobile/presentation/navigation/curved_bottom_bar.dart';
import 'package:nagarsevak_mobile/data/repositories/ward_budget_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/ward/desktop_provisions_view.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_provisions/ward_provisions_screen.dart';
import 'package:nagarsevak_mobile/data/models/ward_provision_model.dart';
import 'package:nagarsevak_mobile/data/repositories/ward_provisions_repository.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/letter_type_manager_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/complaint_detail_screen.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_dropdown.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/navigation/app_drawer.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';

class FakeLoggedInAuthNotifier extends AuthNotifier {
  @override
  AsyncValue<UserModel?> build() {
    return AsyncValue.data(
      UserModel(
        id: 'test-admin-id',
        name: 'Test Administrator',
        email: 'admin@test.gov',
        role: 'admin',
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DesktopScaffold renders DesktopSidebar and DesktopDashboardView on desktop width', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: const MaterialApp(
          home: DesktopScaffold(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopScaffold), findsOneWidget);
    expect(find.byType(DesktopSidebar), findsOneWidget);
    expect(find.byType(DesktopDashboardView), findsOneWidget);
  });

  testWidgets('DesktopLoginScreen renders role selection and login form matching Login.tsx', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DesktopLoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopLoginScreen), findsOneWidget);
    expect(find.text('Nagarsevak'), findsOneWidget);
    expect(find.text('Amdar'), findsOneWidget);

    // Tap Nagarsevak role card to enter Step 2
    await tester.tap(find.text('Nagarsevak'));
    await tester.pump();

    expect(find.text('Back to Role Selection'), findsOneWidget);
    expect(find.text('Email / Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('DesktopComplaintsView renders tabs, filters, and action buttons matching ComplaintList.tsx', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DesktopComplaintsView(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopComplaintsView), findsOneWidget);
    expect(find.text('Requests & Complaints'), findsOneWidget);
    expect(find.text('Area Complaints'), findsOneWidget);
    expect(find.text('Personal Requests'), findsOneWidget);
    expect(find.text('New Complaint'), findsOneWidget);
    expect(find.text('All'), findsWidgets);
    expect(find.text('Pending'), findsWidgets);
    expect(find.text('Assigned'), findsWidgets);
    expect(find.text('In Progress'), findsWidgets);
    expect(find.text('Resolved'), findsWidgets);
    expect(find.textContaining('Found:'), findsOneWidget);
  });

  testWidgets('DesktopLettersView renders tabs, filters, and action buttons matching LetterDashboard.tsx', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DesktopLettersView(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopLettersView), findsOneWidget);
    expect(find.text('Letters Dashboard'), findsOneWidget);
    expect(find.text('Manage Types'), findsOneWidget);
    expect(find.text('New Request'), findsOneWidget);
    expect(find.text('Download Report'), findsWidgets);
    expect(find.textContaining('Found:'), findsOneWidget);
  });

  testWidgets('DesktopLoginScreen renders role selection without demo login button', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DesktopLoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopLoginScreen), findsOneWidget);
    expect(find.text('Instant Demo Login (demo_nagarsevak@demo.com)'), findsNothing);
    expect(find.text('Nagarsevak'), findsOneWidget);
  });

  testWidgets('DesktopAnalysisStrategyView renders area selector cleanly', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DesktopAnalysisStrategyView(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DesktopAnalysisStrategyView), findsOneWidget);
    expect(find.text('Select or Search Area'), findsOneWidget);
    expect(find.text('Generate Intelligence Report'), findsOneWidget);
  });

  testWidgets('ComplaintDetailScreen renders responsive layout matching web version', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final complaint = ComplaintModel(
      id: 'pr-101',
      title: 'Need Medical Assistance for Senior Citizen',
      description: 'Request for medical wheelchair and monthly checkup assistance.',
      category: 'Personal Help',
      status: 'InProgress',
      citizenName: 'Sunita Patil',
      citizenMobile: '9876543210',
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          home: ComplaintDetailScreen(
            complaint: complaint,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify dynamic back label for pr- ID
    expect(find.text('Back to Personal Requests'), findsOneWidget);

    // Verify title and description
    expect(find.text('Need Medical Assistance for Senior Citizen'), findsOneWidget);
    expect(find.text('Request for medical wheelchair and monthly checkup assistance.'), findsOneWidget);

    // Verify Personal Help badge
    expect(find.text('Personal Help'), findsOneWidget);

    // Verify Manage Ticket & Ticket Details sections
    expect(find.text('Manage Ticket'), findsOneWidget);
    expect(find.text('Ticket Details'), findsOneWidget);
    expect(find.text('#pr-101'), findsOneWidget);
    expect(find.text('Sunita Patil'), findsOneWidget);
  });

  testWidgets('LetterTypeManagerSheet.show opens centered Dialog on desktop matching LetterTypeManager.tsx', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => LetterTypeManagerSheet.show(ctx),
                child: const Text('Open Letter Types'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Letter Types'));
    await tester.pumpAndSettle();

    // Verify it opened as a centered Dialog on desktop
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Letter Types Manager'), findsOneWidget);
    expect(find.text('Add New Type'), findsOneWidget);

    // Tap Add New Type to test desktop modal
    await tester.tap(find.text('Add New Type'));
    await tester.pumpAndSettle();

    expect(find.text('Name (English) *'), findsOneWidget);
    expect(find.text('Name (Marathi)'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
  });

  testWidgets('LetterTypeManagerSheet.show opens BottomSheet on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => LetterTypeManagerSheet.show(ctx),
                child: const Text('Open Letter Types'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Letter Types'));
    await tester.pumpAndSettle();

    // Verify it opened as a BottomSheet on mobile
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Letter Types Manager'), findsOneWidget);
  });

  testWidgets('NewComplaintBottomSheet.show adapts to Dialog on desktop', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => NewComplaintBottomSheet.show(ctx),
                child: const Text('Open New Complaint'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open New Complaint'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('AppDropdown opens anchored dropdown menu directly below the field on desktop', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    String? selectedValue = 'Pending';

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(40),
                child: AppDropdown<String>(
                  value: selectedValue,
                  items: const [
                    DropdownMenuItem(value: 'Pending', child: Text('Pending')),
                    DropdownMenuItem(value: 'InProgress', child: Text('In Progress')),
                    DropdownMenuItem(value: 'Resolved', child: Text('Resolved')),
                  ],
                  onChanged: (val) {
                    setState(() => selectedValue = val);
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
    await tester.pump();

    // Verify initial dropdown button
    expect(find.text('Pending'), findsOneWidget);

    // Tap to open dropdown
    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();

    // Verify it opened as an anchored menu, NOT a modal Dialog, and NOT a BottomSheet
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('Resolved'), findsOneWidget);

    // Tap 'Resolved'
    await tester.tap(find.text('Resolved'));
    await tester.pumpAndSettle();

    expect(selectedValue, 'Resolved');
  });

  testWidgets('DesktopWardBudgetView KPI cards remain compact with prominent metric text on wide desktop', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeWardBudgetRepository([
      WardBudgetModel(
        id: 'b1',
        financialYear: '2024-2025',
        category: 'NAGARSEVAK',
        totalAllocation: 1675000,
        utilizedAmount: 7384499,
        area: 'Dattnagar',
        status: 'Allocated',
        createdAt: '2024-06-01T00:00:00Z',
        updatedAt: '2024-06-01T00:00:00Z',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          wardBudgetRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DesktopWardBudgetView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final metricText = tester.widget<Text>(find.text('₹73,84,499').first);
    expect(metricText.style?.fontSize, greaterThanOrEqualTo(28));

    final allocatedFinder = find.text('₹16,75,000').first;
    final cardBox = tester.getSize(
      find.ancestor(of: allocatedFinder, matching: find.byType(Container)).first,
    );
    expect(cardBox.height, lessThanOrEqualTo(140));
    expect(find.text('440.9%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AppTheme uses bundled NotoSans with NotoSansDevanagari fallback across textTheme', () {
    final theme = AppTheme.lightTheme;
    expect(theme.textTheme.bodyMedium?.fontFamily, equals('NotoSans'));
    expect(
      theme.textTheme.bodyMedium?.fontFamilyFallback,
      contains('NotoSansDevanagari'),
    );
    expect(theme.textTheme.headlineMedium?.fontFamily, equals('NotoSans'));
    expect(
      theme.textTheme.headlineMedium?.fontFamilyFallback,
      contains('NotoSansDevanagari'),
    );
    expect(AppTheme.monoFontFallback, containsAll(['monospace', 'NotoSans', 'NotoSansDevanagari']));
  });

  testWidgets('SadasyaScreen uses two AppDropdown filters for Members and Area on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeSadasyaRepository(
      members: [
        SadasyaModel(
          id: '1',
          name: 'Ramesh Kulkarni',
          mobile: '9822000001',
          address: 'Main Road',
          area: 'Shivaji Nagar',
          isVoter: true,
          registeredAt: DateTime(2026, 1, 1),
        ),
        SadasyaModel(
          id: '2',
          name: 'Suresh Patil',
          mobile: '9822000002',
          address: 'Station Road',
          area: 'Gandhi Chowk',
          isVoter: false,
          registeredAt: DateTime(2026, 1, 2),
        ),
      ],
      areas: {'Shivaji Nagar': 1, 'Gandhi Chowk': 1},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          sadasyaRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: SadasyaScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Members (2)'), findsOneWidget);
    expect(find.text('All Areas'), findsOneWidget);

    await tester.tap(find.text('All Members (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Filter by Members'), findsOneWidget);
    expect(find.text('Registered Voters (1)'), findsOneWidget);
    expect(find.text('Party Members Only (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GbRegisterScreen uses AppDropdown for Meeting Types filter on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeGbRegisterRepository([
      GbRegisterEntryModel(
        id: '1',
        meetingType: 'GB',
        meetingDate: '2026-01-15',
        subject: 'Water Supply Upgrade',
        description: 'Pipeline renewal',
        department: 'Water Works',
        area: 'Shivaji Nagar',
        status: 'Raised',
        createdAt: '2026-01-15T10:00:00Z',
      ),
      GbRegisterEntryModel(
        id: '2',
        meetingType: 'Standing Committee',
        meetingDate: '2026-02-10',
        subject: 'Road Concretization',
        description: 'Main road work',
        department: 'PWD',
        area: 'Gandhi Chowk',
        status: 'Action Taken',
        createdAt: '2026-02-10T10:00:00Z',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          gbRegisterRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: GbRegisterScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(3));
    expect(find.text('All Meetings (2)'), findsOneWidget);

    await tester.tap(find.text('All Meetings (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Filter by Meeting Type'), findsOneWidget);
    expect(find.text('GB (1)'), findsOneWidget);
    expect(find.text('Standing Committee (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WardProvisionsScreen defaults to Cards View with filters and toggles to Report Table on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeWardProvisionsRepository([
      const WardProvisionModel(
        id: 'prov-1',
        title: 'Concrete Road Widening',
        description: 'Main market stretch resurfacing',
        requestedAmount: 1500000,
        sanctionedAmount: 1200000,
        requestedDate: '2024-06-10',
        sanctionedDate: '2024-07-01',
        status: 'Approved',
        financialYear: '2024-2025',
        category: 'Roads',
        area: 'Shivaji Nagar',
        letterReference: 'PMC/2024/101',
      ),
      const WardProvisionModel(
        id: 'prov-2',
        title: 'Drainage Line Repair',
        requestedAmount: 500000,
        requestedDate: '2024-08-05',
        status: 'Pending',
        financialYear: '2024-2025',
        category: 'Drainage',
        area: 'Gandhi Chowk',
        letterReference: 'PMC/2024/102',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          wardProvisionsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: WardProvisionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cards View'), findsOneWidget);
    expect(find.text('Report Table'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('Concrete Road Widening'), findsOneWidget);
    expect(find.text('Drainage Line Repair'), findsOneWidget);
    expect(find.text('All Status'), findsOneWidget);

    await tester.tap(find.text('Report Table'));
    await tester.pumpAndSettle();

    expect(find.byType(DataTable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DesktopProvisionsView defaults to Card Grid with filters and toggles to Table', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeWardProvisionsRepository([
      const WardProvisionModel(
        id: 'prov-1',
        title: 'Concrete Road Widening',
        requestedAmount: 1500000,
        sanctionedAmount: 1500000,
        requestedDate: '2024-06-10',
        status: 'Approved',
        financialYear: '2024-2025',
        category: 'Roads',
        area: 'Shivaji Nagar',
        letterReference: 'PMC/2024/101',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          wardProvisionsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DesktopProvisionsView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Grid'), findsOneWidget);
    expect(find.text('Table'), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);

    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();

    expect(find.byType(DataTable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WardBudgetScreen renders compact summary strip and 2-row filters on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeWardBudgetRepository([
      const WardBudgetModel(
        id: 'b-1',
        financialYear: '2024-2025',
        category: 'Roads & Drains',
        totalAllocation: 1685000,
        utilizedAmount: 7385519,
        area: 'Shivaji Nagar',
        status: 'Allocated',
        createdAt: '2024-06-01T00:00:00Z',
        updatedAt: '2024-06-01T00:00:00Z',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          wardBudgetRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: WardBudgetScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cards View'), findsOneWidget);
    expect(find.text('Report Table'), findsOneWidget);
    expect(find.text('All Areas'), findsOneWidget);
    expect(find.text('FY 2024-2025'), findsNWidgets(2));
    expect(find.text('Roads & Drains'), findsOneWidget);

    final summaryStripBox = tester.getSize(
      find.ancestor(of: find.text('438.3% utilized'), matching: find.byType(Container)).first,
    );
    expect(summaryStripBox.height, lessThanOrEqualTo(160));
    expect(tester.takeException(), isNull);
  });

  testWidgets('NewspaperClippingsScreen uses compact dropdown and date filters without FilterChip strip on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeNewspaperClippingsRepository([
      const NewspaperClippingModel(
        id: 'nc-1',
        title: 'Water Pipeline Inauguration',
        titleMarathi: 'पाणी पुरवठा उद्घाटन',
        newspaper: 'Sakal',
        date: '2026-04-10',
        sentiment: 'positive',
        imageUrl: '',
        description: 'New line inaugurated in ward',
        descriptionMarathi: '',
      ),
      const NewspaperClippingModel(
        id: 'nc-2',
        title: 'Streetlight Maintenance Drive',
        titleMarathi: '',
        newspaper: 'Lokmat',
        date: '2026-04-12',
        sentiment: 'negative',
        imageUrl: '',
        description: 'Repair requested by residents',
        descriptionMarathi: '',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          newspaperClippingsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: NewspaperClippingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FilterChip), findsNothing);
    expect(find.text('Cards View'), findsNothing);
    expect(find.text('Report Table'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All News (2)'), findsOneWidget);
    expect(find.text('All Papers (2)'), findsOneWidget);
    expect(find.text('Filter by date...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AiContentStudioScreen uses Letters-style AppSegmentedTabToggle for Create Content and History', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeAiContentRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          aiContentRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AiContentStudioScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppSegmentedTabToggle), findsOneWidget);
    expect(find.text('Create Content'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();

    expect(find.text('Search drafts or topics...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EventsScreen uses Letters-style AppSegmentedTabToggle and dropdown filters without ChoiceChip strip', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeEventsRepository([
      EventModel(
        id: 'ev-1',
        title: 'Ward Health Camp',
        titleMr: '',
        description: 'Free general checkup camp',
        eventDate: DateTime(2026, 5, 12),
        eventTime: '10:00',
        location: 'Community Hall',
        locationMr: '',
        type: EventType.healthCamp,
        area: 'Shivaji Nagar',
        createdAt: DateTime(2026, 5, 1),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          eventsRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: EventsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Cards View'), findsNothing);
    expect(find.text('Report Table'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Types'), findsOneWidget);
    expect(find.text('All Areas'), findsOneWidget);
    expect(find.text('Ward Health Camp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GalleryScreen uses compact Category dropdown and Date filter without ChoiceChip or Table toggle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeGalleryRepository([
      GalleryItemModel(
        id: 'g-1',
        title: 'Garden Inauguration',
        titleMr: '',
        category: GalleryCategory.event,
        imageUrl: '',
        description: 'New public park opening',
        descriptionMr: '',
        date: DateTime(2026, 4, 20),
        location: 'Shivaji Nagar',
        viewsCount: 15,
        createdAt: DateTime(2026, 4, 20),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          galleryRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: GalleryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Cards View'), findsNothing);
    expect(find.text('Report Table'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsOneWidget);
    expect(find.text('All Categories (1)'), findsOneWidget);
    expect(find.text('Filter by date...'), findsOneWidget);
    expect(find.text('Garden Inauguration'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SurveysScreen uses compact Status and Area dropdowns without ChoiceChip or Table toggle on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeRepo = _FakeSurveysRepository([
      SurveyModel(
        id: 's-1',
        title: 'Water Supply Feedback',
        description: 'Evening supply pressure survey',
        area: 'Shivaji Nagar',
        questions: const [],
        targetSampleSize: 200,
        status: 'Active',
        createdAt: DateTime(2026, 4, 15),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          surveysRepoProvider.overrideWithValue(fakeRepo),
          votersRepoProvider.overrideWithValue(_FakeVotersCountRepository()),
        ],
        child: const MaterialApp(
          home: SurveysScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Cards View'), findsNothing);
    expect(find.text('Report Table'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Status (1)'), findsOneWidget);
    expect(find.text('All Areas'), findsOneWidget);
    expect(find.text('Water Supply Feedback'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('VotersScreen uses compact Stance and Booth dropdowns without ChoiceChip or Table toggle on mobile', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final fakeVotersRepo = _FakeVotersScreenRepository([
      VoterModel(
        id: 'v-1',
        nameMarathi: 'रमेश कुलकर्णी',
        nameEnglish: 'Ramesh Kulkarni',
        epicNo: 'ABC1234567',
        booth: 'Booth 12',
        serialNo: 45,
        address: 'Main Road, Shivaji Nagar',
        age: 42,
        gender: 'M',
        favour: 'Favourable',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          votersRepoProvider.overrideWithValue(fakeVotersRepo),
        ],
        child: const MaterialApp(
          home: VotersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Voters'), findsOneWidget);
    expect(find.text('All Booths'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TeamScreen uses compact Category and Area dropdowns without ChoiceChip or Table view on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleMembers = [
      TeamMemberModel(
        id: 't1',
        name: 'Ramesh Deshmukh',
        mobile: '9876543210',
        role: 'Office Admin',
        area: 'Sector 1',
        category: 'Office',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          teamRepoProvider.overrideWithValue(_FakeTeamRepository(sampleMembers)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const TeamScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Team'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OppositionScreen uses compact Type and Party dropdowns without chips or Table view on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleMembers = [
      OppositionMemberModel(
        id: 'o1',
        name: 'Vikas Pawar',
        mobile: '9876501234',
        party: 'INC',
        role: 'Candidate',
        area: 'Sector 2',
        isCandidate: true,
        createdAt: DateTime(2025, 1, 10),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          oppositionRepoProvider.overrideWithValue(_FakeOppositionRepository(sampleMembers)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const OppositionScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Types'), findsOneWidget);
    expect(find.text('All Parties'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SocialOrganizationsScreen uses compact Type and Status dropdowns without chips or Table view on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleOrgs = [
      SocialOrganizationModel(
        id: 'so1',
        name: 'Yuva Mitra Mandal',
        type: 'ganpati_mandal',
        presidentName: 'Ajay Kulkarni',
        presidentMobile: '9822001122',
        membersCount: 45,
        area: 'Sector 1',
        status: 'Active',
        createdAt: DateTime(2025, 1, 10),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          socialOrgRepoProvider.overrideWithValue(_FakeSocialOrgRepository(sampleOrgs)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SocialOrganizationsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Types'), findsOneWidget);
    expect(find.text('All Status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HousingSocietiesScreen uses pinned 2-row filters without Table toggle on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleSocieties = [
      HousingSocietyModel(
        id: 'hs1',
        name: 'Shanti Niketan CHS',
        chairmanName: 'Suresh Joshi',
        chairmanMobile: '9811122233',
        voterCount: 120,
        favourableVoterCount: 80,
        area: 'Sector 1',
        status: 'Active',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          housingSocietyRepoProvider.overrideWithValue(_FakeHousingSocietyRepository(sampleSocieties)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HousingSocietiesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(AppDropdown<String>), findsNWidgets(2));
    expect(find.text('All Status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DuplicateVotersScreen uses compact Match Criteria dropdown and summary strip without ChoiceChip on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleVoters = [
      VoterModel(
        id: 'dv1',
        epicNo: 'ABC1234561',
        nameEnglish: 'Sunil Patil',
        nameMarathi: 'सुनील पाटील',
        age: 35,
        gender: 'M',
        address: 'Sector 1',
        booth: 'Booth 12',
        serialNo: 101,
      ),
      VoterModel(
        id: 'dv2',
        epicNo: 'ABC1234562',
        nameEnglish: 'Sunil Patil',
        nameMarathi: 'सुनील पाटील',
        age: 35,
        gender: 'M',
        address: 'Sector 1',
        booth: 'Booth 12',
        serialNo: 102,
      ),
    ];

    final groups = [
      DuplicateVoterGroupModel(
        normalizedKey: 'sunil patil',
        displayName: 'Sunil Patil',
        matchType: 'name',
        voters: sampleVoters,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          duplicateVotersRepoProvider.overrideWithValue(_FakeDuplicateVotersRepository(groups)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DuplicateVotersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(AppDropdown<String>), findsOneWidget);
    expect(find.text('Same Full Name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ConferenceRoomScreen uses Letters-style AppSegmentedTabToggle without DataTable toggle on mobile', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final sampleMeetings = [
      ConferenceMeetingModel(
        id: 'cm1',
        title: 'Ward Review Meeting',
        meetLink: 'https://meet.jit.si/nagarsevak-ward-review',
        scheduledAt: DateTime(2027, 2, 10, 11, 0),
        createdAt: DateTime(2026, 12, 1),
        status: 'scheduled',
        invitedCount: 15,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
          conferenceRepoProvider.overrideWithValue(_FakeConferenceRepository(sampleMeetings)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ConferenceRoomScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppSegmentedTabToggle), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CurvedBottomBar renders seamlessly merged notch and keeps nested FAB above bar when extendBody is true', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          extendBody: true,
          body: Builder(
            builder: (ctx) {
              final mq = MediaQuery.of(ctx);
              const barClearance = 64.0 + 12.0;
              return MediaQuery(
                data: mq.copyWith(
                  padding: mq.padding.copyWith(bottom: barClearance),
                  viewPadding: mq.viewPadding.copyWith(bottom: barClearance),
                ),
                child: Scaffold(
                  body: const Center(child: Text('Body Content')),
                  floatingActionButton: FloatingActionButton.extended(
                    onPressed: () {},
                    label: const Text('New'),
                  ),
                ),
              );
            },
          ),
          bottomNavigationBar: CurvedBottomBar(
            currentIndex: 0,
            onTap: (_) {},
            onFabTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final barRect = tester.getRect(find.byType(CurvedBottomBar));
    final innerFabRect = tester.getRect(find.byType(FloatingActionButton));
    expect(innerFabRect.bottom, lessThanOrEqualTo(barRect.top + 22.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('NagarsevakAppDrawer opens scrolled directly to active lower page', (tester) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final scaffoldKey = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            key: scaffoldKey,
            drawer: const NagarsevakAppDrawer(),
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(scaffoldKey)),
    );
    container.read(activeScreenProvider.notifier).pushScreen('conference_room');
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();

    final drawerFinder = find.byType(NagarsevakAppDrawer);
    expect(drawerFinder, findsOneWidget);

    final conferenceFinder = find.descendant(
      of: drawerFinder,
      matching: find.text('Conference Room'),
    );
    expect(conferenceFinder, findsOneWidget);
    final conferenceRect = tester.getRect(conferenceFinder);
    expect(conferenceRect.top, greaterThanOrEqualTo(0.0));
    expect(conferenceRect.bottom, lessThanOrEqualTo(640.0));

    final scrollable = find.descendant(
      of: drawerFinder,
      matching: find.byType(SingleChildScrollView),
    );
    final scrollView = tester.widget<SingleChildScrollView>(scrollable);
    expect(scrollView.controller!.offset, greaterThan(0.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('DesktopSidebar auto-expands group and scrolls to active page when changed', (tester) async {
    tester.view.physicalSize = const Size(1280, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(FakeLoggedInAuthNotifier.new),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Row(
              children: [
                DesktopSidebar(
                  isCollapsed: false,
                  onToggleCollapse: () {},
                ),
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sidebarFinder = find.byType(DesktopSidebar);
    expect(
      find.descendant(of: sidebarFinder, matching: find.text('Conference Room')),
      findsNothing,
    );

    final container = ProviderScope.containerOf(
      tester.element(sidebarFinder),
    );
    container.read(activeScreenProvider.notifier).pushScreen('conference_room');
    await tester.pumpAndSettle();

    final conferenceFinder = find.descendant(
      of: sidebarFinder,
      matching: find.text('Conference Room'),
    );
    expect(conferenceFinder, findsOneWidget);
    final conferenceRect = tester.getRect(conferenceFinder);
    expect(conferenceRect.top, greaterThanOrEqualTo(0.0));
    expect(conferenceRect.bottom, lessThanOrEqualTo(640.0));
    expect(tester.takeException(), isNull);
  });
}

class _FakeVotersScreenRepository implements VotersRepository {
  final List<VoterModel> _voters;
  _FakeVotersScreenRepository(this._voters);

  @override
  Future<PaginatedResult<VoterModel>> getPaginatedVoters({
    int page = 1,
    int pageSize = 25,
    String? query,
    String? boothFilter,
    String? favourFilter,
    String? genderFilter,
    String? ageRangeFilter,
    String? addressFilter,
    String? houseNoFilter,
    String? casteFilter,
    bool isFriendOnly = false,
  }) async =>
      PaginatedResult<VoterModel>(
        items: _voters,
        totalCount: _voters.length,
        currentPage: page,
        pageSize: pageSize,
      );

  @override
  Future<Map<String, int>> getVotersStats() async => {
        'total': _voters.length,
        'favourable': 1,
        'neutral': 0,
        'booths': 1,
      };

  @override
  Future<List<String>> getBoothsList() async => const ['Booth 12'];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSurveysRepository implements SurveysRepository {
  final List<SurveyModel> _surveys;
  _FakeSurveysRepository(this._surveys);

  @override
  Future<List<SurveyModel>> getSurveys({
    String? searchQuery,
    String? areaFilter,
    String? statusFilter,
  }) async =>
      _surveys;

  @override
  Future<Map<String, int>> getAreasWithCount() async => {'Shivaji Nagar': 1};

  @override
  Future<List<SurveyResponseModel>> getResponses(String surveyId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVotersCountRepository implements VotersRepository {
  @override
  Future<int> getVotersCount({bool forceRefresh = false}) async => 42560;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGalleryRepository implements GalleryRepository {
  final List<GalleryItemModel> _items;
  _FakeGalleryRepository(this._items);

  @override
  Future<List<GalleryItemModel>> getGalleryItems({GalleryCategory? category}) async =>
      _items;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAiContentRepository implements AiContentRepository {
  @override
  Future<List<AiContentHistoryItem>> getHistory({String? contentType}) async => const [];

  @override
  List<AiPromptTemplate> getTemplates() => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeEventsRepository implements EventsRepository {
  final List<EventModel> _events;
  _FakeEventsRepository(this._events);

  @override
  Future<List<EventModel>> getEvents() async => _events;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewspaperClippingsRepository implements NewspaperClippingsRepository {
  final List<NewspaperClippingModel> _items;
  _FakeNewspaperClippingsRepository(this._items);

  @override
  Future<List<NewspaperClippingModel>> getClippings({
    String? newspaper,
    String? query,
    String? sentiment,
  }) async =>
      _items;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWardProvisionsRepository implements WardProvisionsRepository {
  final List<WardProvisionModel> _items;
  _FakeWardProvisionsRepository(this._items);

  @override
  Future<List<WardProvisionModel>> getProvisions({
    String? year,
    String? category,
    String? status,
    String? query,
  }) async =>
      _items;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGbRegisterRepository implements GbRegisterRepository {
  final List<GbRegisterEntryModel> _entries;
  _FakeGbRegisterRepository(this._entries);

  @override
  Future<List<GbRegisterEntryModel>> getEntries() async => _entries;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSadasyaRepository implements SadasyaRepository {
  final List<SadasyaModel> members;
  final Map<String, int> areas;

  _FakeSadasyaRepository({required this.members, required this.areas});

  @override
  Future<List<SadasyaModel>> getSadasyas({
    String? searchQuery,
    String? areaFilter,
    String? addressFilter,
    String? voterFilter,
  }) async =>
      members;

  @override
  Future<Map<String, int>> getAreasWithCount() async => areas;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWardBudgetRepository implements WardBudgetRepository {
  final List<WardBudgetModel> _items;
  _FakeWardBudgetRepository(this._items);

  @override
  Future<List<WardBudgetModel>> getBudgets({
    String? year,
    String? category,
    String? status,
    String? query,
  }) async => _items;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTeamRepository implements TeamRepository {
  final List<TeamMemberModel> _members;
  _FakeTeamRepository(this._members);

  @override
  Future<List<TeamMemberModel>> getTeamMembers({
    String? category,
    String? area,
    String? searchQuery,
    String? query,
    String? partyWing,
  }) async =>
      _members;

  @override
  Future<Map<String, int>> getTeamStats() async => {
        'total': _members.length,
        'office': 1,
        'party': 0,
        'cooperative': 0,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOppositionRepository implements OppositionRepository {
  final List<OppositionMemberModel> _members;
  _FakeOppositionRepository(this._members);

  @override
  Future<List<OppositionMemberModel>> getMembers({
    String? party,
    String? area,
    String? type,
    String? searchQuery,
    String? query,
  }) async =>
      _members;

  @override
  Future<Map<String, int>> getOppositionStats() async => {
        'total': _members.length,
        'candidates': 1,
        'workers': 0,
        'controversies': 0,
        'activities': 0,
      };

  @override
  String getCandidateName(String id) => 'Candidate';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSocialOrgRepository implements SocialOrganizationRepository {
  final List<SocialOrganizationModel> _orgs;
  _FakeSocialOrgRepository(this._orgs);

  @override
  Future<List<SocialOrganizationModel>> getOrganizations({
    String? type,
    String? area,
    String? searchQuery,
    String? query,
    String? status,
  }) async =>
      _orgs;

  @override
  Future<Map<String, int>> getOrganizationStats() async => {
        'total': _orgs.length,
        'ngos': 1,
        'sports': 0,
        'mandals': 0,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHousingSocietyRepository implements HousingSocietyRepository {
  final List<HousingSocietyModel> _societies;
  _FakeHousingSocietyRepository(this._societies);

  @override
  Future<List<HousingSocietyModel>> getSocieties({
    String? searchQuery,
    String? area,
    String? areaFilter,
    String? status,
  }) async =>
      _societies;

  @override
  Future<Map<String, dynamic>> getStatistics() async => {
        'total': _societies.length,
        'voters': 120,
        'favourable': 80,
        'supportPercentage': 67,
      };

  @override
  Future<List<String>> getUniqueAreas() async => const ['Sector 1'];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDuplicateVotersRepository implements DuplicateVotersRepository {
  final List<DuplicateVoterGroupModel> _groups;
  _FakeDuplicateVotersRepository(this._groups);

  @override
  Future<List<DuplicateVoterGroupModel>> getDuplicateGroups({
    String matchType = 'name',
    String? query,
  }) async =>
      _groups;

  @override
  Future<Map<String, dynamic>> getStatistics() async => {
        'duplicateGroups': _groups.length,
        'totalAffectedVoters': 2,
        'estimatedExtraRecords': 1,
        'cleanRecordsCount': 10,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeConferenceRepository implements ConferenceRepository {
  final List<ConferenceMeetingModel> _meetings;
  _FakeConferenceRepository(this._meetings);

  @override
  Future<List<ConferenceMeetingModel>> getMeetings() async => _meetings;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
