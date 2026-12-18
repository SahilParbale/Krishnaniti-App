import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nagarsevak_mobile/core/services/delta_sync_cache.dart';
import 'package:nagarsevak_mobile/core/services/realtime_sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DeltaSyncCache.clearForTable purges matching table cache prefixes', () async {
    SharedPreferences.setMockInitialValues({});
    await DeltaSyncCache.mergeAndSave(
      'works_tenant1',
      const [],
      const [
        {'id': 'w1', 'title': 'Road repair', 'updated_at': '2026-12-18T10:00:00Z'}
      ],
    );
    await DeltaSyncCache.mergeAndSave(
      'visitors_tenant1',
      const [],
      const [
        {'id': 'v1', 'name': 'Citizen', 'updated_at': '2026-12-18T10:00:00Z'}
      ],
    );

    expect((await DeltaSyncCache.load('works_tenant1')).rows, isNotEmpty);
    expect((await DeltaSyncCache.load('visitors_tenant1')).rows, isNotEmpty);

    await DeltaSyncCache.clearForTable('works');

    expect((await DeltaSyncCache.load('works_tenant1')).rows, isEmpty);
    expect((await DeltaSyncCache.load('visitors_tenant1')).rows, isNotEmpty);
  });

  test('RealtimeSyncService.notifyLocalMutation triggers matching listeners', () async {
    var complaintsTriggered = 0;
    var visitorsTriggered = 0;

    final subComplaints = RealtimeSyncService.instance.listen(
      const ['complaints', 'personal_requests'],
      () => complaintsTriggered++,
    );
    final subVisitors = RealtimeSyncService.instance.listen(
      const ['visitors'],
      () => visitorsTriggered++,
    );

    RealtimeSyncService.instance.notifyLocalMutation(const ['complaints']);
    await Future<void>.delayed(Duration.zero);

    expect(complaintsTriggered, 1);
    expect(visitorsTriggered, 0);

    await subComplaints.cancel();
    await subVisitors.cancel();
  });
}

