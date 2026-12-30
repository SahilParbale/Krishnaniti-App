import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagarsevak_mobile/core/theme/app_colors.dart';
import 'package:nagarsevak_mobile/core/theme/app_theme.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/screens/complaints/new_complaint_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/screens/letters/new_letter_bottom_sheet.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_modal_sheet.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_required_fields_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    dismissRequiredFieldsHighlights();
    appLanguageValueNotifier.value = 'en';
  });

  testWidgets('validateAndShowRequiredPopup highlights only the first empty field, then advances in sequence after filling', (tester) async {
    bool? validResult;
    final titleCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Filled note');
    final descCtrl = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppFieldLabel(label: 'Issue Title', isRequired: true),
                TextField(controller: titleCtrl),
                const SizedBox(height: 12),
                const AppFieldLabel(label: 'Optional Note'),
                TextField(controller: noteCtrl),
                const SizedBox(height: 12),
                const AppFieldLabel(label: 'Description', isRequired: true),
                TextField(controller: descCtrl),
                const SizedBox(height: 16),
                Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () async {
                      validResult = await validateAndShowRequiredPopup(
                        ctx,
                        lang: 'en',
                        fields: [
                          RequiredFieldCheck('Issue Title *', titleCtrl.text.trim().isEmpty),
                          RequiredFieldCheck('Optional Note', noteCtrl.text.trim().isEmpty),
                          RequiredFieldCheck('Description *', descCtrl.text.trim().isEmpty),
                        ],
                      );
                    },
                    child: const Text('Submit Form'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Submit 1: Both required fields empty -> highlight ONLY the 1st field ('Issue Title')
    await tester.tap(find.text('Submit Form'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(validResult, isFalse);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('required_field_callout')), findsOneWidget);
    expect(find.text('Please fill out this field.'), findsOneWidget);

    final highlightPaint = tester.widget<CustomPaint>(
      find.byKey(const ValueKey('required_field_highlight_0')),
    );
    expect(highlightPaint.painter.toString(), isNotEmpty);
    final dynamic painter = highlightPaint.painter;
    expect(painter.borderColor, AppColors.brand500);

    // Callout sits directly below the first TextField (Issue Title), well above Description
    final titleBoxRect = tester.getRect(find.byType(TextField).at(0));
    final descBoxRect = tester.getRect(find.byType(TextField).at(2));
    final calloutRect = tester.getRect(find.byKey(const ValueKey('required_field_callout')));
    expect(calloutRect.top, greaterThanOrEqualTo(titleBoxRect.bottom - 2));
    expect(calloutRect.top, lessThan(descBoxRect.top));

    // Typing into Issue Title clears the callout immediately
    await tester.enterText(find.byType(TextField).at(0), 'Garbage issue');
    await tester.pump();
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);

    // Submit 2: Issue Title is filled, Description is still empty -> moves in sequence to Description
    await tester.tap(find.text('Submit Form'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(validResult, isFalse);
    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('required_field_callout')), findsOneWidget);

    final secondCalloutRect =
        tester.getRect(find.byKey(const ValueKey('required_field_callout')));
    expect(secondCalloutRect.top, greaterThanOrEqualTo(descBoxRect.bottom - 2));

    // Submit 3: Fill Description too -> returns true with no callout
    await tester.enterText(find.byType(TextField).at(2), 'Not collected for 3 days');
    await tester.pump();
    await tester.tap(find.text('Submit Form'));
    await tester.pump();
    expect(validResult, isTrue);
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('validateAndShowRequiredPopup renders Marathi copy cleanly', (tester) async {
    final nameCtrl = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppFieldLabel(label: 'पूर्ण नाव', isRequired: true),
                TextField(controller: nameCtrl),
                const SizedBox(height: 16),
                Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () async {
                      await validateAndShowRequiredPopup(
                        ctx,
                        lang: 'mr',
                        fields: [
                          RequiredFieldCheck('पूर्ण नाव *', nameCtrl.text.isEmpty),
                        ],
                      );
                    },
                    child: const Text('Submit MR'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Submit MR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('कृपया हे क्षेत्र भरा.'), findsOneWidget);
    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4100));
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NewComplaintBottomSheet highlights only the first empty mandatory field with pointer callout', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: NewComplaintBottomSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final submitBtn = find.widgetWithText(ElevatedButton, 'Submit Complaint');
    await tester.dragUntilVisible(
      submitBtn,
      find.byType(Scrollable).first,
      const Offset(0, -350),
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();
    await tester.pump();

    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);
    expect(find.text('Please fill out this field.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4100));
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('NewLetterBottomSheet highlights only the first empty mandatory field with pointer callout', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: NewLetterBottomSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final submitBtn = find.widgetWithText(ElevatedButton, 'Create Request');
    await tester.dragUntilVisible(
      submitBtn,
      find.byType(Scrollable).first,
      const Offset(0, -350),
    );
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();
    await tester.pump();

    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);
    expect(find.text('Please fill out this field.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4100));
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop showDialog form highlights first empty field then next after filling', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final schemeNameCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (outerCtx) => ElevatedButton(
              onPressed: () {
                showDialog<void>(
                  context: outerCtx,
                  builder: (ctx) => Dialog(
                    child: SizedBox(
                      width: 520,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Scheme Name *'),
                            const SizedBox(height: 6),
                            TextField(controller: schemeNameCtrl),
                            const SizedBox(height: 12),
                            const Text('Description *'),
                            const SizedBox(height: 6),
                            TextField(controller: descCtrl),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () async {
                                await validateAndShowRequiredPopup(
                                  ctx,
                                  lang: 'en',
                                  fields: [
                                    RequiredFieldCheck('Scheme Name', schemeNameCtrl.text.trim().isEmpty),
                                    RequiredFieldCheck('Description', descCtrl.text.trim().isEmpty),
                                  ],
                                );
                              },
                              child: const Text('Save Scheme'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open Modal'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Modal'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Scheme'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.byKey(const ValueKey('required_field_highlight_0')), findsOneWidget);
    expect(find.text('Please fill out this field.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Housing Scheme');
    await tester.pump();
    await tester.tap(find.text('Save Scheme'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    final secondFieldRect = tester.getRect(find.byType(TextField).at(1));
    final calloutRect = tester.getRect(find.byKey(const ValueKey('required_field_callout')));
    expect(calloutRect.top, greaterThanOrEqualTo(secondFieldRect.bottom - 2));

    await tester.pump(const Duration(milliseconds: 4100));
    expect(find.byKey(const ValueKey('required_field_callout')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
