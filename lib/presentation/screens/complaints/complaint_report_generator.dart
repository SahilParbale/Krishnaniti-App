import 'dart:typed_data';
import 'package:flutter/material.dart' as m show BuildContext, Color, FontWeight, TextAlign;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../core/localization/app_translations.dart';
import '../../../data/models/complaint_model.dart';
import '../../providers/language_provider.dart';
import '../../widgets/app_pdf_report_theme.dart';
import '../../widgets/app_report_preview_modal.dart';

/// Official Complaints Report Generator matching Nagarsevak-Managment (ComplaintReportGenerator.tsx)
class ComplaintReportGenerator {
  ComplaintReportGenerator._();

  static String _resolveArea(Map<String, String> cache, String? raw, String lang) {
    if (raw == null || raw.trim().isEmpty) return '';
    final clean = raw.trim();
    final domain = AppTranslations.getAreaName(clean, lang);
    final plainDigits = AppTranslations.formatDigits(clean, lang);
    if (domain != clean && domain != plainDigits) return domain;
    return PdfTranslationHelper.resolve(cache, clean, lang, fallback: clean);
  }

  static String _resolveStatus(Map<String, String> cache, String? raw, String lang) {
    if (raw == null || raw.trim().isEmpty) return '-';
    final clean = raw.trim();
    final domain = AppTranslations.getStatus(clean, lang);
    final plainDigits = AppTranslations.formatDigits(clean, lang);
    if (domain.toLowerCase() != clean.toLowerCase() && domain != plainDigits) {
      return AppTranslations.formatDigits(domain, lang);
    }
    if (lang == 'en' && !RegExp(r'[\u0900-\u097F]').hasMatch(clean)) {
      return AppTranslations.formatDigits(domain, lang);
    }
    return PdfTranslationHelper.resolve(cache, clean, lang);
  }

  static String _resolveComplaintType(Map<String, String> cache, String? raw, String lang) {
    if (raw == null || raw.trim().isEmpty) return '';
    final clean = raw.trim();
    final domain = AppTranslations.getComplaintType(clean, lang);
    final plainDigits = AppTranslations.formatDigits(clean, lang);
    if (domain.toLowerCase() != clean.toLowerCase() && domain != plainDigits) {
      return AppTranslations.formatDigits(domain, lang);
    }
    if (lang == 'en' && !RegExp(r'[\u0900-\u097F]').hasMatch(clean)) {
      return AppTranslations.formatDigits(domain, lang);
    }
    return PdfTranslationHelper.resolve(cache, clean, lang, fallback: clean);
  }

  /// Generates and prints multi-complaint ledger report matching web ComplaintReportGenerator.tsx
  static Future<void> generateAndPrintReport({
    m.BuildContext? context,
    required List<ComplaintModel> complaints,
    String? categoryFilter,
    String? statusFilter,
    String? areaFilter,
    String title = 'Complaints Report',
    String subtitle = 'Detailed Ward Complaints Register',
    String? lang,
  }) async {
    final activeLang = (lang != null && lang.isNotEmpty) ? lang : appLanguageValueNotifier.value;
    final pdf = await WebReportTheme.createDocument(lang: activeLang);
    final now = DateTime.now();
    final formattedDate = PdfTranslationHelper.formatDateTime(now, activeLang);
    final total = complaints.length;

    final results = await Future.wait([
      PdfTranslationHelper.batchText([
        if (title != 'Complaints Report') title,
        if (subtitle != 'Detailed Ward Complaints Register') subtitle,
        categoryFilter,
        statusFilter,
        areaFilter,
        for (final c in complaints) ...[
          c.title,
          c.description,
          c.category,
          c.area,
          c.location,
          c.status,
          c.ward,
        ],
      ], activeLang).timeout(const Duration(seconds: 4), onTimeout: () => <String, String>{}),
      PdfTranslationHelper.batchNames([
        for (final c in complaints) ...[
          c.citizenName,
          c.assignedStaffName,
          c.addedByStaffName,
        ],
      ], activeLang).timeout(const Duration(seconds: 4), onTimeout: () => <String, String>{}),
    ]);
    final textCache = results[0];
    final nameCache = results[1];

    final resolvedTitle = (title == 'Complaints Report')
        ? AppTranslations.pick(
            activeLang,
            en: 'Complaints Report',
            mr: 'तक्रार व नागरी समस्या अहवाल',
            hi: 'शिकायत एवं नागरिक समस्या रिपोर्ट',
          )
        : PdfTranslationHelper.resolve(textCache, title, activeLang, fallback: title);

    final resolvedSubtitle = (subtitle == 'Detailed Ward Complaints Register')
        ? AppTranslations.pick(
            activeLang,
            en: 'Detailed Ward Complaints Register',
            mr: 'सविस्तर प्रभाग तक्रार नोंदवही',
            hi: 'विस्तृत वार्ड शिकायत रजिस्टर',
          )
        : PdfTranslationHelper.resolve(textCache, subtitle, activeLang, fallback: subtitle);

    final activeFilters = <String>[];
    if (categoryFilter != null && categoryFilter.trim().isNotEmpty && categoryFilter.trim().toLowerCase() != 'all') {
      final label = AppTranslations.pick(activeLang, en: 'Category', mr: 'वर्गवारी', hi: 'श्रेणी');
      activeFilters.add('$label: ${_resolveComplaintType(textCache, categoryFilter, activeLang)}');
    }
    if (statusFilter != null && statusFilter.trim().isNotEmpty && statusFilter.trim().toLowerCase() != 'all') {
      final label = AppTranslations.pick(activeLang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति');
      activeFilters.add('$label: ${_resolveStatus(textCache, statusFilter, activeLang)}');
    }
    if (areaFilter != null && areaFilter.trim().isNotEmpty && areaFilter.trim().toLowerCase() != 'all' && areaFilter.trim().toLowerCase() != 'all areas') {
      final label = AppTranslations.pick(activeLang, en: 'Area', mr: 'परिसर', hi: 'क्षेत्र');
      activeFilters.add('$label: ${_resolveArea(textCache, areaFilter, activeLang)}');
    }

    final anonymousText = AppTranslations.pick(activeLang, en: 'Anonymous', mr: 'निनावी', hi: 'अनाम');
    final unassignedText = AppTranslations.pick(activeLang, en: 'Unassigned', mr: 'अनियुक्त', hi: 'अनियुक्त');
    final emptyMsg = AppTranslations.pick(
      activeLang,
      en: 'No complaint records found for the selected filters.',
      mr: 'निवडलेल्या निकषांनुसार कोणत्याही तक्रारी आढळल्या नाहीत.',
      hi: 'चयनित फ़िल्टर के लिए कोई शिकायत रिकॉर्ड नहीं मिला।',
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: WebReportTheme.pageFormat,
        margin: WebReportTheme.pageMargin,
        header: (pw.Context context) {
          if (context.pageNumber > 1) {
            return WebReportTheme.buildContinuationHeader(
              context,
              title: resolvedTitle,
              lang: activeLang,
            );
          }
          return WebReportTheme.buildHeader(
            title: resolvedTitle,
            subtitle: resolvedSubtitle,
            dateFormatted: formattedDate,
            totalCount: total,
            lang: activeLang,
          );
        },
        footer: (pw.Context context) => WebReportTheme.buildFooter(context, lang: activeLang),
        build: (pw.Context context) {
          return [
            if (activeFilters.isNotEmpty)
              pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: pw.BoxDecoration(
                  color: WebReportTheme.slate50,
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: WebReportTheme.slate200, width: 0.5),
                ),
                child: pw.Text(
                  activeFilters.join('  |  '),
                  style: const pw.TextStyle(fontSize: 8.5, color: WebReportTheme.slate600),
                ),
              ),
            if (complaints.isEmpty)
              pw.Container(
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.all(40),
                child: pw.Text(
                  emptyMsg,
                  style: const pw.TextStyle(fontSize: 11, color: WebReportTheme.slate500),
                ),
              )
            else
              pw.TableHelper.fromTextArray(
                border: WebReportTheme.tableBorder,
                headerStyle: WebReportTheme.tableHeaderStyle,
                headerDecoration: WebReportTheme.tableHeaderDecoration,
                headerHeight: 22,
                cellHeight: 20,
                cellStyle: WebReportTheme.tableCellStyle,
                headerCount: 1,
                oddRowDecoration: WebReportTheme.oddRowDecoration,
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.5), // Date & Time (15%)
                  1: pw.FlexColumnWidth(1.8), // Citizen Info (18%)
                  2: pw.FlexColumnWidth(2.2), // Title & Type (22%)
                  3: pw.FlexColumnWidth(1.8), // Location / Area (18%)
                  4: pw.FlexColumnWidth(1.6), // Staff (16%)
                  5: pw.FlexColumnWidth(1.1), // Status (11%)
                },
                headers: [
                  AppTranslations.getReportColumn('date_time', activeLang),
                  AppTranslations.getReportColumn('citizen_info', activeLang),
                  AppTranslations.getReportColumn('title_type', activeLang),
                  AppTranslations.getReportColumn('location_area', activeLang),
                  AppTranslations.getReportColumn('staff', activeLang),
                  AppTranslations.getReportColumn('status', activeLang),
                ],
                data: complaints.map((c) {
                  final dateStr = PdfTranslationHelper.formatDate(c.createdAt, activeLang, pattern: 'dd/MM/yyyy');
                  final timeStr = AppTranslations.formatTime(c.createdAt, activeLang);

                  final citizenName = PdfTranslationHelper.resolveName(
                    nameCache,
                    c.citizenName,
                    activeLang,
                    fallback: anonymousText,
                  );
                  final citizenMobile = c.citizenMobile != null && c.citizenMobile!.trim().isNotEmpty
                      ? PdfTranslationHelper.formatNumber(c.citizenMobile!.trim(), activeLang)
                      : '';
                  final citizenInfo = citizenMobile.isNotEmpty
                      ? '$citizenName\n$citizenMobile'
                      : citizenName;

                  final resolvedTitleText = PdfTranslationHelper.resolve(textCache, c.title, activeLang);
                  final typeStr = _resolveComplaintType(textCache, c.category, activeLang);
                  final titleType = typeStr.isNotEmpty ? '$resolvedTitleText\n($typeStr)' : resolvedTitleText;

                  final area = _resolveArea(textCache, c.area, activeLang);
                  final location = _resolveArea(textCache, c.location, activeLang);
                  final locationArea = area.isNotEmpty && location.isNotEmpty && area != location
                      ? '$area\n$location'
                      : (area.isNotEmpty ? area : (location.isNotEmpty ? location : '-'));

                  final staff = PdfTranslationHelper.resolveName(
                    nameCache,
                    c.assignedStaffName,
                    activeLang,
                    fallback: unassignedText,
                  );

                  return [
                    '$dateStr\n$timeStr',
                    citizenInfo,
                    titleType,
                    locationArea,
                    staff,
                    _resolveStatus(textCache, c.status, activeLang),
                  ];
                }).toList(),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerLeft,
                  3: pw.Alignment.centerLeft,
                  4: pw.Alignment.centerLeft,
                  5: pw.Alignment.center,
                },
              ),
          ];
        },
      ),
    );

    final fileName = 'Complaints_Report_${DateFormat('yyyy-MM-dd').format(now)}';
    final bool useHarfBuzzHtml = activeLang == 'mr' || activeLang == 'hi';

    Future<List<int>> buildPdfBytes() async {
      if (!useHarfBuzzHtml) return pdf.save();
      final htmlHeaders = [
        AppTranslations.getReportColumn('date_time', activeLang),
        AppTranslations.getReportColumn('citizen_info', activeLang),
        AppTranslations.getReportColumn('title_type', activeLang),
        AppTranslations.getReportColumn('location_area', activeLang),
        AppTranslations.getReportColumn('staff', activeLang),
        AppTranslations.getReportColumn('status', activeLang),
      ];
      final htmlRows = complaints.map((c) {
        final dateStr = PdfTranslationHelper.formatDate(c.createdAt, activeLang, pattern: 'dd/MM/yyyy');
        final timeStr = AppTranslations.formatTime(c.createdAt, activeLang);
        final citizenName = PdfTranslationHelper.resolveName(
          nameCache,
          c.citizenName,
          activeLang,
          fallback: AppTranslations.pick(activeLang, en: 'Anonymous', mr: 'निनावी', hi: 'अनाम'),
        );
        final citizenMobile = AppTranslations.formatDigits(c.citizenMobile ?? '', activeLang);
        final citizenInfo = citizenMobile.isNotEmpty ? '$citizenName\n$citizenMobile' : citizenName;
        final cTitle = PdfTranslationHelper.resolve(textCache, c.title, activeLang);
        final cType = _resolveComplaintType(textCache, c.category, activeLang);
        final titleInfo = cType.isNotEmpty ? '$cTitle\n($cType)' : cTitle;
        final area = _resolveArea(textCache, c.area ?? c.location, activeLang);
        final staff = PdfTranslationHelper.resolveName(
          nameCache,
          c.assignedStaffName,
          activeLang,
          fallback: AppTranslations.pick(activeLang, en: 'Unassigned', mr: 'अनियुक्त', hi: 'अनियुक्त'),
        );
        final status = _resolveStatus(textCache, c.status, activeLang);
        return ['$dateStr\n$timeStr', citizenInfo, titleInfo, area, staff, status];
      }).toList();

      try {
        return await WebReportTheme.generateHtmlPdfBytes(
          title: resolvedTitle,
          subtitle: resolvedSubtitle,
          dateFormatted: formattedDate,
          totalCount: total,
          headers: htmlHeaders,
          rows: htmlRows,
          summaryText: activeFilters.isNotEmpty ? activeFilters.join('  |  ') : null,
          lang: activeLang,
        );
      } catch (_) {
        return pdf.save();
      }
    }

    if (context != null) {
      if (!context.mounted) return;
      await AppReportPreviewModal.show(
        context: context,
        title: resolvedTitle,
        subtitle: resolvedSubtitle,
        fileName: fileName,
        onBuildPdf: () async => Uint8List.fromList(await buildPdfBytes()),
      );
    } else {
      // Pre-compute PDF bytes BEFORE Printing.layoutPdf to avoid Android PrintManager deadlock with Printing.convertHtml.
      final prebuiltBytes = Uint8List.fromList(await buildPdfBytes());
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => prebuiltBytes,
        name: '$fileName.pdf',
      );
    }
  }

  /// Generates and prints a single grievance docket (Portrait A4) matching web docket generator
  static Future<void> generateAndPrintSingleComplaintDocket(
    ComplaintModel complaint, {
    m.BuildContext? context,
    String? lang,
  }) async {
    final activeLang = (lang != null && lang.isNotEmpty) ? lang : appLanguageValueNotifier.value;
    final pdf = await WebReportTheme.createDocument(lang: activeLang);
    final now = DateTime.now();
    final formattedDate = PdfTranslationHelper.formatDateTime(now, activeLang);

    final results = await Future.wait([
      PdfTranslationHelper.batchText([
        complaint.title,
        complaint.description,
        complaint.category,
        complaint.status,
        complaint.area,
        complaint.location,
        complaint.ward,
        complaint.workInProgress?.note,
        complaint.resolutionDetails?.note,
        for (final u in complaint.progressUpdates) u.note,
      ], activeLang).timeout(const Duration(seconds: 4), onTimeout: () => <String, String>{}),
      PdfTranslationHelper.batchNames([
        complaint.citizenName,
        complaint.assignedStaffName,
        complaint.addedByStaffName,
      ], activeLang).timeout(const Duration(seconds: 4), onTimeout: () => <String, String>{}),
    ]);
    final textCache = results[0];
    final nameCache = results[1];

    final rawTicketId = complaint.id.length >= 8
        ? '#TKT-${complaint.id.substring(0, 8).toUpperCase()}'
        : '#${complaint.id}';
    final ticketId = PdfTranslationHelper.formatNumber(rawTicketId, activeLang);
    final createdDateFormatted = PdfTranslationHelper.formatDate(
      complaint.createdAt,
      activeLang,
      pattern: 'dd MMM yyyy',
    );

    final systemTitle = AppTranslations.pick(
      activeLang,
      en: 'Nagarsevak Office Management System',
      mr: 'नगरसेवक कार्यालय व्यवस्थापन प्रणाली',
      hi: 'नगरसेवक कार्यालय प्रबंधन प्रणाली',
    );
    final docketTitle = AppTranslations.pick(
      activeLang,
      en: 'CITIZEN GRIEVANCE DOCKET',
      mr: 'नागरिक तक्रार नोंदवही',
      hi: 'नागरिक शिकायत डॉकेट',
    );
    final docketSubtitle = AppTranslations.pick(
      activeLang,
      en: 'Public Services Redressal Record',
      mr: 'लोकसेवा निवारण अभिलेख',
      hi: 'लोक सेवा निवारण रिकॉर्ड',
    );

    final datePrefix = AppTranslations.pick(activeLang, en: 'Date:', mr: 'दिनांक:', hi: 'दिनांक:');
    final statusPrefix = AppTranslations.pick(activeLang, en: 'STATUS:', mr: 'स्थिती:', hi: 'स्थिति:');
    final categoryPrefix = AppTranslations.pick(activeLang, en: 'CATEGORY:', mr: 'वर्गवारी:', hi: 'श्रेणी:');

    final statusLabel = _resolveStatus(textCache, complaint.status, activeLang);
    final categoryLabel = _resolveComplaintType(textCache, complaint.category, activeLang);

    final citizenInfoHeading = AppTranslations.pick(
      activeLang,
      en: 'CITIZEN INFORMATION',
      mr: 'नागरिक तपशील',
      hi: 'नागरिक विवरण',
    );
    final nameLabel = AppTranslations.pick(activeLang, en: 'Name:', mr: 'नाव:', hi: 'नाम:');
    final mobileLabel = AppTranslations.pick(activeLang, en: 'Mobile:', mr: 'मोबाईल:', hi: 'मोबाइल:');
    final locationLabel = AppTranslations.pick(activeLang, en: 'Location:', mr: 'पत्ता / परिसर:', hi: 'स्थान / क्षेत्र:');
    final assignedLabel = AppTranslations.pick(activeLang, en: 'Assigned Staff:', mr: 'नियुक्त कर्मचारी:', hi: 'नियुक्त कर्मचारी:');

    final anonymousText = AppTranslations.pick(activeLang, en: 'Anonymous', mr: 'निनावी', hi: 'अनाम');
    final unassignedText = AppTranslations.pick(activeLang, en: 'Unassigned', mr: 'अनियुक्त', hi: 'अनियुक्त');

    final citizenName = PdfTranslationHelper.resolveName(
      nameCache,
      complaint.citizenName,
      activeLang,
      fallback: anonymousText,
    );
    final citizenMobile = complaint.citizenMobile != null && complaint.citizenMobile!.trim().isNotEmpty
        ? PdfTranslationHelper.formatNumber(complaint.citizenMobile!.trim(), activeLang)
        : '-';
    final staffName = PdfTranslationHelper.resolveName(
      nameCache,
      complaint.assignedStaffName,
      activeLang,
      fallback: unassignedText,
    );

    final areaResolved = _resolveArea(textCache, complaint.area, activeLang);
    final locResolved = _resolveArea(textCache, complaint.location, activeLang);
    final locationText = areaResolved.isNotEmpty && locResolved.isNotEmpty && areaResolved != locResolved
        ? '$areaResolved, $locResolved'
        : (areaResolved.isNotEmpty ? areaResolved : (locResolved.isNotEmpty ? locResolved : '-'));

    final subjectDescHeading = AppTranslations.pick(
      activeLang,
      en: 'COMPLAINT SUBJECT & DESCRIPTION',
      mr: 'तक्रारीचा विषय आणि सविस्तर वर्णन',
      hi: 'शिकायत का विषय एवं विस्तृत विवरण',
    );

    final titleText = PdfTranslationHelper.resolve(textCache, complaint.title, activeLang);
    final descText = complaint.description.trim().isNotEmpty
        ? PdfTranslationHelper.resolve(textCache, complaint.description, activeLang)
        : titleText;

    final generatedByText = AppTranslations.formatDigits(
      AppTranslations.t('common.generated_by', lang: activeLang),
      activeLang,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: WebReportTheme.pageFormat,
        margin: WebReportTheme.pageMargin,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 12),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: WebReportTheme.brand600, width: 2)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          systemTitle,
                          style: const pw.TextStyle(fontSize: 9, color: WebReportTheme.slate500),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          docketTitle,
                          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand700),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          docketSubtitle,
                          style: const pw.TextStyle(fontSize: 9, color: WebReportTheme.slate500),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: pw.BoxDecoration(
                            color: WebReportTheme.brand50,
                            borderRadius: pw.BorderRadius.circular(4),
                            border: pw.Border.all(color: WebReportTheme.brand600, width: 0.5),
                          ),
                          child: pw.Text(
                            ticketId,
                            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand700),
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          '$datePrefix $createdDateFormatted',
                          style: const pw.TextStyle(fontSize: 8, color: WebReportTheme.slate400),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 16),

              // Status Banner
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: WebReportTheme.slate50,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: WebReportTheme.slate200),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '$statusPrefix ${activeLang == 'en' ? statusLabel.toUpperCase() : statusLabel}',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: WebReportTheme.brand700,
                      ),
                    ),
                    pw.Text(
                      '$categoryPrefix ${activeLang == 'en' ? categoryLabel.toUpperCase() : categoryLabel}',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: WebReportTheme.slate700,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),

              // Citizen & Grievance Details
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: WebReportTheme.slate200),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      citizenInfoHeading,
                      style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: WebReportTheme.slate700),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Text('$nameLabel $citizenName', style: const pw.TextStyle(fontSize: 9)),
                        ),
                        pw.Expanded(
                          child: pw.Text('$mobileLabel $citizenMobile', style: const pw.TextStyle(fontSize: 9)),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Text('$locationLabel $locationText', style: const pw.TextStyle(fontSize: 9)),
                        ),
                        pw.Expanded(
                          child: pw.Text('$assignedLabel $staffName', style: const pw.TextStyle(fontSize: 9)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),

              // Complaint description
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: WebReportTheme.slate200),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      subjectDescHeading,
                      style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: WebReportTheme.slate700),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(titleText, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: WebReportTheme.slate900)),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      descText,
                      style: const pw.TextStyle(fontSize: 9, lineSpacing: 2, color: WebReportTheme.slate800),
                    ),
                  ],
                ),
              ),

              pw.Spacer(),

              // Footer
              pw.Container(
                padding: const pw.EdgeInsets.only(top: 8),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(top: pw.BorderSide(color: WebReportTheme.slate100, width: 0.5)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      generatedByText,
                      style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic, color: WebReportTheme.slate400),
                    ),
                    pw.Text(
                      '$datePrefix $formattedDate',
                      style: const pw.TextStyle(fontSize: 8, color: WebReportTheme.slate400),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    final docketLabel = AppTranslations.pick(
      activeLang,
      en: 'Grievance Docket',
      mr: 'तक्रार नोंद',
      hi: 'शिकायत डॉकेट',
    );
    final fileName = 'Complaint_Docket_${complaint.id}';
    final bool useHarfBuzzHtml = activeLang == 'mr' ||
        activeLang == 'hi' ||
        WebReportTheme.containsDevanagari([
          systemTitle,
          docketTitle,
          docketSubtitle,
          statusLabel,
          categoryLabel,
          citizenName,
          staffName,
          locationText,
          titleText,
          descText,
          generatedByText,
        ]);

    Future<Uint8List> buildDocketPdfBytes() async {
      if (!useHarfBuzzHtml) {
        return pdf.save();
      }
      final esc = WebReportTheme.escapeHtml;
      final fontCss = await WebReportTheme.getHtmlFontFaceCss();
      final displayStatus = activeLang == 'en' ? statusLabel.toUpperCase() : statusLabel;
      final displayCategory = activeLang == 'en' ? categoryLabel.toUpperCase() : categoryLabel;

      final html = '''
<!DOCTYPE html>
<html lang="${esc(activeLang)}">
<head>
<meta charset="UTF-8">
<style>
  $fontCss
  @page { size: A4 portrait; margin: 12mm 14mm; }
  * {
    box-sizing: border-box;
    font-family: 'NotoSansDevanagari', 'NotoSansLatin', 'Noto Sans', sans-serif;
  }
  html, body {
    margin: 0;
    padding: 0;
    color: #1E293B;
    font-size: 11px;
    line-height: 1.45;
  }
  .page {
    min-height: 268mm;
    display: flex;
    flex-direction: column;
  }
  .docket-header {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 16px;
    padding-bottom: 12px;
    border-bottom: 2px solid #0284C7;
    margin-bottom: 16px;
  }
  .sys-title {
    font-size: 10px;
    color: #64748B;
    margin: 0 0 3px 0;
  }
  .docket-title {
    font-size: 20px;
    font-weight: 700;
    color: #0369A1;
    margin: 0 0 3px 0;
    line-height: 1.25;
  }
  .docket-subtitle {
    font-size: 10.5px;
    color: #64748B;
    margin: 0;
  }
  .ticket-col {
    text-align: right;
    flex-shrink: 0;
  }
  .ticket-badge {
    display: inline-block;
    background: #F0F9FF;
    border: 0.8px solid #0284C7;
    border-radius: 5px;
    padding: 4px 10px;
    font-size: 11px;
    font-weight: 700;
    color: #0369A1;
    margin-bottom: 5px;
  }
  .date-line {
    font-size: 9.5px;
    color: #94A3B8;
  }
  .status-banner {
    background: #F8FAFC;
    border: 1px solid #E2E8F0;
    border-radius: 6px;
    padding: 10px 14px;
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 12px;
    margin-bottom: 14px;
  }
  .status-text {
    font-size: 11px;
    font-weight: 700;
    color: #0369A1;
  }
  .category-text {
    font-size: 10.5px;
    font-weight: 700;
    color: #334155;
  }
  .section-card {
    border: 1px solid #E2E8F0;
    border-radius: 6px;
    padding: 13px 14px;
    margin-bottom: 13px;
  }
  .section-heading {
    font-size: 10px;
    font-weight: 700;
    color: #334155;
    margin: 0 0 8px 0;
    letter-spacing: 0.2px;
  }
  .info-grid {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 7px 18px;
  }
  .info-item {
    font-size: 10.5px;
    color: #1E293B;
    word-break: break-word;
  }
  .subject-title {
    font-size: 12px;
    font-weight: 700;
    color: #0F172A;
    margin: 0 0 6px 0;
    word-break: break-word;
  }
  .subject-desc {
    font-size: 10.5px;
    color: #1E293B;
    line-height: 1.55;
    white-space: pre-wrap;
    word-break: break-word;
    margin: 0;
  }
  .spacer {
    flex: 1;
  }
  .docket-footer {
    padding-top: 9px;
    border-top: 1px solid #F1F5F9;
    display: flex;
    justify-content: space-between;
    font-size: 9px;
    color: #94A3B8;
  }
  .generated-by {
    font-style: italic;
  }
</style>
</head>
<body>
  <div class="page">
    <div class="docket-header">
      <div>
        <div class="sys-title">${esc(systemTitle)}</div>
        <h1 class="docket-title">${esc(docketTitle)}</h1>
        <div class="docket-subtitle">${esc(docketSubtitle)}</div>
      </div>
      <div class="ticket-col">
        <div class="ticket-badge">${esc(ticketId)}</div>
        <div class="date-line">${esc(datePrefix)} ${esc(createdDateFormatted)}</div>
      </div>
    </div>

    <div class="status-banner">
      <div class="status-text">${esc(statusPrefix)} ${esc(displayStatus)}</div>
      <div class="category-text">${esc(categoryPrefix)} ${esc(displayCategory)}</div>
    </div>

    <div class="section-card">
      <div class="section-heading">${esc(citizenInfoHeading)}</div>
      <div class="info-grid">
        <div class="info-item"><strong>${esc(nameLabel)}</strong> ${esc(citizenName)}</div>
        <div class="info-item"><strong>${esc(mobileLabel)}</strong> ${esc(citizenMobile)}</div>
        <div class="info-item"><strong>${esc(locationLabel)}</strong> ${esc(locationText)}</div>
        <div class="info-item"><strong>${esc(assignedLabel)}</strong> ${esc(staffName)}</div>
      </div>
    </div>

    <div class="section-card">
      <div class="section-heading">${esc(subjectDescHeading)}</div>
      <div class="subject-title">${esc(titleText)}</div>
      <p class="subject-desc">${esc(descText)}</p>
    </div>

    <div class="spacer"></div>

    <div class="docket-footer">
      <span class="generated-by">${esc(generatedByText)}</span>
      <span>${esc(datePrefix)} ${esc(formattedDate)}</span>
    </div>
  </div>
</body>
</html>
''';

      final htmlPdf = await WebReportTheme.convertHtmlToPdfBytes(
        html,
        format: WebReportTheme.pageFormat,
      );
      if (htmlPdf != null) return htmlPdf;

      // Web/headless-browser fallback using Flutter's Skia/HarfBuzz TextPainter so conjuncts still join cleanly.
      return _buildHarfBuzzRasterDocketBytes(
        systemTitle: systemTitle,
        docketTitle: docketTitle,
        docketSubtitle: docketSubtitle,
        ticketId: ticketId,
        datePrefix: datePrefix,
        createdDateFormatted: createdDateFormatted,
        statusLine: '$statusPrefix $displayStatus',
        categoryLine: '$categoryPrefix $displayCategory',
        citizenInfoHeading: citizenInfoHeading,
        nameLine: '$nameLabel $citizenName',
        mobileLine: '$mobileLabel $citizenMobile',
        locationLine: '$locationLabel $locationText',
        assignedLine: '$assignedLabel $staffName',
        subjectDescHeading: subjectDescHeading,
        titleText: titleText,
        descText: descText,
        generatedByText: generatedByText,
        footerDateLine: '$datePrefix $formattedDate',
      );
    }

    if (context != null) {
      if (!context.mounted) return;
      await AppReportPreviewModal.show(
        context: context,
        title: docketLabel,
        subtitle: ticketId,
        fileName: fileName,
        onBuildPdf: buildDocketPdfBytes,
      );
    } else {
      // Pre-compute PDF bytes BEFORE Printing.layoutPdf to avoid Android PrintManager deadlock with Printing.convertHtml.
      final prebuiltBytes = await buildDocketPdfBytes();
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => prebuiltBytes,
        name: '$fileName.pdf',
      );
    }
  }

  static Future<Uint8List> _buildHarfBuzzRasterDocketBytes({
    required String systemTitle,
    required String docketTitle,
    required String docketSubtitle,
    required String ticketId,
    required String datePrefix,
    required String createdDateFormatted,
    required String statusLine,
    required String categoryLine,
    required String citizenInfoHeading,
    required String nameLine,
    required String mobileLine,
    required String locationLine,
    required String assignedLine,
    required String subjectDescHeading,
    required String titleText,
    required String descText,
    required String generatedByText,
    required String footerDateLine,
  }) async {
    final doc = pw.Document();
    final usableWidth = WebReportTheme.pageFormat.availableWidth - (WebReportTheme.marginPt * 2);
    final headerLeftMax = usableWidth * 0.64;
    final halfCardMax = (usableWidth - 36) / 2;
    final fullCardMax = usableWidth - 28;

    final images = await Future.wait([
      WebReportTheme.renderShapedText(systemTitle, fontSize: 9.5, maxWidth: headerLeftMax, color: const m.Color(0xFF64748B)),
      WebReportTheme.renderShapedText(docketTitle, fontSize: 18, maxWidth: headerLeftMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF0369A1)),
      WebReportTheme.renderShapedText(docketSubtitle, fontSize: 9.5, maxWidth: headerLeftMax, color: const m.Color(0xFF64748B)),
      WebReportTheme.renderShapedText(ticketId, fontSize: 10, maxWidth: usableWidth * 0.30, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF0369A1)),
      WebReportTheme.renderShapedText('$datePrefix $createdDateFormatted', fontSize: 8.5, maxWidth: usableWidth * 0.30, color: const m.Color(0xFF94A3B8), textAlign: m.TextAlign.right),
      WebReportTheme.renderShapedText(statusLine, fontSize: 9.5, maxWidth: halfCardMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF0369A1)),
      WebReportTheme.renderShapedText(categoryLine, fontSize: 9, maxWidth: halfCardMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF334155), textAlign: m.TextAlign.right),
      WebReportTheme.renderShapedText(citizenInfoHeading, fontSize: 9, maxWidth: fullCardMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF334155)),
      WebReportTheme.renderShapedText(nameLine, fontSize: 9, maxWidth: halfCardMax, color: const m.Color(0xFF1E293B)),
      WebReportTheme.renderShapedText(mobileLine, fontSize: 9, maxWidth: halfCardMax, color: const m.Color(0xFF1E293B)),
      WebReportTheme.renderShapedText(locationLine, fontSize: 9, maxWidth: halfCardMax, color: const m.Color(0xFF1E293B)),
      WebReportTheme.renderShapedText(assignedLine, fontSize: 9, maxWidth: halfCardMax, color: const m.Color(0xFF1E293B)),
      WebReportTheme.renderShapedText(subjectDescHeading, fontSize: 9, maxWidth: fullCardMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF334155)),
      WebReportTheme.renderShapedText(titleText, fontSize: 10.5, maxWidth: fullCardMax, fontWeight: m.FontWeight.bold, color: const m.Color(0xFF0F172A)),
      WebReportTheme.renderShapedText(descText, fontSize: 9.5, maxWidth: fullCardMax, color: const m.Color(0xFF1E293B)),
      WebReportTheme.renderShapedText(generatedByText, fontSize: 8, maxWidth: usableWidth * 0.65, color: const m.Color(0xFF94A3B8)),
      WebReportTheme.renderShapedText(footerDateLine, fontSize: 8, maxWidth: usableWidth * 0.30, color: const m.Color(0xFF94A3B8), textAlign: m.TextAlign.right),
    ]);

    pw.Widget imgBox(pw.MemoryImage img) => pw.Image(img, width: img.width! / 3.0);

    doc.addPage(
      pw.Page(
        pageFormat: WebReportTheme.pageFormat,
        margin: WebReportTheme.pageMargin,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 12),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: WebReportTheme.brand600, width: 2)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      imgBox(images[0]),
                      pw.SizedBox(height: 2),
                      imgBox(images[1]),
                      pw.SizedBox(height: 2),
                      imgBox(images[2]),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: pw.BoxDecoration(
                          color: WebReportTheme.brand50,
                          borderRadius: pw.BorderRadius.circular(4),
                          border: pw.Border.all(color: WebReportTheme.brand600, width: 0.5),
                        ),
                        child: imgBox(images[3]),
                      ),
                      pw.SizedBox(height: 3),
                      imgBox(images[4]),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: WebReportTheme.slate50,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: WebReportTheme.slate200),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [imgBox(images[5]), imgBox(images[6])],
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: WebReportTheme.slate200),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  imgBox(images[7]),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    children: [
                      pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerLeft, child: imgBox(images[8]))),
                      pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerLeft, child: imgBox(images[9]))),
                    ],
                  ),
                  pw.SizedBox(height: 4),
                  pw.Row(
                    children: [
                      pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerLeft, child: imgBox(images[10]))),
                      pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerLeft, child: imgBox(images[11]))),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: WebReportTheme.slate200),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  imgBox(images[12]),
                  pw.SizedBox(height: 6),
                  imgBox(images[13]),
                  pw.SizedBox(height: 4),
                  imgBox(images[14]),
                ],
              ),
            ),
            pw.Spacer(),
            pw.Container(
              padding: const pw.EdgeInsets.only(top: 8),
              decoration: const pw.BoxDecoration(
                border: pw.Border(top: pw.BorderSide(color: WebReportTheme.slate100, width: 0.5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [imgBox(images[15]), imgBox(images[16])],
              ),
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }
}
