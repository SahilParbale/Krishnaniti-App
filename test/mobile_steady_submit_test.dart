import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_type_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart'
    as letters_repo_lib;
import 'package:nagarsevak_mobile/presentation/navigation/main_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/dashboard/dashboard_screen.dart'
    as dash_screen;
import 'package:nagarsevak_mobile/presentation/widgets/app_shimmer_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthNotifier extends AuthNotifier {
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

class _FakeComplaintsRepository implements ComplaintsRepository {
  final List<ComplaintModel> _items = [
    ComplaintModel(
      id: 'c-1',
      title: 'Existing Water Issue',
      description: 'Pipe leak near Sector 5',
      category: 'Water',
      status: 'Pending',
      area: 'Sector 5',
      createdAt: DateTime(2026, 12, 10),
    ),
  ];

  bool _delayNextFetch = false;

  @override
  Future<List<ComplaintModel>> getComplaints({
    int limit = 200,
    String? searchQuery,
    String? statusFilter,
  }) async {
    if (_delayNextFetch) {
      await Future.delayed(const Duration(milliseconds: 60));
    }
    return List.of(_items);
  }

  @override
  Future<List<ComplaintModel>> getPersonalRequests({
    int limit = 200,
    String? searchQuery,
    String? statusFilter,
  }) async =>
      const <ComplaintModel>[];

  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async =>
      const <StaffModel>[];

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
    _delayNextFetch = true;
    final created = ComplaintModel(
      id: 'c-2',
      title: title,
      description: description,
      category: category,
      status: 'Pending',
      ward: ward,
      area: area,
      createdAt: DateTime(2026, 12, 14),
    );
    _items.insert(0, created);
    return created;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLettersRepository implements letters_repo_lib.LettersRepository {
  final List<LetterModel> _outgoing = [
    LetterModel(
      id: 'l-1',
      title: 'Existing Letter',
      letterType: 'Residential Certificate',
      status: 'Pending',
      isIncoming: false,
      area: 'Market Area',
      details: const {'name': 'Anita Joshi', 'subject': 'Existing Letter'},
      createdAt: DateTime(2026, 12, 10),
    ),
  ];

  bool _delayNextFetch = false;

  @override
  Future<List<LetterModel>> getLetters({
    required bool isIncoming,
    int limit = 50,
  }) async {
    if (isIncoming) return const <LetterModel>[];
    if (_delayNextFetch) {
      await Future.delayed(const Duration(milliseconds: 60));
    }
    return List.of(_outgoing);
  }

  @override
  Future<List<LetterTypeModel>> getLetterTypes() async =>
      const <LetterTypeModel>[];

  @override
  Future<LetterModel> createLetterRequest({
    required String type,
    required String name,
    required String subject,
    required String address,
    required String purpose,
    String? area,
    String? mobile,
    String? gender,
    String? voterId,
    String? addedByStaffId,
    List<String> attachments = const [],
    Map<String, dynamic>? additionalDetails,
  }) async {
    _delayNextFetch = true;
    final created = LetterModel(
      id: 'l-2',
      title: subject.isNotEmpty ? subject : type,
      letterType: type,
      status: 'Pending',
      isIncoming: false,
      area: area,
      details: {
        'name': name,
        'subject': subject.isNotEmpty ? subject : 'Created Citizen Letter',
        'address': address,
        'purpose': purpose,
      },
      createdAt: DateTime(2026, 12, 14),
    );
    _outgoing.insert(0, created);
    return created;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  Finder findFieldByHint(String hint) {
    return find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );
  }

  testWidgets(
      'Submitting new complaint on mobile keeps screen steady without shimmer or shell reload',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    SharedPreferences.setMockInitialValues({'active_role_features_all': '[]'});
    appLanguageValueNotifier.value = 'en';

    final fakeComplaintsRepo = _FakeComplaintsRepository();
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
        complaintsRepoProvider.overrideWithValue(fakeComplaintsRepo),
      ],
    );
    addTearDown(container.dispose);

    container.read(activeScreenProvider.notifier).setScreen('complaints');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainScaffold()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Existing Water Issue'), findsOneWidget);
    expect(find.byType(AppShimmerList), findsNothing);

    // Open New Complaint modal via FAB
    await tester.tap(find.widgetWithText(FloatingActionButton, 'New Complaint'));
    await tester.pumpAndSettle();

    final complaintScroll = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first;

    // Fill required Title and Description fields
    final titleField = findFieldByHint('e.g. Garbage not collected');
    await tester.scrollUntilVisible(titleField, 250, scrollable: complaintScroll);
    await tester.enterText(titleField, 'Submitted Streetlight Issue');

    final descField = findFieldByHint('Describe the issue in detail...');
    await tester.scrollUntilVisible(descField, 250, scrollable: complaintScroll);
    await tester.enterText(descField, 'Streetlight near main gate is off');
    await tester.pump();

    // Submit complaint (scroll slightly past bottom so button center is comfortably inside viewport)
    final submitBtn = find.widgetWithText(ElevatedButton, 'Submit Complaint');
    await tester.scrollUntilVisible(submitBtn, 250, scrollable: complaintScroll);
    await tester.drag(complaintScroll, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // During async background refetch after submit: no full-page shimmer, existing item remains steady, still on complaints
    expect(container.read(activeScreenProvider), 'complaints');
    expect(find.byType(AppShimmerList), findsNothing);
    expect(find.text('Existing Water Issue'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(container.read(activeScreenProvider), 'complaints');
    expect(find.byType(AppShimmerList), findsNothing);
    expect(find.text('Submitted Streetlight Issue'), findsOneWidget);
    // Let any AI analysis debounce timer inside NewComplaintBottomSheet settle cleanly
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'Submitting new letter on mobile keeps screen steady without shimmer or shell reload',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    SharedPreferences.setMockInitialValues({'active_role_features_all': '[]'});
    appLanguageValueNotifier.value = 'en';

    final fakeLettersRepo = _FakeLettersRepository();
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
        letters_repo_lib.lettersRepoProvider.overrideWithValue(fakeLettersRepo),
        dash_screen.lettersRepoProvider.overrideWithValue(fakeLettersRepo),
      ],
    );
    addTearDown(container.dispose);

    container.read(activeScreenProvider.notifier).setScreen('letters');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainScaffold()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Existing Letter'), findsOneWidget);
    expect(find.byType(AppShimmerList), findsNothing);

    // Open New Letter modal via FAB
    await tester.tap(find.widgetWithText(FloatingActionButton, 'New Letter'));
    await tester.pumpAndSettle();

    final letterScroll = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first;

    // Fill required fields: First Name, Last Name, Mobile, Gender
    await tester.enterText(findFieldByHint('First Name'), 'Rohan');
    await tester.enterText(findFieldByHint('Last Name'), 'Patil');
    await tester.enterText(findFieldByHint('+91 98765 43210'), '+91 9876543210');

    // Select Gender dropdown
    final genderPrompt = find.text('Select').first;
    await tester.scrollUntilVisible(genderPrompt, 200, scrollable: letterScroll);
    await tester.tap(genderPrompt);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male').last);
    await tester.pumpAndSettle();

    // Scroll down until Create Request is built, populating all empty fields along the way
    final submitBtn = find.widgetWithText(ElevatedButton, 'Create Request');
    await tester.scrollUntilVisible(submitBtn, 250, scrollable: letterScroll);

    // Populate remaining empty TextFields cleanly before tapping submit
    final sheetTextFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    for (int i = 0; i < sheetTextFields.evaluate().length; i++) {
      final tf = tester.widget<TextField>(sheetTextFields.at(i));
      final txt = tf.controller?.text ?? '';
      final hint = tf.decoration?.hintText ?? '';
      if (txt.isEmpty && hint != 'Middle Name') {
        await tester.ensureVisible(sheetTextFields.at(i));
        await tester.enterText(sheetTextFields.at(i), 'Ganesh Colony Detail');
      }
    }
    await tester.pump();

    await tester.scrollUntilVisible(submitBtn, 250, scrollable: letterScroll);
    await tester.drag(letterScroll, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // During async background refetch: no full-page shimmer, existing letter stays steady, still on letters
    expect(container.read(activeScreenProvider), 'letters');
    expect(find.byType(AppShimmerList), findsNothing);
    expect(find.text('Existing Letter'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(container.read(activeScreenProvider), 'letters');
    expect(find.byType(AppShimmerList), findsNothing);
    expect(find.text('Rohan Patil'), findsOneWidget);
  });
}
