import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:nagarsevak_mobile/core/localization/app_translations.dart';
import 'package:nagarsevak_mobile/presentation/providers/language_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_pdf_report_theme.dart';
import 'package:nagarsevak_mobile/presentation/widgets/app_report_preview_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const reportColumnKeys = [
    'date_time',
    'citizen_info',
    'title_type',
    'location_area',
    'staff',
    'status',
    'date',
    'type',
    'priority',
    'due_date',
    'category',
    'subject',
    'area',
    'description',
    'scheme_name',
    'name',
    'mobile',
    'work_title',
    'location',
    'actions',
    '#',
  ];

  test('All report column keys resolve properly in en, mr, and hi', () {
    for (final key in reportColumnKeys) {
      final en = AppTranslations.getReportColumn(key, 'en');
      final mr = AppTranslations.getReportColumn(key, 'mr');
      final hi = AppTranslations.getReportColumn(key, 'hi');

      expect(en, isNotEmpty, reason: 'en empty for $key');
      expect(mr, isNotEmpty, reason: 'mr empty for $key');
      expect(hi, isNotEmpty, reason: 'hi empty for $key');

      expect(
        en.startsWith('common.report_columns.'),
        isFalse,
        reason: 'Missing en translation for report column key: $key',
      );
      expect(
        mr.startsWith('common.report_columns.'),
        isFalse,
        reason: 'Missing mr translation for report column key: $key',
      );
      expect(
        hi.startsWith('common.report_columns.'),
        isFalse,
        reason: 'Missing hi translation for report column key: $key',
      );
    }
  });

  test('Common report statuses and priorities translate in en, mr, and hi', () {
    for (final status in ['Pending', 'In Progress', 'Completed', 'Resolved', 'Rejected']) {
      final en = AppTranslations.getStatus(status, 'en');
      final mr = AppTranslations.getStatus(status, 'mr');
      final hi = AppTranslations.getStatus(status, 'hi');
      expect(en, isNotEmpty);
      expect(mr, isNotEmpty);
      expect(hi, isNotEmpty);
      expect(mr, isNot(equals(en)), reason: 'mr status "$status" fell back to English');
      expect(hi, isNot(equals(en)), reason: 'hi status "$status" fell back to English');
    }

    for (final priority in ['High', 'Medium', 'Low']) {
      final en = AppTranslations.getPriority(priority, 'en');
      final mr = AppTranslations.getPriority(priority, 'mr');
      final hi = AppTranslations.getPriority(priority, 'hi');
      expect(en, isNotEmpty);
      expect(mr, isNotEmpty);
      expect(hi, isNotEmpty);
    }
  });

  test('WebReportTheme builds valid PDF documents for en, mr, and hi with Devanagari support', () async {
    for (final lang in ['en', 'mr', 'hi']) {
      final doc = await WebReportTheme.createDocument(lang: lang);
      final title = AppTranslations.pick(
        lang,
        en: 'Citizen Grievance & Complaints Register',
        mr: 'नागरी तक्रारी व अडचणी रजिस्टर',
        hi: 'नागरिक शिकायत रजिस्टर',
      );
      final colStatus = AppTranslations.getReportColumn('status', lang);

      doc.addPage(
        pw.Page(
          pageFormat: WebReportTheme.pageFormat,
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 8),
              pw.Text(colStatus, style: const pw.TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );

      final Uint8List bytes = await doc.save();
      expect(bytes.isNotEmpty, isTrue, reason: 'PDF bytes empty for lang=$lang');
    }
  });

  for (final lang in ['en', 'mr', 'hi']) {
    testWidgets('AppReportPreviewModal renders cleanly on mobile (390x844) in $lang',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      appLanguageValueNotifier.value = lang;
      addTearDown(() => appLanguageValueNotifier.value = 'en');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppReportPreviewModal(
              title: AppTranslations.pick(
                lang,
                en: 'Citizen Grievance & Complaints Register',
                mr: 'नागरी तक्रारी व अडचणी रजिस्टर',
                hi: 'नागरिक शिकायत रजिस्टर',
              ),
              fileName: 'test_report_$lang',
              onBuildPdf: () async {
                final doc = await WebReportTheme.createDocument(lang: lang);
                doc.addPage(
                  pw.Page(
                    build: (ctx) => pw.Text('Sample $lang'),
                  ),
                );
                return doc.save();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AppReportPreviewModal), findsOneWidget);
    });
  }
}
