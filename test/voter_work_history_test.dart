import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/paginated_result.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/models/voter_model.dart';
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/common/desktop_overview_card.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/voters/desktop_voter_profile_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/voters/desktop_voters_view.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/voters/voter_profile_screen.dart';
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
      ),
    );
  }
}

class _FakeVotersRepo implements VotersRepository {
  final List<VoterModel> voters;
  final List<VoterWorkItem> workItems;

  _FakeVotersRepo({
    required this.voters,
    required this.workItems,
  });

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
  }) async {
    return PaginatedResult<VoterModel>(
      items: voters,
      totalCount: voters.length,
      currentPage: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<Map<String, int>> getVotersStats() async => {
        'total': voters.length,
        'favourable': voters.where((v) => v.favour == 'Favourable').length,
        'against': 0,
        'neutral': 0,
        'swing': 0,
        'friends': 0,
        'booths': 1,
      };

  @override
  Future<List<String>> getBoothsList() async => ['12'];

  @override
  Future<List<VoterModel>> getFamilyMembers(String houseNo, String booth) async =>
      const <VoterModel>[];

  @override
  Future<List<VoterWorkItem>> getVoterWorkHistory(VoterModel voter) async =>
      List.of(workItems);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleVoter = VoterModel(
    id: '42',
    nameMarathi: 'सुनीता मोरे',
    nameEnglish: 'Sunita More',
    epicNo: 'ZBR1234567',
    booth: '12',
    serialNo: 105,
    address: 'Ganesh Colony, Ward 12',
    houseNo: 'H-14',
    age: 38,
    gender: 'F',
    mobile: '+91 9876543210',
    favour: 'Favourable',
  );

  final sampleWork = [
    VoterWorkItem(
      id: 'complaint-1',
      sourceType: 'complaint',
      title: 'Streetlight Repair Work',
      description: 'Replaced broken LED near Ganesh Colony gate',
      status: 'Resolved',
      location: 'Ganesh Colony',
      createdAt: DateTime(2026, 12, 12),
      complaint: ComplaintModel(
        id: '1',
        title: 'Streetlight Repair Work',
        description: 'Replaced broken LED near Ganesh Colony gate',
        category: 'Electricity',
        status: 'Resolved',
        area: 'Ganesh Colony',
        createdAt: DateTime(2026, 12, 12),
      ),
    ),
    VoterWorkItem(
      id: 'personal-pr-2',
      sourceType: 'personal_request',
      title: 'Medical Aid Support',
      description: 'Hospital assistance provided for surgery',
      status: 'Closed',
      location: 'Sector 5',
      createdAt: DateTime(2026, 12, 10),
    ),
    VoterWorkItem(
      id: 'letter-3',
      sourceType: 'letter',
      title: 'Residential Certificate Letter',
      description: 'Issued certificate for college admission',
      status: 'Pending',
      location: 'Ward 12',
      createdAt: DateTime(2026, 12, 8),
    ),
    VoterWorkItem(
      id: 'scheme-4',
      sourceType: 'scheme',
      title: 'Ladki Bahin Yojana',
      description: 'Submitted application for monthly benefit',
      status: 'Approved',
      location: 'Ganesh Colony',
      createdAt: DateTime(2026, 12, 6),
    ),
    VoterWorkItem(
      id: 'voter-form-5',
      sourceType: 'voter_form',
      title: 'Form 8',
      description: 'Address correction in roll',
      status: 'Submitted',
      createdAt: DateTime(2026, 12, 4),
    ),
    VoterWorkItem(
      id: 'visit-6',
      sourceType: 'visitor',
      title: 'Meeting',
      description: 'Visited ward office for ration card help',
      status: 'Visited',
      location: 'Ward Office',
      createdAt: DateTime(2026, 12, 2),
    ),
  ];

  group('VotersRepository voter work history helpers', () {
    test('normalizeCleanMobile handles country codes and Devanagari digits', () {
      expect(VotersRepository.normalizeCleanMobile('+91 98765-43210'), '9876543210');
      expect(VotersRepository.normalizeCleanMobile('९८७६५४३२१०'), '9876543210');
      expect(VotersRepository.normalizeCleanMobile(''), '');
    });

    test('buildVoterWorkOrClause combines numeric voter_id and mobile fallback cleanly', () {
      expect(
        VotersRepository.buildVoterWorkOrClause(
          voterId: '42',
          mobile: '+91 9876543210',
          mobileColumn: 'user_id',
        ),
        'voter_id.eq.42,user_id.ilike.%9876543210%',
      );

      expect(
        VotersRepository.buildVoterWorkOrClause(
          voterId: 'non-numeric-id',
          mobile: '9876543210',
          mobileColumn: 'reporter_mobile',
        ),
        'reporter_mobile.ilike.%9876543210%',
      );

      expect(
        VotersRepository.buildVoterWorkOrClause(
          voterId: 'abc',
          mobile: '',
          mobileColumn: 'user_id',
        ),
        '',
      );
    });
  });

  testWidgets('VoterProfileScreen renders Service History / Work Done stats and records',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeVotersRepo(voters: [sampleVoter], workItems: sampleWork);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          votersRepoProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: VoterProfileScreen(voter: sampleVoter),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listScroll = find.byType(Scrollable).first;
    final historyHeading = find.text('Service History / Work Done');
    await tester.scrollUntilVisible(historyHeading, 250, scrollable: listScroll);
    await tester.pumpAndSettle();

    expect(historyHeading, findsOneWidget);
    expect(find.text('Total Requests'), findsOneWidget);
    expect(find.text('Solved'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Streetlight Repair Work'),
      250,
      scrollable: listScroll,
    );
    expect(find.text('Streetlight Repair Work'), findsOneWidget);
    expect(find.text('Medical Aid Support'), findsOneWidget);
    expect(find.text('Residential Certificate Letter'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ladki Bahin Yojana'),
      250,
      scrollable: listScroll,
    );
    expect(find.text('Ladki Bahin Yojana'), findsOneWidget);
    expect(find.text('Govt Scheme'), findsOneWidget);
    expect(find.text('Voter Form'), findsOneWidget);
    expect(find.text('Visitor Log'), findsOneWidget);
  });

  testWidgets('VoterProfileScreen shows empty state when voter has no work history',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeVotersRepo(voters: [sampleVoter], workItems: const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          votersRepoProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: VoterProfileScreen(voter: sampleVoter),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listScroll = find.byType(Scrollable).first;
    final emptyText = find.text('No service history recorded for this voter yet.');
    await tester.scrollUntilVisible(emptyText, 250, scrollable: listScroll);
    expect(emptyText, findsOneWidget);
  });

  testWidgets('DesktopVotersView opens inline DesktopVoterProfileView with work done when clicking a voter',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeVotersRepo(voters: [sampleVoter], workItems: sampleWork);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          votersRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DesktopVotersView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sunita More'), findsOneWidget);

    await tester.tap(find.text('Sunita More'));
    await tester.pumpAndSettle();

    expect(find.byType(DesktopVoterProfileView), findsOneWidget);
    expect(find.byType(DesktopOverviewCard), findsWidgets);
    expect(find.text('Back to Voter Search'), findsOneWidget);
    expect(find.text('Service History / Work Done'), findsOneWidget);
    expect(find.text('Streetlight Repair Work'), findsOneWidget);
    expect(find.text('Medical Aid Support'), findsOneWidget);
    expect(find.text('Residential Certificate Letter'), findsOneWidget);

    await tester.tap(find.text('Back to Voter Search'));
    await tester.pumpAndSettle();
    expect(find.byType(DesktopVoterProfileView), findsNothing);
    expect(find.text('Voters Overview'), findsOneWidget);
  });

  testWidgets('DesktopVotersView filter toolbar wraps cleanly with zero overflow on narrow desktop widths',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    // 850px content area simulates ~1100px window next to 250px sidebar (the exact overflow width)
    tester.view.physicalSize = const Size(850, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeVotersRepo(voters: const [], workItems: const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          votersRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DesktopVotersView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All Booths'), findsOneWidget);
    expect(find.text('Grid'), findsOneWidget);
    expect(find.text('Table'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
