import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/presentation/navigation/curved_bottom_bar.dart';
import 'package:nagarsevak_mobile/presentation/navigation/main_scaffold.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/complaints_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/diary/diary_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/events/events_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/letters_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/schemes/government_schemes_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/team/team_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/visitors/visitors_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/voters/voters_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_budget/ward_budget_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/ward_problems/ward_problems_screen.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.view.resetViewInsets();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetViewInsets();
    });
  }

  Future<void> verifyFabDoesNotMoveOnKeyboard(
    WidgetTester tester, {
    required String name,
    required Widget screen,
  }) async {
    setMobileViewport(tester);
    SharedPreferences.setMockInitialValues({});
    appLanguageValueNotifier.value = 'en';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    final fabFinder = find.byType(FloatingActionButton);
    expect(fabFinder, findsOneWidget, reason: '$name should render a FloatingActionButton');
    final rectBefore = tester.getRect(fabFinder);

    // Simulate soft keyboard opening when user taps Search
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump(const Duration(milliseconds: 250));

    final rectAfter = tester.getRect(fabFinder);
    expect(
      rectAfter,
      rectBefore,
      reason: '$name FAB moved when soft keyboard opened: before=$rectBefore after=$rectAfter',
    );
  }

  testWidgets('Mobile screens keep FloatingActionButton anchored when keyboard opens',
      (WidgetTester tester) async {
    final screens = <String, Widget>{
      'ComplaintsScreen': const ComplaintsScreen(),
      'LettersScreen': const LettersScreen(),
      'GovernmentSchemesScreen': const GovernmentSchemesScreen(),
      'DiaryScreen': const DiaryScreen(),
      'VisitorsScreen': const VisitorsScreen(),
      'VotersScreen': const VotersScreen(),
      'TeamScreen': const TeamScreen(),
      'WardBudgetScreen': const WardBudgetScreen(),
      'WardProblemsScreen': const WardProblemsScreen(),
      'EventsScreen': const EventsScreen(),
    };

    for (final entry in screens.entries) {
      await verifyFabDoesNotMoveOnKeyboard(
        tester,
        name: entry.key,
        screen: entry.value,
      );
    }
  });

  testWidgets('MainScaffold keeps CurvedBottomBar and nested FAB anchored when keyboard opens',
      (WidgetTester tester) async {
    setMobileViewport(tester);
    SharedPreferences.setMockInitialValues({
      'active_role_features_all': '[]',
    });

    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
      ],
    );
    addTearDown(container.dispose);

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

    Future<void> checkScreenInShell(String screenKey, String fabLabel) async {
      tester.view.resetViewInsets();
      container.read(activeScreenProvider.notifier).setScreen(screenKey);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final barFinder = find.byType(CurvedBottomBar);
      final fabFinder = find.widgetWithText(FloatingActionButton, fabLabel);
      expect(barFinder, findsOneWidget);
      expect(fabFinder, findsOneWidget);

      final barBefore = tester.getRect(barFinder);
      final fabBefore = tester.getRect(fabFinder);

      // Open soft keyboard
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump(const Duration(milliseconds: 250));

      final barAfter = tester.getRect(barFinder);
      final fabAfter = tester.getRect(fabFinder);

      expect(
        barAfter,
        barBefore,
        reason: '$screenKey: CurvedBottomBar moved on keyboard open ($barBefore -> $barAfter)',
      );
      expect(
        fabAfter,
        fabBefore,
        reason: '$screenKey: FAB "$fabLabel" moved on keyboard open ($fabBefore -> $fabAfter)',
      );
    }

    await checkScreenInShell('complaints', 'New Complaint');
    await checkScreenInShell('letters', 'New Letter');
    await checkScreenInShell('diary', 'New Task');
    await checkScreenInShell('visitors', 'Log Visitor');
  });
}
