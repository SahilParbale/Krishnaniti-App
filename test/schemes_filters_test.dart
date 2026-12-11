import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/scheme_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/schemes_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/schemes/government_schemes_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _FakeSchemesRepo implements SchemesRepository {
  final List<SchemeModel> schemes;
  final List<SchemeApplicationModel> applications;

  _FakeSchemesRepo({
    required this.schemes,
    required this.applications,
  });

  @override
  Future<List<SchemeModel>> getSchemes() async => List.of(schemes);

  @override
  Future<List<SchemeApplicationModel>> getApplications() async => List.of(applications);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('GovernmentSchemesScreen matches Web filters without counts on mobile',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final schemes = [
      SchemeModel(
        id: 1,
        name: 'Ladki Bahin Yojana',
        category: 'Women',
        description: 'Monthly financial support for women',
        eligibility: 'Age 21 to 65',
        benefits: 'Rs 1500 per month',
        documents: 'Aadhaar, Ration card',
        createdAt: DateTime(2026, 12, 1),
      ),
      SchemeModel(
        id: 2,
        name: 'PM Kisan Samman',
        category: 'All', // Relies on keyword fallback matching for Farmer!
        description: 'Direct income support for farmer families',
        eligibility: 'Small landholder agriculture farmers',
        benefits: 'Rs 6000 annual grant',
        documents: '7/12 extract, Aadhaar',
        createdAt: DateTime(2026, 12, 2),
      ),
    ];

    final applications = [
      SchemeApplicationModel(
        id: 10,
        schemeId: 1,
        schemeName: 'Ladki Bahin Yojana',
        applicantName: 'Sunita More',
        mobile: '9876543210',
        address: 'Ganesh Colony',
        status: 'Pending',
        createdAt: DateTime(2026, 12, 5),
      ),
      SchemeApplicationModel(
        id: 11,
        schemeId: 2,
        schemeName: 'PM Kisan Samman',
        applicantName: 'Rajesh Patil',
        mobile: '9123456780',
        address: 'Shanti Nagar',
        status: 'Approved',
        createdAt: DateTime(2026, 12, 6),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          schemesRepoProvider.overrideWithValue(
            _FakeSchemesRepo(schemes: schemes, applications: applications),
          ),
        ],
        child: const MaterialApp(
          home: GovernmentSchemesScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Schemes tab: both schemes visible
    expect(find.text('Ladki Bahin Yojana'), findsOneWidget);
    expect(find.text('PM Kisan Samman'), findsOneWidget);

    // 1. Category pill filter ('Farmer') uses keyword fallback
    await tester.drag(find.byType(ListView).first, const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farmer'));
    await tester.pumpAndSettle();

    expect(find.text('PM Kisan Samman'), findsOneWidget);
    expect(find.text('Ladki Bahin Yojana'), findsNothing);

    // Reset category to All
    await tester.drag(find.byType(ListView).first, const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();
    expect(find.text('Ladki Bahin Yojana'), findsOneWidget);

    // 2. Search bar filters schemes by benefits
    await tester.enterText(
      find.widgetWithText(TextField, 'Search schemes, benefits, eligibility...'),
      '1500 per month',
    );
    await tester.pump();

    expect(find.text('Ladki Bahin Yojana'), findsOneWidget);
    expect(find.text('PM Kisan Samman'), findsNothing);

    // 3. Switch to Applications tab -> Status pills omit counts
    await tester.tap(find.text('Applications'));
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Pending'), findsWidgets);
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('All (2)'), findsNothing);
    expect(find.text('Pending (1)'), findsNothing);
    expect(find.text('Approved (1)'), findsNothing);

    expect(find.text('Sunita More'), findsOneWidget);
    expect(find.text('Rajesh Patil'), findsOneWidget);

    // Filter Applications by Status ('Approved')
    await tester.tap(find.text('Approved').first);
    await tester.pumpAndSettle();

    expect(find.text('Rajesh Patil'), findsOneWidget);
    expect(find.text('Sunita More'), findsNothing);

    // Search Applications by non-matching query -> shows Reset All Filters in empty state
    await tester.enterText(
      find.widgetWithText(TextField, 'Search applicant name, mobile, address...'),
      'NonexistentApplicant',
    );
    await tester.pump();

    expect(find.text('No applications found'), findsOneWidget);
    expect(find.text('Reset All Filters'), findsOneWidget);

    await tester.tap(find.text('Reset All Filters'));
    await tester.pumpAndSettle();

    expect(find.text('Sunita More'), findsOneWidget);
    expect(find.text('Rajesh Patil'), findsOneWidget);
  });
}
