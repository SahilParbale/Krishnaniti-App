import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/work_tracker_model.dart';
import 'package:nagarsevak_mobile/data/repositories/file_tracker_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/government_office/file_tracker_tab_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFileTrackerRepo implements FileTrackerRepository {
  final List<WorkTrackerModel> items;

  _FakeFileTrackerRepo(this.items);

  @override
  Future<List<WorkTrackerModel>> getFileTrackers({
    String? status,
    String? search,
  }) async {
    return FileTrackerRepository.filterFileTrackers(
      items,
      status: status,
      search: search,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleFiles = [
    WorkTrackerModel(
      id: '1',
      title: 'Water Pipeline Approval',
      subject: 'PMC Main Line',
      department: 'Water Supply',
      inwardNumber: 'INW-101',
      outwardNumber: 'OUT-201',
      currentStatus: 'Pending',
      description: 'Waiting inspection',
      createdAt: DateTime(2026, 1, 10),
      updatedAt: DateTime(2026, 1, 10),
    ),
    WorkTrackerModel(
      id: '2',
      title: 'Drainage Tender File',
      subject: 'Sector 4 Storm Water',
      department: 'Drainage',
      inwardNumber: 'INW-102',
      outwardNumber: 'OUT-202',
      currentStatus: 'Delayed',
      description: 'Delayed due to audit',
      createdAt: DateTime(2026, 1, 11),
      updatedAt: DateTime(2026, 1, 11),
    ),
    WorkTrackerModel(
      id: '3',
      title: 'LED Streetlight NOC',
      subject: 'Ward 12 Poles',
      department: 'Electrical',
      inwardNumber: 'INW-103',
      outwardNumber: 'OUT-203',
      currentStatus: 'Completed',
      description: 'NOC issued',
      createdAt: DateTime(2026, 1, 12),
      updatedAt: DateTime(2026, 1, 12),
    ),
  ];

  test('FileTrackerRepository.filterFileTrackers filters by status (including Delayed) and search', () {
    expect(
      FileTrackerRepository.filterFileTrackers(sampleFiles, status: 'All').length,
      3,
    );

    final delayed = FileTrackerRepository.filterFileTrackers(
      sampleFiles,
      status: 'Delayed',
    );
    expect(delayed.map((e) => e.id).toList(), ['2']);

    final inwardMatch = FileTrackerRepository.filterFileTrackers(
      sampleFiles,
      status: 'All',
      search: 'INW-103',
    );
    expect(inwardMatch.map((e) => e.id).toList(), ['3']);

    final combined = FileTrackerRepository.filterFileTrackers(
      sampleFiles,
      status: 'Pending',
      search: 'Tender',
    );
    expect(combined, isEmpty);
  });

  testWidgets('FileTrackerTabView includes Delayed filter pill matching Web',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final widgetFiles = [
      WorkTrackerModel(
        id: '1',
        title: 'Water Pipeline Approval',
        subject: 'PMC Main Line',
        department: 'Water Supply',
        inwardNumber: '101',
        outwardNumber: '',
        currentStatus: 'Pending',
        description: 'Waiting inspection',
        createdAt: DateTime(2026, 1, 10),
        updatedAt: DateTime(2026, 1, 10),
      ),
      WorkTrackerModel(
        id: '2',
        title: 'Drainage Tender File',
        subject: 'Sector 4 Storm Water',
        department: 'Drainage',
        inwardNumber: '102',
        outwardNumber: '',
        currentStatus: 'Delayed',
        description: 'Delayed due to audit',
        createdAt: DateTime(2026, 1, 11),
        updatedAt: DateTime(2026, 1, 11),
      ),
      WorkTrackerModel(
        id: '3',
        title: 'LED Streetlight NOC',
        subject: 'Ward 12 Poles',
        department: 'Electrical',
        inwardNumber: '103',
        outwardNumber: '',
        currentStatus: 'Completed',
        description: 'NOC issued',
        createdAt: DateTime(2026, 1, 12),
        updatedAt: DateTime(2026, 1, 12),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileTrackerRepoProvider.overrideWithValue(_FakeFileTrackerRepo(widgetFiles)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: FileTrackerTabView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Water Pipeline Approval'), findsOneWidget);
    expect(find.text('Drainage Tender File'), findsOneWidget);
    expect(find.text('LED Streetlight NOC'), findsOneWidget);

    final statusList = find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    );
    final delayedChip = find.widgetWithText(ChoiceChip, 'Delayed');
    await tester.dragUntilVisible(
      delayedChip,
      statusList,
      const Offset(-150, 0),
    );
    await tester.pumpAndSettle();

    await tester.tap(delayedChip);
    await tester.pumpAndSettle();

    expect(find.text('Drainage Tender File'), findsOneWidget);
    expect(find.text('Water Pipeline Approval'), findsNothing);
    expect(find.text('LED Streetlight NOC'), findsNothing);
  });
}
