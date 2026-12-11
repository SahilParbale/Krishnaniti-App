import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/letter_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/dashboard/dashboard_screen.dart'
    as dash;
import 'package:nagarsevak_mobile/presentation/screens/letters/letters_screen.dart';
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

class _FakeLettersRepo implements LettersRepository {
  final List<LetterModel> outgoing;
  final List<LetterModel> incoming;

  _FakeLettersRepo({
    required this.outgoing,
    required this.incoming,
  });

  @override
  Future<List<LetterModel>> getLetters({
    required bool isIncoming,
    int limit = 50,
  }) async {
    return isIncoming ? List.of(incoming) : List.of(outgoing);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'LettersScreen matches Web filters on mobile and omits count badges in sheets',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final outgoing = [
      LetterModel(
        id: 'out-1',
        title: 'Residence Certificate',
        letterType: 'Residence Certificate',
        area: 'Sector 1 - Gandhi Nagar',
        details: const {'name': 'Ramesh Patil', 'subject': 'Address Proof'},
        status: 'Pending',
        isIncoming: false,
        createdAt: DateTime(2026, 10, 5, 10),
      ),
      LetterModel(
        id: 'out-2',
        title: 'Income Recommendation',
        letterType: 'Income Certificate',
        area: 'Sector 2 - Shivaji Chowk',
        details: const {'name': 'Sunita Joshi', 'subject': 'Scholarship'},
        status: 'Approved',
        isIncoming: false,
        createdAt: DateTime(2026, 12, 8, 11),
      ),
      LetterModel(
        id: 'out-3',
        title: 'Water Connection NOC',
        letterType: 'Water Connection NOC',
        area: 'Station Road',
        details: const {'name': 'Vikram Shinde', 'subject': 'Meter Request'},
        status: 'Rejected',
        isIncoming: false,
        createdAt: DateTime(2026, 12, 8, 14),
      ),
    ];

    final incoming = [
      LetterModel(
        id: 'in-1',
        title: 'Municipal Road Circular',
        letterType: 'General',
        area: 'Sector 1 - Gandhi Nagar',
        description: 'Drainage repair schedule',
        status: 'Received',
        isIncoming: true,
        receivedDate: DateTime(2026, 11, 20),
        createdAt: DateTime(2026, 11, 21),
      ),
    ];

    final fakeRepo = _FakeLettersRepo(outgoing: outgoing, incoming: incoming);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          dash.lettersRepoProvider.overrideWithValue(fakeRepo),
          lettersRepoProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: LettersScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Initial Outgoing letters visible
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(find.text('Sunita Joshi'), findsOneWidget);
    expect(find.text('Vikram Shinde'), findsOneWidget);

    // 1. Open Area picker sheet -> verify NO count labels/badges and free-text filter works
    await tester.tap(find.text('Search area...'));
    await tester.pumpAndSettle();

    final areaSheet = find.byType(BottomSheet);
    expect(find.textContaining('areas available'), findsNothing);
    expect(
      find.descendant(of: areaSheet, matching: find.text('Sector 1 - Gandhi Nagar')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: areaSheet, matching: find.text('Sector 2 - Shivaji Chowk')),
      findsOneWidget,
    );

    // Type free-text "Sector" -> both Sector entries match, apply partial query
    await tester.enterText(
      find.descendant(of: areaSheet, matching: find.byType(TextField)),
      'Sector',
    );
    await tester.pump();

    expect(find.text('Filter by: "Sector"'), findsOneWidget);
    await tester.tap(find.text('Filter by: "Sector"'));
    await tester.pumpAndSettle();

    // Only Sector 1 & Sector 2 letters remain visible; Station Road hidden
    expect(find.text('Ramesh Patil'), findsOneWidget);
    expect(find.text('Sunita Joshi'), findsOneWidget);
    expect(find.text('Vikram Shinde'), findsNothing);

    // Clear filters
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Vikram Shinde'), findsOneWidget);

    // 2. Open Date filter sheet -> verify sorted newest-first, NO count badges, free-text filter works
    await tester.tap(find.text('Filter by date...'));
    await tester.pumpAndSettle();

    final dateSheet = find.byType(BottomSheet);
    expect(find.textContaining('letter dates recorded'), findsNothing);
    expect(find.textContaining('2 letters'), findsNothing);
    expect(find.textContaining('1 letters'), findsNothing);
    final decFinder = find.descendant(of: dateSheet, matching: find.text('Dec 8, 2026'));
    final octFinder = find.descendant(of: dateSheet, matching: find.text('Oct 5, 2026'));
    expect(decFinder, findsOneWidget);
    expect(octFinder, findsOneWidget);

    // Verify Dec 8, 2026 renders above Oct 5, 2026 (newest-first)
    final decY = tester.getTopLeft(decFinder).dy;
    final octY = tester.getTopLeft(octFinder).dy;
    expect(decY, lessThan(octY));

    // Tap 'Dec 8, 2026'
    await tester.tap(decFinder);
    await tester.pumpAndSettle();

    expect(find.text('Ramesh Patil'), findsNothing);
    expect(find.text('Sunita Joshi'), findsOneWidget);
    expect(find.text('Vikram Shinde'), findsOneWidget);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    // 3. Verify general Search query filters by citizen / subject / area
    await tester.enterText(
      find.widgetWithText(TextField, 'Search letters, citizen, subject...'),
      'Scholarship',
    );
    await tester.pump();

    expect(find.text('Sunita Joshi'), findsOneWidget);
    expect(find.text('Ramesh Patil'), findsNothing);
    expect(find.text('Vikram Shinde'), findsNothing);

    // Clear search
    await tester.enterText(
      find.widgetWithText(TextField, 'Search letters, citizen, subject...'),
      '',
    );
    await tester.pump();

    // 4. Switch to Incoming Letters tab -> Incoming letter shows and Area/Date filter works
    await tester.tap(find.text('Incoming Letters'));
    await tester.pumpAndSettle();

    expect(find.text('Municipal Road Circular'), findsOneWidget);
    expect(find.text('All Status'), findsNothing);

    await tester.tap(find.text('Filter by date...'));
    await tester.pumpAndSettle();
    expect(find.text('Nov 20, 2026'), findsOneWidget);
    await tester.tap(find.text('Nov 20, 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Municipal Road Circular'), findsOneWidget);
  });
}
