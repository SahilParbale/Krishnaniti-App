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

  test('WebReportTheme.needsHarfBuzz detects mr, hi, and Devanagari content in en', () {
    expect(WebReportTheme.needsHarfBuzz('mr'), isTrue);
    expect(WebReportTheme.needsHarfBuzz('hi'), isTrue);
    expect(WebReportTheme.needsHarfBuzz('en', ['Ward 12', 'Pending']), isFalse);
    expect(WebReportTheme.needsHarfBuzz('en', ['प्रभाग १२']), isTrue);
  });

  test(
    'WebReportTheme.generateHtmlPdfBytes and generateCustomHtmlPdfBytes render Devanagari conjuncts in mr and hi',
    () async {
      for (final lang in ['mr', 'hi']) {
        final tableBytes = await WebReportTheme.generateHtmlPdfBytes(
          title: AppTranslations.pick(
            lang,
            en: 'Complaints Report',
            mr: 'प्रभाग क्र. १२ तक्रार व विनंती अहवाल',
            hi: 'वार्ड क्र. १२ शिकायत एवं अनुरोध रिपोर्ट',
          ),
          subtitle: AppTranslations.pick(
            lang,
            en: 'Detailed Register',
            mr: 'सविस्तर नोंदवही (क्ष, त्र, ज्ञ, श्र, क्र)',
            hi: 'विस्तृत पंजिका (क्ष, त्र, ज्ञ, श्र, क्र)',
          ),
          dateFormatted: AppTranslations.formatDate(DateTime(2026, 12, 10), lang),
          totalCount: 12,
          kpiItems: [
            ReportKpiItem(
              label: AppTranslations.pick(lang, en: 'Total', mr: 'एकूण', hi: 'कुल'),
              value: AppTranslations.formatDigits('12', lang),
            ),
            ReportKpiItem(
              label: AppTranslations.pick(lang, en: 'Resolved', mr: 'सोडवलेले', hi: 'सुलझाए गए'),
              value: AppTranslations.formatDigits('8', lang),
              accentHex: '#15803D',
            ),
          ],
          headers: [
            AppTranslations.getReportColumn('#', lang),
            AppTranslations.getReportColumn('subject', lang),
            AppTranslations.getReportColumn('status', lang),
          ],
          rows: [
            [
              AppTranslations.formatDigits('1', lang),
              lang == 'mr' ? 'पाणीपुरवठा व स्वच्छता प्रश्न' : 'जलापूर्ति एवं स्वच्छता समस्या',
              AppTranslations.getStatus('Pending', lang),
            ],
          ],
          columnWidths: const [0.5, 3.0, 1.5],
          columnAlignments: const ['center', 'left', 'center'],
          summaryText: lang == 'mr' ? 'अंदाजित तरतूद: ₹ ५०,०००' : 'अनुमानित प्रावधान: ₹ ५०,०००',
          lang: lang,
        );
        expect(tableBytes.length, greaterThan(100), reason: 'Empty HTML table PDF for $lang');
        expect(String.fromCharCodes(tableBytes.take(4)), '%PDF');

        final customBytes = await WebReportTheme.generateCustomHtmlPdfBytes(
          bodyHtml: '''
            <div class="report-header">
              <div><h1 class="report-title">${WebReportTheme.escapeHtml(lang == 'mr' ? 'अधिकृत प्रमाणपत्र व शिफारस पत्र' : 'आधिकारिक प्रमाणपत्र एवं अनुशंसा पत्र')}</h1></div>
            </div>
            <div class="card">${WebReportTheme.escapeHtml(lang == 'mr' ? 'प्रभाग क्र. १२ अंतर्गत विकासकामे अहवाल' : 'वार्ड क्र. १२ अंतर्गत विकास कार्य रिपोर्ट')}</div>
          ''',
          lang: lang,
          fallbackTitle: lang == 'mr' ? 'अहवाल' : 'रिपोर्ट',
          fallbackLines: const ['प्रभाग क्र. १२'],
        );
        expect(customBytes.length, greaterThan(100), reason: 'Empty Custom HTML PDF for $lang');
        expect(String.fromCharCodes(customBytes.take(4)), '%PDF');
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('WebReportTheme.generateHarfBuzzTablePdfBytes shapes Devanagari vyanjans via TextPainter',
      (WidgetTester tester) async {
    final bytes = await tester.runAsync(() async {
      return WebReportTheme.generateHarfBuzzTablePdfBytes(
        title: 'प्रभाग क्र. १२ तक्रार अहवाल',
        subtitle: 'क्ष, त्र, ज्ञ, श्र, प्र, क्र जोडाक्षरे तपासणी',
        dateFormatted: '१०/१२/२०२६',
        totalCount: 1,
        foundLabel: 'एकूण',
        kpiItems: const [
          ReportKpiItem(label: 'एकूण तक्रारी', value: '१'),
          ReportKpiItem(label: 'प्रलंबित', value: '१', accentHex: '#92400E'),
        ],
        headers: const ['क्र.', 'तक्रार विषय', 'स्थिती'],
        rows: const [
          ['१', 'पाणीपुरवठा व रस्ते दुरुस्ती प्रलंबित', 'प्रलंबित'],
        ],
        columnWidths: const [0.5, 3.0, 1.5],
        columnAlignments: const ['center', 'left', 'center'],
        summaryText: 'प्रभाग क्र. १२',
        lang: 'mr',
      );
    });
    expect(bytes, isNotNull);
    expect(bytes!.length, greaterThan(100));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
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
