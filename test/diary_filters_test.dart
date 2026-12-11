import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/diary_task_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/diary_tasks_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/diary/diary_screen.dart';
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

class _FakeComplaintsRepo implements ComplaintsRepository {
  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDiaryTasksRepo implements DiaryTasksRepository {
  final List<DiaryTaskModel> tasks;

  _FakeDiaryTasksRepo(this.tasks);

  @override
  Future<List<DiaryTaskModel>> getTasks({
    String? status,
    String? search,
    String? area,
    DateTime? date,
  }) async =>
      List.of(tasks);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DiaryScreen matches Web Tasks.tsx filters on mobile without counts',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final tasks = [
      DiaryTaskModel(
        id: 't-1',
        title: 'Pipeline Review',
        description: 'Inspect main valve',
        priority: 'High',
        status: 'Pending',
        dueDate: today,
        dueTime: '10:00',
        address: 'Sector 1 Main Road',
        officeName: 'Water Supply Dept',
        meetPersonName: 'Ramesh Deshmukh',
        createdAt: today,
      ),
      DiaryTaskModel(
        id: 't-2',
        title: 'Road Patchwork Check',
        description: 'Review asphalt quality',
        priority: 'Medium',
        status: 'Pending',
        dueDate: today,
        dueTime: '14:00',
        address: 'Sector 2 Chowk',
        officeName: 'PWD Office',
        createdAt: today,
      ),
      DiaryTaskModel(
        id: 't-3',
        title: 'School Drainage Followup',
        description: 'Check stormwater drain',
        priority: 'Low',
        status: 'Completed',
        dueDate: DateTime(2026, 10, 5),
        dueTime: '11:30',
        address: 'Station Road',
        officeName: 'Sanitation Dept',
        createdAt: DateTime(2026, 10, 5),
      ),
      DiaryTaskModel(
        id: 't-4',
        title: 'Ward Streetlight Audit',
        description: 'Replace LED fixtures',
        priority: 'High',
        status: 'Pending',
        dueDate: DateTime(2026, 12, 8),
        dueTime: '16:00',
        address: 'Sector 1 Market',
        officeName: 'Electrical Dept',
        createdAt: DateTime(2026, 12, 8),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          complaintsRepoProvider.overrideWithValue(_FakeComplaintsRepo()),
          diaryTasksRepoProvider.overrideWithValue(_FakeDiaryTasksRepo(tasks)),
        ],
        child: const MaterialApp(
          home: DiaryScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 1. Timeline tab shows today's tasks & filters by Search + Area cleanly
    expect(find.text('Pipeline Review'), findsOneWidget);
    expect(find.text('Road Patchwork Check'), findsOneWidget);
    expect(find.text('School Drainage Followup'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search title, address, office...'),
      'Pipeline',
    );
    await tester.pump();
    expect(find.text('Pipeline Review'), findsOneWidget);
    expect(find.text('Road Patchwork Check'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search title, address, office...'),
      '',
    );
    await tester.pump();

    // 2. Switch to All Tasks -> verify Search Area & Filter by Date parity
    await tester.tap(find.text('All Tasks'));
    await tester.pumpAndSettle();

    expect(find.text('Ward Streetlight Audit'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('School Drainage Followup'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('School Drainage Followup'), findsOneWidget);

    // Open Search Area sheet -> free-text partial "Sector" matches Sector 1 & Sector 2
    await tester.tap(find.text('Search Area'));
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

    expect(find.text('Pipeline Review'), findsOneWidget);
    expect(find.text('Road Patchwork Check'), findsOneWidget);
    expect(find.text('Ward Streetlight Audit'), findsOneWidget);
    expect(find.text('School Drainage Followup'), findsNothing);

    // Clear Area chip
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('School Drainage Followup'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('School Drainage Followup'), findsOneWidget);

    // Open Filter by Date sheet -> verify sorted newest-first & filtering works
    await tester.tap(find.text('Filter by Date'));
    await tester.pumpAndSettle();

    final dateSheet = find.byType(BottomSheet);
    final decFinder = find.descendant(of: dateSheet, matching: find.text('Dec 8, 2026'));
    final octFinder = find.descendant(of: dateSheet, matching: find.text('Oct 5, 2026'));
    expect(decFinder, findsOneWidget);
    expect(octFinder, findsOneWidget);

    final decY = tester.getTopLeft(decFinder).dy;
    final octY = tester.getTopLeft(octFinder).dy;
    expect(decY, lessThan(octY));

    await tester.tap(decFinder);
    await tester.pumpAndSettle();

    expect(find.text('Ward Streetlight Audit'), findsOneWidget);
    expect(find.text('School Drainage Followup'), findsNothing);
    expect(find.text('Pipeline Review'), findsNothing);

    // Clear all & check Completed tab
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    expect(find.text('School Drainage Followup'), findsOneWidget);
    expect(find.text('Ward Streetlight Audit'), findsNothing);
  });
}
