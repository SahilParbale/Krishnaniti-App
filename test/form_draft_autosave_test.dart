import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/data/models/complaint_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_model.dart';
import 'package:nagarsevak_mobile/data/models/letter_type_model.dart';
import 'package:nagarsevak_mobile/data/models/staff_model.dart';
import 'package:nagarsevak_mobile/data/models/user_model.dart';
import 'package:nagarsevak_mobile/data/repositories/complaints_repository.dart';
import 'package:nagarsevak_mobile/data/repositories/letters_repository.dart'
    as letters_repo;
import 'package:nagarsevak_mobile/presentation/providers/auth_provider.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/new_letter_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthNotifier extends AuthNotifier {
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

class _FakeComplaintsRepo implements ComplaintsRepository {
  int createCalls = 0;

  @override
  Future<List<StaffModel>> getStaffList({bool forceRefresh = false}) async =>
      const [];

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
    createCalls++;
    return ComplaintModel(
      id: 'cmp-$createCalls',
      title: title,
      description: description,
      category: category,
      status: 'Pending',
      createdAt: DateTime(2026, 12, 31),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLettersRepo implements letters_repo.LettersRepository {
  int createCalls = 0;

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
    createCalls++;
    return LetterModel(
      id: 'let-$createCalls',
      title: subject.isNotEmpty ? subject : type,
      letterType: type,
      status: 'Pending',
      isIncoming: false,
      area: area,
      details: {'name': name, 'subject': subject},
      createdAt: DateTime(2026, 12, 31),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() async {
    FormDraftService.resetCacheForTesting();
    SharedPreferences.setMockInitialValues({});
    await FormDraftService.warmUp();
  });

  group('FormDraftService', () {
    test('saves, loads, scopes by tenant, and removes empty resets', () async {
      await FormDraftService.saveDraft(
        'complaint_form',
        {'title': 'Water Leakage', 'description': 'Near Market'},
        tenantId: 'tenant-a',
      );
      await FormDraftService.saveDraft(
        'complaint_form',
        {'title': 'Other Tenant Issue'},
        tenantId: 'tenant-b',
      );

      final loadedA = await FormDraftService.loadDraft(
        'complaint_form',
        tenantId: 'tenant-a',
      );
      final loadedB = await FormDraftService.loadDraft(
        'complaint_form',
        tenantId: 'tenant-b',
      );

      expect(loadedA?['title'], 'Water Leakage');
      expect(loadedB?['title'], 'Other Tenant Issue');

      // Saving with hasContent=false clears the stored draft (matching useFormDraft.ts)
      await FormDraftService.saveDraft(
        'complaint_form',
        {'title': ''},
        tenantId: 'tenant-a',
        hasContent: false,
      );
      expect(
        await FormDraftService.loadDraft('complaint_form', tenantId: 'tenant-a'),
        isNull,
      );
      expect(
        (await FormDraftService.loadDraft(
          'complaint_form',
          tenantId: 'tenant-b',
        ))?['title'],
        'Other Tenant Issue',
      );
    });

    test('serializes and restores remote/http XFile entries', () {
      final serialized = FormDraftService.serializeXFiles([
        XFile(
          'https://cdn.example.com/photo.jpg',
          name: 'photo.jpg',
          mimeType: 'image/jpeg',
        ),
        XFile(''),
      ]);
      expect(serialized, hasLength(1));

      final restored = FormDraftService.restoreXFiles(serialized);
      expect(restored, hasLength(1));
      expect(restored.first.path, 'https://cdn.example.com/photo.jpg');
      expect(restored.first.mimeType, 'image/jpeg');
    });

    test('warmUp hydrates cache and loadDraftSync reads immediately', () async {
      await FormDraftService.saveDraft(
        'visitor_form',
        {'name': 'Suresh Patil', 'purpose': 'Water Pipeline'},
        tenantId: 'tenant-1',
      );
      FormDraftService.resetCacheForTesting();
      expect(
        FormDraftService.loadDraftSync('visitor_form', tenantId: 'tenant-1'),
        isNull,
      );

      await FormDraftService.warmUp();
      final hydrated = FormDraftService.loadDraftSync(
        'visitor_form',
        tenantId: 'tenant-1',
      );
      expect(hydrated?['name'], 'Suresh Patil');
      expect(hydrated?['purpose'], 'Water Pipeline');
    });

    test('FormDraftBinding ignores unchanged edit baseline and restores edits',
        () async {
      // Edit mode with pre-populated initial values: should NOT flag as draft
      final nameEdit1 = TextEditingController(text: 'Original Name');
      final noteEdit1 = TextEditingController(text: 'Original Note');
      String status1 = 'Pending';

      final binding1 = FormDraftBinding(
        draftKey: 'visitor_edit_42',
        tenantId: 'tenant-1',
        controllers: {'name': nameEdit1, 'note': noteEdit1},
        extraValues: () => {'status': status1},
        restoreExtra: (data) {
          if (data['status'] is String) status1 = data['status'] as String;
        },
        hasExtraChanges: () => status1 != 'Pending',
        resetExtra: () => status1 = 'Pending',
      );
      binding1.attachAndRestore();
      expect(binding1.hasDraft, isFalse);

      // Modify field -> debounce flush saves draft
      nameEdit1.text = 'Updated Citizen';
      status1 = 'Completed';
      binding1.notifyChanged();
      expect(binding1.hasDraft, isTrue);
      await binding1.flushNow();
      binding1.dispose();
      nameEdit1.dispose();
      noteEdit1.dispose();

      // Reopen Edit modal -> restores unsaved edits synchronously
      final nameEdit2 = TextEditingController(text: 'Original Name');
      final noteEdit2 = TextEditingController(text: 'Original Note');
      String status2 = 'Pending';
      final binding2 = FormDraftBinding(
        draftKey: 'visitor_edit_42',
        tenantId: 'tenant-1',
        controllers: {'name': nameEdit2, 'note': noteEdit2},
        extraValues: () => {'status': status2},
        restoreExtra: (data) {
          if (data['status'] is String) status2 = data['status'] as String;
        },
        hasExtraChanges: () => status2 != 'Pending',
        resetExtra: () {
          status2 = 'Pending';
          nameEdit2.text = '';
          noteEdit2.text = '';
        },
      );
      binding2.attachAndRestore();
      expect(binding2.hasDraft, isTrue);
      expect(nameEdit2.text, 'Updated Citizen');
      expect(status2, 'Completed');

      // Submitting clears stored draft
      await binding2.markSubmitted();
      expect(binding2.hasDraft, isFalse);
      expect(
        await FormDraftService.loadDraft('visitor_edit_42', tenantId: 'tenant-1'),
        isNull,
      );
      binding2.dispose();
      nameEdit2.dispose();
      noteEdit2.dispose();
    });
  });

  group('Form draft autosave across Mobile and Desktop', () {
    testWidgets('DraftStatusBanner renders localized text and clear action',
        (tester) async {
      bool cleared = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DraftStatusBanner(
                  visible: true,
                  lang: 'en',
                  onClear: () => cleared = true,
                ),
                DraftStatusBanner(
                  visible: true,
                  lang: 'mr',
                  onClear: () {},
                ),
                DraftStatusBanner(
                  visible: false,
                  lang: 'en',
                  onClear: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Draft autosaved'), findsOneWidget);
      expect(find.text('मसुदा जतन केला'), findsOneWidget);
      await tester.tap(find.text('Clear draft'));
      expect(cleared, isTrue);
    });
    testWidgets(
        'NewComplaintBottomSheet autosaves and restores across reopen, and clears on submit',
        (tester) async {
      final fakeRepo = _FakeComplaintsRepo();
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(430, 900));

      Widget buildApp(Widget child) {
        return ProviderScope(
          overrides: [
            authStateProvider.overrideWith(() => _TestAuthNotifier()),
            complaintsRepoProvider.overrideWithValue(fakeRepo),
            appLanguageProvider.overrideWith(() => AppLanguageNotifier()),
          ],
          child: MaterialApp(home: child),
        );
      }

      // 1. Open NewComplaintBottomSheet, type title & description, close without submitting
      await tester.pumpWidget(
        buildApp(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => NewComplaintBottomSheet.show(context),
                  child: const Text('Open Form'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'e.g. Garbage not collected'),
        'Streetlight Outage',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Describe the issue in detail...'),
        'Three poles are dark near Gandhi Chowk',
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Draft autosaved'), findsOneWidget);

      // Dismiss bottom sheet (simulates accidental close / navigation away)
      Navigator.of(tester.element(find.byType(NewComplaintBottomSheet))).pop();
      await tester.pumpAndSettle();

      // 2. Reopen on Desktop width (dialog mode) and verify draft restored!
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      expect(find.text('Streetlight Outage'), findsOneWidget);
      expect(
        find.text('Three poles are dark near Gandhi Chowk'),
        findsOneWidget,
      );
      expect(find.text('Draft autosaved'), findsOneWidget);

      // 3. Submit complaint and verify draft is cleared
      final submitBtn = find.widgetWithText(ElevatedButton, 'Submit Complaint');
      await tester.scrollUntilVisible(
        submitBtn,
        300,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.createCalls, 1);

      // Reopen again -> form must be fresh, with no leftover draft
      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();
      expect(find.text('Streetlight Outage'), findsNothing);
      expect(find.text('Draft autosaved'), findsNothing);
    });

    testWidgets(
        'NewLetterBottomSheet autosaves fields and restores them when reopened',
        (tester) async {
      final fakeLetters = _FakeLettersRepo();
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(430, 900));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith(() => _TestAuthNotifier()),
            letters_repo.lettersRepoProvider.overrideWithValue(fakeLetters),
            appLanguageProvider.overrideWith(() => AppLanguageNotifier()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => NewLetterBottomSheet.show(context),
                    child: const Text('Open Letter'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Letter'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'First Name').first,
        'Ramesh',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Last Name').first,
        'Kulkarni',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'e.g. Ganesh Nagar, Lane 3'),
        'Shivaji Nagar',
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Draft autosaved'), findsOneWidget);

      // Close sheet without submitting
      Navigator.of(tester.element(find.byType(NewLetterBottomSheet))).pop();
      await tester.pumpAndSettle();

      // Reopen sheet -> saved fields are restored automatically
      await tester.tap(find.text('Open Letter'));
      await tester.pumpAndSettle();

      expect(find.text('Ramesh'), findsOneWidget);
      expect(find.text('Kulkarni'), findsOneWidget);
      expect(find.text('Shivaji Nagar'), findsOneWidget);
      expect(find.text('Draft autosaved'), findsOneWidget);

      // Clear draft manually -> fields reset and stay cleared on reopen
      await tester.tap(find.text('Clear draft'));
      await tester.pumpAndSettle();
      expect(find.text('Draft autosaved'), findsNothing);

      Navigator.of(tester.element(find.byType(NewLetterBottomSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Letter'));
      await tester.pumpAndSettle();
      expect(find.text('Ramesh'), findsNothing);
    });
  });
}

