
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/presentation/navigation/curved_bottom_bar.dart';
import 'package:nagarsevak_mobile/presentation/navigation/main_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/complaints_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/diary/diary_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/events/events_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/gallery/gallery_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/gb_register/gb_register_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/government_office/government_office_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/housing_societies/housing_societies_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/letters_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/letter_type_manager_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/new_letter_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/newspaper/newspaper_clippings_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/opposition/opposition_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/sadasya/sadasya_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/schemes/government_schemes_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/social_organizations/social_organizations_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/surveys/create_survey_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/team/team_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/visitors/visitors_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/voter_forms/voter_forms_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/voters/voters_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_budget/ward_budget_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_improvements/possible_improvements_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_problems/ward_problems_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_provisions/ward_provisions_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/works/work_history_screen.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_modal_sheet.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  Future<void> verifyFabInputModal(
    WidgetTester tester, {
    required String screenName,
    required Widget screen,
  }) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    final fab = find.byType(FloatingActionButton);
    expect(fab, findsOneWidget, reason: '$screenName should have a FloatingActionButton');

    await tester.tap(fab);
    await tester.pump(const Duration(milliseconds: 400));

    final hasModal = find.byType(BottomSheet).evaluate().isNotEmpty ||
        find.byType(Dialog).evaluate().isNotEmpty;
    expect(hasModal, isTrue, reason: '$screenName FAB should open a BottomSheet or Dialog');

    final modalScope = find.byType(BottomSheet).evaluate().isNotEmpty
        ? find.byType(BottomSheet)
        : find.byType(Dialog);
    final textFieldsInModal = find.descendant(
      of: modalScope,
      matching: find.byWidgetPredicate(
        (w) => w is TextField && !w.readOnly && w.enabled != false,
      ),
    );
    expect(
      textFieldsInModal,
      findsWidgets,
      reason: '$screenName input modal should contain writable TextField inputs',
    );

    await tester.enterText(textFieldsInModal.first, 'Test Entry');
    await tester.pump();
    expect(find.text('Test Entry'), findsOneWidget);
  }

  testWidgets('NewComplaintBottomSheet opens on mobile, accepts input, and opens Voter Search modal',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => NewComplaintBottomSheet.show(ctx),
                child: const Text('Open Complaint Modal'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Complaint Modal'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Voter Details'), findsOneWidget);
    expect(find.text('Search from Voter List'), findsOneWidget);

    final textFields = find.byType(TextField);
    expect(textFields, findsWidgets);
    await tester.enterText(textFields.first, 'Ramesh');
    await tester.pump();
    expect(find.text('Ramesh'), findsOneWidget);

    await tester.tap(find.text('Search from Voter List'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Filter voters from electoral roll'), findsOneWidget);
  });

  testWidgets('NewLetterBottomSheet opens on mobile and accepts text input',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => NewLetterBottomSheet.show(ctx),
                child: const Text('Open Letter Modal'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Letter Modal'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    final textFields = find.byType(TextField);
    expect(textFields, findsWidgets);

    await tester.enterText(textFields.first, 'Suresh');
    await tester.pump();
    expect(find.text('Suresh'), findsOneWidget);
  });

  testWidgets('LetterTypeManagerSheet opens on mobile without overflow',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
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
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Letter Types Manager'), findsOneWidget);
  });

  testWidgets('CreateSurveyBottomSheet opens on mobile and accepts survey title input',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showModalBottomSheet<bool>(
                  context: ctx,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const CreateSurveyBottomSheet(),
                ),
                child: const Text('Open Survey Modal'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Survey Modal'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    final textFields = find.byType(TextField);
    expect(textFields, findsWidgets);

    await tester.enterText(textFields.first, 'Water Supply Feedback');
    await tester.pump();
    expect(find.text('Water Supply Feedback'), findsOneWidget);
  });

  testWidgets('AppModalHeader and AppFieldLabel render cleanly across en, mr, and hi',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    for (final lang in ['en', 'mr', 'hi']) {
      appLanguageValueNotifier.value = lang;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppModalHeader(
                    icon: Icons.edit_note_rounded,
                    title: 'New Request',
                    subtitle: 'Register citizen details',
                    onClose: () {},
                  ),
                  const SizedBox(height: 12),
                  const AppFieldLabel(label: 'Full Name', isRequired: true),
                  TextField(
                    decoration: appInputDecoration(hint: 'Enter name...'),
                  ),
                  const SizedBox(height: 12),
                  const AppFieldLabel(label: 'Notes', optionalHint: 'Optional'),
                  TextField(
                    decoration: appInputDecoration(hint: 'Optional notes...'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(2));
    }
    appLanguageValueNotifier.value = 'en';
  });

  final fabScreens = <String, Widget Function()>{
    'ComplaintsScreen': () => const ComplaintsScreen(),
    'LettersScreen': () => const LettersScreen(),
    'VisitorsScreen': () => const VisitorsScreen(),
    'DiaryScreen': () => const DiaryScreen(),
    'GovernmentSchemesScreen': () => const GovernmentSchemesScreen(),
    'WardProblemsScreen': () => const WardProblemsScreen(),
    'WorkHistoryScreen': () => const WorkHistoryScreen(),
    'PossibleImprovementsScreen': () => const PossibleImprovementsScreen(),
    'WardProvisionsScreen': () => const WardProvisionsScreen(),
    'GbRegisterScreen': () => const GbRegisterScreen(),
    'WardBudgetScreen': () => const WardBudgetScreen(),
    'GovernmentOfficeScreen': () => const GovernmentOfficeScreen(),
    'VotersScreen': () => const VotersScreen(),
    'SadasyaScreen': () => const SadasyaScreen(),
    'TeamScreen': () => const TeamScreen(),
    'VoterFormsScreen': () => const VoterFormsScreen(),
    'OppositionScreen': () => const OppositionScreen(),
    'SocialOrganizationsScreen': () => const SocialOrganizationsScreen(),
    'HousingSocietiesScreen': () => const HousingSocietiesScreen(),
    'EventsScreen': () => const EventsScreen(),
    'GalleryScreen': () => const GalleryScreen(),
    'NewspaperClippingsScreen': () => const NewspaperClippingsScreen(),
  };

  for (final entry in fabScreens.entries) {
    testWidgets('${entry.key} input modal opens cleanly and accepts text on mobile',
        (WidgetTester tester) async {
      await verifyFabInputModal(
        tester,
        screenName: entry.key,
        screen: entry.value(),
      );
    });
  }

  testWidgets('TeamScreen Access Control (Permissions & Management Access) works on mobile',
      (WidgetTester tester) async {
    setMobileViewport(tester);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: const MaterialApp(
          home: TeamScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final fab = find.byType(FloatingActionButton);
    expect(fab, findsOneWidget);
    await tester.tap(fab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final scrollable = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    ).first;

    // Scroll to Permissions (Access Control) section
    await tester.dragUntilVisible(
      find.text('Permissions (Access Control)'),
      scrollable,
      const Offset(0, -300),
    );
    await tester.pump();

    expect(find.text('Permissions (Access Control)'), findsOneWidget);
    expect(find.text('5 / 40 selected'), findsOneWidget);
    expect(find.text('Select All'), findsOneWidget);

    // Select All permissions
    await tester.ensureVisible(find.text('Select All'));
    await tester.tap(find.text('Select All'));
    await tester.pump();
    expect(find.text('40 / 40 selected'), findsOneWidget);
    expect(find.text('Deselect All'), findsOneWidget);

    // Deselect All permissions
    await tester.tap(find.text('Deselect All'));
    await tester.pump();
    expect(find.text('0 / 40 selected'), findsOneWidget);

    // Toggle an individual permission checkbox
    final complaintsPerm = find.text('Complaints & Requests');
    await tester.ensureVisible(complaintsPerm);
    await tester.tap(complaintsPerm);
    await tester.pump();
    expect(find.text('1 / 40 selected'), findsOneWidget);

    // Scroll to Management Access: Assign Work to Other Staff
    await tester.dragUntilVisible(
      find.text('Assign Work to Other Staff'),
      scrollable,
      const Offset(0, -250),
    );
    await tester.pump();
    expect(find.text('Assign Work to Other Staff'), findsOneWidget);

    final assignCheckbox = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Checkbox),
    ).last;
    final initialVal = tester.widget<Checkbox>(assignCheckbox).value;
    await tester.ensureVisible(assignCheckbox);
    await tester.tap(assignCheckbox);
    await tester.pump();
    expect(tester.widget<Checkbox>(assignCheckbox).value, equals(!(initialVal ?? false)));
  });

  testWidgets(
      'MainScaffold keeps inner screen Add FABs completely above CurvedBottomBar and tappable',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(() {
      tester.view.resetViewPadding();
      tester.view.resetPadding();
    });

    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    // Start directly on complaints so DashboardScreen does not schedule Supabase realtime disconnect timers.
    container.read(activeScreenProvider.notifier).setScreen('complaints');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: MainScaffold(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    Future<void> verifyScreenFabAboveBar(String screenKey, String expectedLabel) async {
      container.read(activeScreenProvider.notifier).setScreen(screenKey);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();

      final bottomBar = find.byType(CurvedBottomBar);
      expect(bottomBar, findsOneWidget);
      final barRect = tester.getRect(bottomBar);

      final fab = find.widgetWithText(FloatingActionButton, expectedLabel);
      expect(
        fab,
        findsOneWidget,
        reason: '$screenKey inside MainScaffold should render visible "$expectedLabel" FAB',
      );
      final fabRect = tester.getRect(fab);
      expect(
        fabRect.bottom <= barRect.top,
        isTrue,
        reason: '$screenKey FAB ($fabRect) must sit completely above CurvedBottomBar ($barRect)',
      );
      expect(
        fabRect.right <= 390.0 && fabRect.left >= 0.0,
        isTrue,
        reason: '$screenKey FAB ($fabRect) must be within horizontal screen bounds',
      );

      await tester.tap(fab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.byType(BottomSheet),
        findsOneWidget,
        reason: 'Tapping "$expectedLabel" inside MainScaffold should open its BottomSheet',
      );

      // Dismiss bottom sheet before switching screens
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await verifyScreenFabAboveBar('complaints', 'New Complaint');
    await verifyScreenFabAboveBar('letters', 'New Letter');
    await verifyScreenFabAboveBar('diary', 'New Task');
    await verifyScreenFabAboveBar('visitors', 'Log Visitor');
  });
}
