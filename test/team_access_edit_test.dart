import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/team_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/team_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/team/desktop_team_view.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/team/team_member_profile_screen.dart';
import 'package:nagarsevak_mobile/presentation/screens/team/team_screen.dart';

class _FakeAdminAuthNotifier extends AuthNotifier {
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

class _FakeTeamRepository extends TeamRepository {
  final List<TeamMemberModel> members;
  List<String>? lastUpdatedAccessPermissions;
  bool? lastUpdatedCanAssignWork;
  TeamMemberModel? lastUpdatedMember;

  _FakeTeamRepository(this.members);

  @override
  Future<List<TeamMemberModel>> getTeamMembers({
    String? category,
    String? area,
    String? searchQuery,
    String? query,
    String? partyWing,
  }) async {
    return List<TeamMemberModel>.from(members);
  }

  @override
  Future<Map<String, int>> getTeamStats() async => {
        'total': members.length,
        'office': members.where((m) => m.category == 'Office').length,
        'party': members.where((m) => m.category == 'Party').length,
        'cooperative': members.where((m) => m.category == 'Cooperative').length,
        'total_tasks': 0,
        'completed_tasks': 0,
      };

  @override
  Future<List<TeamTaskModel>> getMemberTasks(String staffId, {int limit = 50}) async =>
      const [];

  @override
  Future<TeamMemberModel> updateMemberAccess({
    required String memberId,
    required List<String> permissions,
    required bool canAssignWork,
    String? tenantId,
  }) async {
    lastUpdatedAccessPermissions = List<String>.from(permissions);
    lastUpdatedCanAssignWork = canAssignWork;
    final idx = members.indexWhere((m) => m.id == memberId);
    final updated = members[idx].copyWith(
      permissions: List<String>.from(permissions),
      canAssignWork: canAssignWork,
    );
    members[idx] = updated;
    return updated;
  }

  @override
  Future<TeamMemberModel> updateTeamMember(TeamMemberModel member) async {
    lastUpdatedMember = member;
    final idx = members.indexWhere((m) => m.id == member.id);
    if (idx != -1) {
      members[idx] = member;
    }
    return member;
  }
}

TeamMemberModel _sampleMember() => TeamMemberModel(
      id: 'staff-1',
      name: 'Ramesh Kulkarni',
      nameMarathi: 'Ramesh Kulkarni',
      mobile: '+919876543210',
      email: 'ramesh@test.gov',
      role: 'Staff',
      area: 'Ward 12',
      category: 'Office',
      permissions: const ['complaints'],
      canAssignWork: false,
      tenantId: 'tenant-1',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DesktopTeamView allows granting new access and removing existing access via Manage Access and Edit modal',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeTeamRepository([_sampleMember()]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAdminAuthNotifier.new),
          teamRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopTeamView(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Initial access badge reflects 1 permission ('complaints')
    expect(find.text('1 Access Feature(s)'), findsOneWidget);

    // 1. Open dedicated Manage Access Control dialog
    await tester.tap(find.text('1 Access Feature(s)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Manage Access Control'), findsOneWidget);
    expect(find.text('1/39'), findsOneWidget);

    // Grant 'Letters & Applications' and remove 'Complaints & Requests'
    await tester.tap(find.text('Letters & Applications'));
    await tester.pump();
    expect(find.text('2/39'), findsOneWidget);

    await tester.tap(find.text('Complaints & Requests'));
    await tester.pump();
    expect(find.text('1/39'), findsOneWidget);

    // Toggle 'Assign Work to Other Staff'
    await tester.tap(find.text('Assign Work to Other Staff'));
    await tester.pump();

    // Save Access
    await tester.tap(find.text('Save Access'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.lastUpdatedAccessPermissions, equals(['letters']));
    expect(repo.lastUpdatedCanAssignWork, isTrue);

    // 2. Re-open Edit modal and remove all remaining permissions (Clear All) cleanly
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Edit Staff Details'), findsOneWidget);
    await tester.ensureVisible(find.text('Select All'));
    await tester.tap(find.text('Select All'));
    await tester.pump();
    expect(find.text('Clear All'), findsOneWidget);

    await tester.ensureVisible(find.text('Clear All'));
    await tester.tap(find.text('Clear All'));
    await tester.pump();
    expect(find.text('0/39'), findsOneWidget);

    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.lastUpdatedMember?.permissions, isEmpty);
    expect(find.text('No Features Assigned'), findsOneWidget);
  });

  testWidgets('Mobile TeamScreen card and table expose Access Control editing to add and remove permissions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeTeamRepository([_sampleMember()]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAdminAuthNotifier.new),
          teamRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: TeamScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Access (1)'), findsOneWidget);
    await tester.ensureVisible(find.text('Access (1)'));
    await tester.tap(find.text('Access (1)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Manage Feature Access'), findsOneWidget);

    // Add Letters & Applications, remove Complaints & Requests
    await tester.tap(find.text('Letters & Applications'));
    await tester.pump();
    await tester.tap(find.text('Complaints & Requests'));
    await tester.pump();

    await tester.ensureVisible(find.text('Save Access Control'));
    await tester.tap(find.text('Save Access Control'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(repo.lastUpdatedAccessPermissions, equals(['letters']));

    // Verify table view also shows Manage Access & Edit buttons
    await tester.tap(find.byIcon(Icons.table_rows_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byIcon(Icons.admin_panel_settings_outlined), findsWidgets);
    expect(find.byIcon(Icons.edit_outlined), findsWidgets);
  });

  testWidgets('Mobile TeamMemberProfileScreen displays and edits feature access live',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final member = _sampleMember();
    final repo = _FakeTeamRepository([member]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAdminAuthNotifier.new),
          teamRepoProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: TeamMemberProfileScreen(member: member),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Feature Access Control'), findsOneWidget);
    expect(find.text('Complaints & Requests'), findsOneWidget);

    await tester.tap(find.text('Edit Access'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Manage Feature Access'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Letters & Applications'),
    ));
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Complaints & Requests'),
    ));
    await tester.pump();

    await tester.ensureVisible(find.text('Save Access Control'));
    await tester.tap(find.text('Save Access Control'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(repo.lastUpdatedAccessPermissions, equals(['letters']));
    expect(find.text('Letters & Applications'), findsOneWidget);
    expect(find.text('Complaints & Requests'), findsNothing);
  });
}
