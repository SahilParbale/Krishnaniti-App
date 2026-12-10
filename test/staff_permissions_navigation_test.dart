import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart' show LettersRepository;
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/dashboard/desktop_dashboard_view.dart';
import 'package:nagarsevak_mobile/presentation/desktop/shell/desktop_command_palette.dart';
import 'package:nagarsevak_mobile/presentation/desktop/shell/desktop_header.dart';
import 'package:nagarsevak_mobile/presentation/navigation/curved_bottom_bar.dart';
import 'package:nagarsevak_mobile/presentation/navigation/main_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/navigation/radial_quick_access_menu.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/custom_navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/dashboard/dashboard_screen.dart' as dash;
import 'package:nagarsevak_mobile/presentation/screens/settings/bar_customization_screen.dart';

class _FakeComplaintsRepo extends ComplaintsRepository {
  @override
  Future<Map<String, int>> getComplaintStats() async =>
      const {'total': 0, 'pending': 0, 'inProgress': 0, 'resolved': 0};

  @override
  Future<List<ComplaintModel>> getComplaints({
    String? statusFilter,
    String? searchQuery,
    int limit = 50,
  }) async =>
      const [];
}

class _FakeVotersRepo extends VotersRepository {
  @override
  Future<int> getVotersCount() async => 0;
}

class _FakeLettersRepo extends LettersRepository {
  @override
  Future<int> getLettersCount() async => 0;
}

class _ComplaintsOnlyStaffAuthNotifier extends AuthNotifier {
  @override
  AsyncValue<UserModel?> build() {
    return AsyncValue.data(
      UserModel(
        id: 'staff-complaints-1',
        name: 'Complaints Staff',
        email: 'complaints.staff@test.gov',
        role: 'staff',
        isStaff: true,
        permissions: const ['complaints'],
      ),
    );
  }
}

class _LettersOnlyStaffAuthNotifier extends AuthNotifier {
  @override
  AsyncValue<UserModel?> build() {
    return AsyncValue.data(
      UserModel(
        id: 'staff-letters-1',
        name: 'Letters Staff',
        email: 'letters.staff@test.gov',
        role: 'staff',
        isStaff: true,
        permissions: const ['letters'],
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  test('Staff assigned only complaints gets [dashboard, complaints] bar & [complaints] quick access',
      () {
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final bottomSlots = container.read(customBottomBarProvider);
    final quickSlots = container.read(customQuickActionsProvider);
    final permittedKeys = container.read(permittedModulesProvider).map((e) => e.key).toList();

    expect(bottomSlots, equals(['dashboard', 'complaints']));
    expect(quickSlots, equals(['complaints']));
    expect(permittedKeys, equals(['dashboard', 'complaints']));

    final radialItems = RadialQuickAccessMenu.buildItemsFromConfigs(
      quickSlots.map(getModuleConfig).toList(),
    );
    expect(radialItems.length, equals(1));
    expect(radialItems.single.id, equals('complaints'));
  });

  testWidgets(
      'MainScaffold toolbar shows only Dashboard, Requests & Complaints, Profile and radial menu shows only Complaints',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    appLanguageValueNotifier.value = 'en';

    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    // Start directly on complaints so DashboardScreen realtime client is not mounted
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

    final bottomBar = find.byType(CurvedBottomBar);
    expect(bottomBar, findsOneWidget);

    // Exactly 3 toolbar tabs: Dashboard, Requests & Complaints, Profile
    expect(
      find.descendant(of: bottomBar, matching: find.text('Dashboard')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bottomBar, matching: find.text('Requests & Complaints')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bottomBar, matching: find.text('Profile')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bottomBar, matching: find.text('Letters')),
      findsNothing,
    );

    // Tap Profile tab in CurvedBottomBar -> switches to profile_settings
    await tester.tap(find.descendant(of: bottomBar, matching: find.text('Profile')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(activeScreenProvider), equals('profile_settings'));

    // Tap Requests & Complaints tab -> switches to complaints
    await tester.tap(
      find.descendant(of: bottomBar, matching: find.text('Requests & Complaints')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(activeScreenProvider), equals('complaints'));

    // Guard unpermitted screen redirect -> resets cleanly to dashboard
    container.read(activeScreenProvider.notifier).setScreen('letters');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(activeScreenProvider), equals('dashboard'));

    // Cleanly unmount DashboardScreen and advance past Supabase realtime disconnect timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('RadialQuickAccessMenu with 1 permitted item renders only that item cleanly',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    appLanguageValueNotifier.value = 'en';

    final items = RadialQuickAccessMenu.buildItemsFromConfigs([getModuleConfig('complaints')]);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: RadialQuickAccessMenu(
              centerOffset: const Offset(195, 780),
              customItems: items,
              onSelect: (_) {},
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Requests & Complaints'), findsOneWidget);
    expect(find.text('Work History'), findsNothing);
    expect(find.text('Voter Search'), findsNothing);
    expect(find.text('Letters'), findsNothing);
    expect(find.text('Diary'), findsNothing);
  });

  testWidgets('BarCustomizationView handles restricted staff slot counts without RangeError',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    appLanguageValueNotifier.value = 'en';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BarCustomizationView(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Bottom Navigation Bar (3 Tabs)'), findsOneWidget);
    expect(find.text('Radial Quick Access (1 Slot)'), findsOneWidget);
    expect(find.text('Requests & Complaints'), findsNWidgets(2));
    expect(find.text('Letters'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mobile DashboardScreen Quick Actions shows only Complaints for complaints-only staff',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    appLanguageValueNotifier.value = 'en';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
          complaintsRepoProvider.overrideWith((_) => _FakeComplaintsRepo()),
          votersRepoProvider.overrideWith((_) => _FakeVotersRepo()),
          dash.lettersRepoProvider.overrideWith((_) => _FakeLettersRepo()),
        ],
        child: MaterialApp(
          home: dash.DashboardScreen(onTabChange: (_) {}),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Quick actions:'), findsOneWidget);
    expect(find.text('Complaints'), findsOneWidget);
    expect(find.text('+ New Request'), findsOneWidget);
    expect(find.text('Search Voter'), findsNothing);
    expect(find.text('Staff / Team'), findsNothing);
    expect(find.text('Diary'), findsNothing);
    expect(find.text('Visitor Log'), findsNothing);
    expect(find.text('WhatsApp'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('DesktopDashboardView Quick Actions shows only Complaints for complaints-only staff',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopDashboardView(),
          ),
        ),
      ),
    );
    await tester.pump();
    for (int i = 0; i < 10 && find.text('Quick actions:').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }

    expect(find.text('Quick actions:'), findsOneWidget);
    expect(find.text('Complaints'), findsOneWidget);
    expect(find.text('New Request'), findsOneWidget);
    expect(find.text('Search Voter'), findsNothing);
    expect(find.text('Staff'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('DesktopHeader and DesktopCommandPalette enforce staff permissions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    // 1. Letters-only staff must NOT see + New Grievance in DesktopHeader
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authStateProvider.overrideWith(_LettersOnlyStaffAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DesktopHeader(
              onOpenCommandPalette: () {},
              onNewComplaint: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('+ New Grievance'), findsNothing);

    // 2. Complaints-only staff sees + New Grievance and filtered Command Palette
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authStateProvider.overrideWith(_ComplaintsOnlyStaffAuthNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DesktopHeader(
                  onOpenCommandPalette: () {},
                  onNewComplaint: () {},
                ),
                Expanded(
                  child: DesktopCommandPalette(onSelectScreen: (_) {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final palette = find.byType(DesktopCommandPalette);
    expect(find.text('+ New Grievance'), findsOneWidget);
    expect(find.descendant(of: palette, matching: find.text('3 Modules Integrated')), findsOneWidget);
    expect(find.descendant(of: palette, matching: find.text('Dashboard')), findsOneWidget);
    expect(find.descendant(of: palette, matching: find.text('Requests & Complaints')), findsOneWidget);
    expect(find.descendant(of: palette, matching: find.text('Profile & Settings')), findsOneWidget);
    expect(find.descendant(of: palette, matching: find.text('Letters')), findsNothing);
    expect(find.descendant(of: palette, matching: find.text('My Team')), findsNothing);
    expect(find.descendant(of: palette, matching: find.text('Voters')), findsNothing);
  });
}
