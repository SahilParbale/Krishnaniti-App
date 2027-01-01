import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/services/realtime_sync_service.dart';
import 'package:nagarsevak_mobile/data/models/letter_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_type_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart';
import 'package:nagarsevak_mobile/presentation/desktop/screens/letters/desktop_letters_view.dart';
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/navigation_provider.dart';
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
        tenantId: 'tenant-web-1',
      ),
    );
  }
}

class _FakeLettersRepo extends LettersRepository {
  int outgoingFetchCount = 0;
  int incomingFetchCount = 0;
  final List<LetterModel> outgoing = [];
  final List<LetterModel> incoming = [];

  @override
  Future<List<LetterModel>> getLetters({
    required bool isIncoming,
    int limit = 50,
  }) async {
    if (isIncoming) {
      incomingFetchCount++;
      return List<LetterModel>.from(incoming);
    }
    outgoingFetchCount++;
    return List<LetterModel>.from(outgoing);
  }

  @override
  Future<List<LetterTypeModel>> getLetterTypes() async => const [];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('LetterModel.fromJson parses Web LetterForm.tsx letter_requests rows cleanly', () {
    final model = LetterModel.fromJson({
      'id': 'req-web-1',
      'user_id': '+91 9876543210',
      'type': 'Bonafide',
      'area': 'Kothrud',
      'status': 'Pending',
      'tenant_id': 'tenant-web-1',
      'created_at': '2027-01-01T07:12:00.000+00:00',
      'details': {
        'name': 'Ramesh Patil',
        'subject': 'Residential Bonafide Request',
        'text': 'Lane 2, Kothrud',
        'purpose': 'College admission',
        'mobile': '+91 9876543210',
      },
    }, isIncoming: false);

    expect(model.id, 'req-web-1');
    expect(model.citizenName, 'Ramesh Patil');
    expect(model.subject, 'Residential Bonafide Request');
    expect(model.address, 'Lane 2, Kothrud');
    expect(model.purpose, 'College admission');
    expect(model.status, 'Pending');
    expect(model.createdAt.hour, 12);
    expect(model.createdAt.minute, 42);
  });

  testWidgets('LettersScreen (Mobile) refetches when switching back to letters screen or receiving realtime sync', (tester) async {
    final repo = _FakeLettersRepo();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith(_FakeAuthNotifier.new),
          dash.lettersRepoProvider.overrideWithValue(repo),
          lettersRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: LettersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialCount = repo.outgoingFetchCount;
    expect(initialCount, greaterThanOrEqualTo(1));

    // Simulate a Web-submitted letter request arriving in DB
    repo.outgoing.add(
      LetterModel.fromJson({
        'id': 'web-letter-42',
        'user_id': '9999988888',
        'type': 'Income Certificate',
        'area': 'Ward 12',
        'status': 'Pending',
        'created_at': '2027-01-01T07:30:00Z',
        'details': {
          'name': 'Web Citizen',
          'subject': 'Income Letter from Web',
          'text': 'Ward 12',
          'purpose': 'Scholarship',
        },
      }, isIncoming: false),
    );

    // Navigating away and back to 'letters' refreshes automatically
    final container = ProviderScope.containerOf(tester.element(find.byType(LettersScreen)));
    container.read(activeScreenProvider.notifier).setScreen('dashboard');
    await tester.pump();
    container.read(activeScreenProvider.notifier).setScreen('letters');
    await tester.pumpAndSettle();

    final afterSwitchCount = repo.outgoingFetchCount;
    expect(afterSwitchCount, greaterThan(initialCount));
    expect(find.textContaining('Web Citizen'), findsWidgets);

    // Simulate Realtime emission for letter_requests
    RealtimeSyncService.instance.notifyLocalMutation(const ['letter_requests']);
    await tester.pumpAndSettle();
    expect(repo.outgoingFetchCount, greaterThan(afterSwitchCount));
  });

  testWidgets('DesktopLettersView refetches when switching back to letters screen', (tester) async {
    final repo = _FakeLettersRepo();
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
          lettersRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: DesktopLettersView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialCount = repo.outgoingFetchCount;
    expect(initialCount, greaterThanOrEqualTo(1));

    repo.outgoing.add(
      LetterModel.fromJson({
        'id': 'web-desktop-letter-99',
        'user_id': '8888877777',
        'type': 'Residence Certificate',
        'area': 'Sector 2',
        'status': 'Pending',
        'created_at': '2027-01-01T08:00:00Z',
        'details': {
          'name': 'Desktop Synced Citizen',
          'subject': 'Address Proof Letter',
          'text': 'Sector 2',
          'purpose': 'Bank',
        },
      }, isIncoming: false),
    );

    final container = ProviderScope.containerOf(tester.element(find.byType(DesktopLettersView)));
    container.read(activeScreenProvider.notifier).setScreen('complaints');
    await tester.pump();
    container.read(activeScreenProvider.notifier).setScreen('letters');
    await tester.pumpAndSettle();

    expect(repo.outgoingFetchCount, greaterThan(initialCount));
    expect(find.textContaining('Desktop Synced Citizen'), findsWidgets);
  });
}
