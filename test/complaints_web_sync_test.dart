import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/services/realtime_sync_service.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/complaints/desktop_complaints_view.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/complaints_screen.dart';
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
        tenantId: 'tenant-web-1',
      ),
    );
  }
}

class _FakeComplaintsSyncRepo extends ComplaintsRepository {
  int getComplaintsCalls = 0;
  int getPersonalRequestsCalls = 0;
  final List<ComplaintModel> complaints = [];
  final List<ComplaintModel> personalRequests = [];

  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async => const [];

  @override
  Future<List<ComplaintModel>> getComplaints({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    getComplaintsCalls++;
    return List<ComplaintModel>.from(complaints);
  }

  @override
  Future<List<ComplaintModel>> getPersonalRequests({
    String? statusFilter,
    String? searchQuery,
    int limit = 100,
  }) async {
    getPersonalRequestsCalls++;
    return List<ComplaintModel>.from(personalRequests);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ComplaintModel.fromJson parses Web ComplaintForm.tsx complaints row into IST cleanly', () {
    final model = ComplaintModel.fromJson({
      'id': 501,
      'problem': 'Broken Drain Cover\nMain road manhole cover damaged near school',
      'category': 'Drainage',
      'priority': 'High',
      'status': 'Pending',
      'location': 'Ward 12',
      'area': 'Ganesh Nagar',
      'source': 'Website',
      'tenant_id': 'tenant-web-1',
      'created_at': '2027-01-01T07:12:00.000+00:00',
      'description_meta': {
        'submitter_name': 'Suresh Kulkarni',
        'submitter_mobile': '+91 9876543210',
        'people_affected': '150',
        'original_title': 'Broken Drain Cover',
        'original_description': 'Main road manhole cover damaged near school',
      },
    });

    expect(model.id, '501');
    expect(model.title, 'Broken Drain Cover');
    expect(model.description, 'Main road manhole cover damaged near school');
    expect(model.category, 'Drainage');
    expect(model.citizenName, 'Suresh Kulkarni');
    expect(model.citizenMobile, '+91 9876543210');
    expect(model.createdAt.hour, 12);
    expect(model.createdAt.minute, 42);
  });

  testWidgets('ComplaintsScreen (Mobile) refetches on screen switch and realtime sync', (tester) async {
    final repo = _FakeComplaintsSyncRepo();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          complaintsRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: ComplaintsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialCalls = repo.getComplaintsCalls;
    expect(initialCalls, greaterThanOrEqualTo(1));

    repo.complaints.add(
      ComplaintModel.fromJson({
        'id': 888,
        'problem': 'Web Water Supply Issue\nLow pressure in morning',
        'category': 'Water',
        'status': 'Pending',
        'location': 'Ward 12',
        'area': 'Ganesh Nagar',
        'source': 'Website',
        'created_at': '2027-01-01T08:00:00Z',
        'description_meta': {
          'submitter_name': 'Meena Joshi',
          'submitter_mobile': '9876543210',
          'original_title': 'Web Water Supply Issue',
          'original_description': 'Low pressure in morning',
        },
      }),
    );

    final container = ProviderScope.containerOf(tester.element(find.byType(ComplaintsScreen)));
    container.read(activeScreenProvider.notifier).setScreen('dashboard');
    await tester.pump();
    container.read(activeScreenProvider.notifier).setScreen('complaints');
    await tester.pumpAndSettle();

    final afterSwitchCalls = repo.getComplaintsCalls;
    expect(afterSwitchCalls, greaterThan(initialCalls));
    expect(find.textContaining('Web Water Supply Issue'), findsWidgets);

    RealtimeSyncService.instance.notifyLocalMutation(const ['complaints']);
    await tester.pumpAndSettle();
    expect(repo.getComplaintsCalls, greaterThan(afterSwitchCalls));
  });

  testWidgets('DesktopComplaintsView refetches on screen switch and realtime sync', (tester) async {
    final repo = _FakeComplaintsSyncRepo();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          complaintsRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: DesktopComplaintsView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialCalls = repo.getComplaintsCalls;
    expect(initialCalls, greaterThanOrEqualTo(1));

    repo.complaints.add(
      ComplaintModel.fromJson({
        'id': 999,
        'problem': 'Desktop Synced Streetlight\nPole 7 dark',
        'category': 'StreetLight',
        'status': 'Pending',
        'location': 'Ward 12',
        'area': 'Shivaji Nagar',
        'source': 'Website',
        'created_at': '2027-01-01T08:15:00Z',
        'description_meta': {
          'submitter_name': 'Ajay Deshmukh',
          'original_title': 'Desktop Synced Streetlight',
          'original_description': 'Pole 7 dark',
        },
      }),
    );

    final container = ProviderScope.containerOf(tester.element(find.byType(DesktopComplaintsView)));
    container.read(activeScreenProvider.notifier).setScreen('letters');
    await tester.pump();
    container.read(activeScreenProvider.notifier).setScreen('complaints');
    await tester.pumpAndSettle();

    final afterSwitchCalls = repo.getComplaintsCalls;
    expect(afterSwitchCalls, greaterThan(initialCalls));
    expect(find.textContaining('Desktop Synced Streetlight'), findsWidgets);

    RealtimeSyncService.instance.notifyLocalMutation(const ['complaints']);
    await tester.pumpAndSettle();
    expect(repo.getComplaintsCalls, greaterThan(afterSwitchCalls));
  });
}

