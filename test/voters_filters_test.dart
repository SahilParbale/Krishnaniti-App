import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/data/models/paginated_result.dart';
import 'package:nagarsevak_mobile/data/models/voter_model.dart';
import 'package:nagarsevak_mobile/data/repositories/voters_repository.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/voters/voters_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CapturedFilterCall {
  final String? genderFilter;
  final String? addressFilter;
  final String? houseNoFilter;
  final String? casteFilter;
  final String? favourFilter;

  const _CapturedFilterCall({
    this.genderFilter,
    this.addressFilter,
    this.houseNoFilter,
    this.casteFilter,
    this.favourFilter,
  });
}

class _FakeVotersRepo implements VotersRepository {
  final List<VoterModel> sampleVoters;
  final List<_CapturedFilterCall> calls = [];

  _FakeVotersRepo(this.sampleVoters);

  @override
  Future<PaginatedResult<VoterModel>> getPaginatedVoters({
    int page = 1,
    int pageSize = 25,
    String? query,
    String? boothFilter,
    String? favourFilter,
    String? genderFilter,
    String? ageRangeFilter,
    String? addressFilter,
    String? houseNoFilter,
    String? casteFilter,
    bool isFriendOnly = false,
  }) async {
    calls.add(
      _CapturedFilterCall(
        genderFilter: genderFilter,
        addressFilter: addressFilter,
        houseNoFilter: houseNoFilter,
        casteFilter: casteFilter,
        favourFilter: favourFilter,
      ),
    );
    return PaginatedResult<VoterModel>(
      items: sampleVoters,
      totalCount: sampleVoters.length,
      currentPage: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<Map<String, int>> getVotersStats() async => {
        'total': sampleVoters.length,
        'favourable': 1,
        'neutral': 0,
        'booths': 1,
      };

  @override
  Future<List<String>> getBoothsList() async => ['12'];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('VoterModel handles Doubtful and Swing labels consistently', () {
    final doubtful = VoterModel(
      id: '1',
      epicNo: 'ABC1234',
      nameMarathi: 'अमित पाटील',
      nameEnglish: 'Amit Patil',
      age: 34,
      gender: 'M',
      address: 'Shaniwar Peth',
      booth: '12',
      favour: 'Doubtful',
    );
    expect(doubtful.favourLabel('en'), 'Undecided');
    expect(doubtful.favourLabel('mr'), 'अनिश्चित');
    expect(doubtful.favourLabelMarathi, 'अनिश्चित');
  });

  testWidgets('VotersScreen filter sheet exposes Web Other gender, Address, House No & Caste filters',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    appLanguageValueNotifier.value = 'en';

    final repo = _FakeVotersRepo([
      VoterModel(
        id: 'v1',
        epicNo: 'XYZ1001',
        nameMarathi: 'मीना कुलकर्णी',
        nameEnglish: 'Meena Kulkarni',
        age: 32,
        gender: 'F',
        address: 'Sadashiv Peth',
        houseNo: '42',
        caste: 'Brahmin',
        booth: '12',
        favour: 'Favourable',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          votersRepoProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: VotersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'Other'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Other'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Filter by address...'),
      'Sadashiv Peth',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'House no...'),
      '४२',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Filter caste...'),
      'General',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Apply Filters'));
    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();

    final lastCall = repo.calls.last;
    expect(lastCall.genderFilter, 'O');
    expect(lastCall.addressFilter, 'Sadashiv Peth');
    expect(lastCall.houseNoFilter, '42');
    expect(lastCall.casteFilter, 'General');

    // Open again and Reset
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    final resetCall = repo.calls.last;
    expect(resetCall.genderFilter, isNull);
    expect(resetCall.addressFilter, isNull);
    expect(resetCall.houseNoFilter, isNull);
    expect(resetCall.casteFilter, isNull);
  });
}
