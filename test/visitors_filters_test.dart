import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/models/visitor_model.dart';
import 'package:nagarsevak_mobile/data/repositories/visitors_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/visitors/visitors_screen.dart';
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

class _FakeVisitorsRepo implements VisitorsRepository {
  final List<VisitorModel> visitors;

  _FakeVisitorsRepo(this.visitors);

  @override
  Future<List<VisitorModel>> getVisitors({
    String? search,
    String? purpose,
    String? area,
    DateTime? date,
  }) async =>
      List.of(visitors);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('VisitorsScreen matches Web VisitorLog filters on mobile without counts',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10, 30);

    final visitors = [
      VisitorModel(
        id: 'v-1',
        name: 'Prakash Jadhav',
        mobile: '9412356789',
        purpose: 'Donation',
        area: 'Sector 1 - Shivaji Chowk',
        remarks: 'Reported to PWD',
        visitDate: today,
      ),
      VisitorModel(
        id: 'v-2',
        name: 'Meena Kulkarni',
        mobile: '9678591234',
        purpose: 'Greeting',
        area: 'Sector 2 - Green Park',
        remarks: 'Festival invitation',
        visitDate: DateTime(2026, 12, 8, 12, 20),
      ),
      VisitorModel(
        id: 'v-3',
        name: 'Nitin Supekar',
        mobile: '9834893498',
        purpose: 'Help',
        area: 'Sadashiv Peth',
        remarks: 'Hospital arrangement',
        visitDate: DateTime(2026, 10, 5, 11, 15),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          visitorsRepoProvider.overrideWithValue(_FakeVisitorsRepo(visitors)),
        ],
        child: const MaterialApp(
          home: VisitorsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Today tab shows today's visitor only
    expect(find.text('Prakash Jadhav'), findsOneWidget);
    expect(find.text('Meena Kulkarni'), findsNothing);

    // Switch to All Visitors
    await tester.tap(find.text('All Visitors'));
    await tester.pumpAndSettle();

    expect(find.text('Prakash Jadhav'), findsOneWidget);
    expect(find.text('Meena Kulkarni'), findsOneWidget);

    // 1. Area Filter sheet -> partial free-text "Sector" filters to Sector 1 & Sector 2
    await tester.tap(find.text('Filter by Area'));
    await tester.pumpAndSettle();

    final areaSheet = find.byType(BottomSheet);
    await tester.enterText(
      find.descendant(of: areaSheet, matching: find.byType(TextField)),
      'Sector',
    );
    await tester.pump();

    expect(find.text('Filter by: "Sector"'), findsOneWidget);
    await tester.tap(find.text('Filter by: "Sector"'));
    await tester.pumpAndSettle();

    expect(find.text('Prakash Jadhav'), findsOneWidget);
    expect(find.text('Meena Kulkarni'), findsOneWidget);
    expect(find.text('Nitin Supekar'), findsNothing);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    // 2. Date Filter sheet -> newest-first ('Dec 8, 2026' before 'Oct 5, 2026'), zero count pills
    await tester.tap(find.text('Filter by Date'));
    await tester.pumpAndSettle();

    final dateSheet = find.byType(BottomSheet);
    final decFinder = find.descendant(of: dateSheet, matching: find.text('Dec 8, 2026'));
    final octFinder = find.descendant(of: dateSheet, matching: find.text('Oct 5, 2026'));
    expect(decFinder, findsOneWidget);
    expect(octFinder, findsOneWidget);

    expect(tester.getTopLeft(decFinder).dy, lessThan(tester.getTopLeft(octFinder).dy));

    await tester.tap(decFinder);
    await tester.pumpAndSettle();

    expect(find.text('Meena Kulkarni'), findsOneWidget);
    expect(find.text('Prakash Jadhav'), findsNothing);
    expect(find.text('Nitin Supekar'), findsNothing);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    // 3. Purpose pill filter -> Help shows Nitin Supekar only
    final helpPill = find.descendant(
      of: find.byType(SingleChildScrollView).first,
      matching: find.text('Help / Relief'),
    );
    await tester.scrollUntilVisible(
      helpPill,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(helpPill);
    await tester.pumpAndSettle();

    expect(find.text('Nitin Supekar'), findsOneWidget);
    expect(find.text('Meena Kulkarni'), findsNothing);
    expect(find.text('Prakash Jadhav'), findsNothing);

    final allPill = find.descendant(
      of: find.byType(SingleChildScrollView).first,
      matching: find.text('All'),
    );
    await tester.ensureVisible(allPill);
    await tester.tap(allPill);
    await tester.pumpAndSettle();
    expect(find.text('Meena Kulkarni'), findsOneWidget);

    // 4. General search by notes/remarks
    await tester.enterText(
      find.widgetWithText(TextField, 'Search by name, mobile, notes...'),
      'Hospital arrangement',
    );
    await tester.pump();

    expect(find.text('Nitin Supekar'), findsOneWidget);
    expect(find.text('Meena Kulkarni'), findsNothing);
  });
}
