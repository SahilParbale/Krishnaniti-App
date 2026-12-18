import 'package:flutter/material.dart' show BuildContext;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../core/localization/app_translations.dart';
import '../../../data/models/work_history_model.dart';
import '../../../data/models/tenant_model.dart';
import '../../providers/language_provider.dart';
import '../../widgets/app_pdf_report_theme.dart';
import '../../widgets/app_report_preview_modal.dart';

/// Official Political Work Report (Ahwal) Generator matching Nagarsevak-Managment
/// (AhwalReportGenerator.tsx).
class AhwalReportGenerator {
  AhwalReportGenerator._();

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

  static Future<void> generateAndPrintAhwal({
    BuildContext? context,
    required List<WorkHistoryModel> selectedWorks,
    String? nagarsevakName,
    String? wardName,
    String? lang,
  }) async {
    final activeLang = (lang != null && lang.isNotEmpty) ? lang : appLanguageValueNotifier.value;
    final pdf = await WebReportTheme.createDocument(lang: activeLang);
    final now = DateTime.now();
    final nowStr = PdfTranslationHelper.formatDate(now, activeLang, pattern: 'dd MMMM yyyy');
    final totalCount = selectedWorks.length;
    final totalAmount = selectedWorks.fold<double>(0, (sum, w) => sum + (w.amount ?? 0));

    final tenant = TenantModel.activeTenantSnapshot;
    final activeTier = TenantModel.activeTierSnapshot;
    final tenantOfficeRaw = tenant?.resolvedRepresentativeName(activeLang, activeTier: activeTier);
    final tenantWardRaw = (tenant != null && (tenant.wardNumber.isNotEmpty || tenant.wardName.isNotEmpty))
        ? tenant.resolvedConstituencyLabel(activeLang, activeTier: activeTier)
        : null;

    final effectiveOfficeInput = (nagarsevakName != null && nagarsevakName.trim().isNotEmpty && nagarsevakName != 'Nagarsevak Office')
        ? nagarsevakName
        : tenantOfficeRaw;
    final effectiveWardInput = (wardName != null && wardName.trim().isNotEmpty && wardName != 'Ward No. 12 (Prabhag 12)')
        ? wardName
        : tenantWardRaw;

    final results = await Future.wait([
      PdfTranslationHelper.batchText([
        effectiveWardInput,
        for (final w in selectedWorks) ...[
          w.title,
          w.description,
          w.location,
          w.area,
          w.status,
        ],
      ], activeLang),
      PdfTranslationHelper.batchNames([
        effectiveOfficeInput,
      ], activeLang),
    ]);
    final textCache = results[0];
    final nameCache = results[1];

    final resolvedOffice = effectiveOfficeInput != null
        ? PdfTranslationHelper.resolveName(nameCache, effectiveOfficeInput, activeLang)
        : (tenant?.resolvedRepresentativeName(activeLang, activeTier: activeTier) ??
            AppTranslations.pick(
              activeLang,
              en: 'Nagarsevak Office',
              mr: 'नगरसेवक कार्यालय',
              hi: 'नगरसेवक कार्यालय',
            ));
    final resolvedWard = effectiveWardInput != null
        ? _resolveArea(textCache, effectiveWardInput, activeLang)
        : (tenant?.resolvedWardBadge(activeLang, activeTier: activeTier) ??
            AppTranslations.pick(
              activeLang,
              en: 'Ward Office',
              mr: 'प्रभाग कार्यालय',
              hi: 'वार्ड कार्यालय',
            ));

    final reportTitle = AppTranslations.pick(
      activeLang,
      en: 'Political Work Report (Ahwal)',
      mr: 'विकास कामे अहवाल (अहवाल)',
      hi: 'विकास कार्य रिपोर्ट (अहवाल)',
    );
    final reportSubtitle = AppTranslations.pick(
      activeLang,
      en: 'Development Works & Achievements Summary',
      mr: 'विकासाची कामे आणि कामगिरीचा सारांश',
      hi: 'विकास कार्य और उपलब्धियों का सारांश',
    );
    final datePrefix = AppTranslations.pick(activeLang, en: 'Date', mr: 'तारीख', hi: 'दिनांक');
    final totalWorksLabel = AppTranslations.pick(activeLang, en: 'Total Works', mr: 'एकूण कामे', hi: 'कुल कार्य');
    final totalSpentLabel = AppTranslations.pick(
      activeLang,
      en: 'TOTAL ESTIMATED AMOUNT',
      mr: 'एकूण अंदाजित रक्कम',
      hi: 'कुल अनुमानित राशि',
    );
    final locationLabel = AppTranslations.pick(activeLang, en: 'Location', mr: 'स्थान', hi: 'स्थान');
    final statusLabel = AppTranslations.pick(activeLang, en: 'Status', mr: 'स्थिती', hi: 'स्थिति');
    final sealSigLabel = AppTranslations.pick(
      activeLang,
      en: 'Office Seal & Signature',
      mr: 'कार्यालय शिक्का आणि स्वाक्षरी',
      hi: 'कार्यालय मुहर एवं हस्ताक्षर',
    );
    final emptyMsg = AppTranslations.pick(
      activeLang,
      en: 'No development works selected for Ahwal report.',
      mr: 'अहवाल रिपोर्टसाठी कोणतीही विकास कामे निवडलेली नाहीत.',
      hi: 'अहवाल रिपोर्ट के लिए कोई विकास कार्य चयनित नहीं है।',
    );

    final totalCountStr = PdfTranslationHelper.formatNumber(totalCount, activeLang);
    final totalAmountStr = PdfTranslationHelper.formatCurrency(
      NumberFormat.decimalPattern('en_IN').format(totalAmount.toInt()),
      activeLang,
    );

    final resolvedCards = selectedWorks.asMap().entries.map((entry) {
      final idxStr = PdfTranslationHelper.formatNumber(entry.key + 1, activeLang);
      final work = entry.value;
      final workTitle = PdfTranslationHelper.resolve(textCache, work.title, activeLang);
      final workDate = work.date.trim().isNotEmpty
          ? PdfTranslationHelper.parseAndFormatDateString(work.date, activeLang)
          : '-';
      final locResolved = _resolveArea(textCache, work.location, activeLang);
      final areaResolved = _resolveArea(textCache, work.area, activeLang);
      final locLine = areaResolved.isNotEmpty && locResolved.isNotEmpty && areaResolved != locResolved
          ? '$locResolved ($areaResolved)'
          : (locResolved.isNotEmpty ? locResolved : (areaResolved.isNotEmpty ? areaResolved : '-'));
      final descResolved = work.description.trim().isNotEmpty
          ? PdfTranslationHelper.resolve(textCache, work.description, activeLang)
          : '';
      final statusResolved = _resolveStatus(textCache, work.status, activeLang);
      final amountStr = work.amount != null && work.amount! > 0
          ? PdfTranslationHelper.formatCurrency(
              NumberFormat.decimalPattern('en_IN').format(work.amount!.toInt()),
              activeLang,
            )
          : null;
      return (
        idxStr: idxStr,
        title: workTitle,
        date: workDate,
        locLine: locLine,
        desc: descResolved,
        status: statusResolved,
        amount: amountStr,
      );
    }).toList();

    final useHarfBuzz = WebReportTheme.needsHarfBuzz(
      activeLang,
      [
        reportTitle,
        reportSubtitle,
        resolvedOffice,
        resolvedWard,
        ...resolvedCards.expand((c) => [c.title, c.locLine, c.desc, c.status]),
      ],
    );

    if (!useHarfBuzz) {
      pdf.addPage(
      pw.MultiPage(
        pageFormat: WebReportTheme.pageFormat,
        margin: WebReportTheme.pageMargin,
        header: (pw.Context context) {
          if (context.pageNumber > 1) {
            return WebReportTheme.buildContinuationHeader(
              context,
              title: reportTitle,
              lang: activeLang,
            );
          }
          return WebReportTheme.buildHeader(
            title: reportTitle,
            subtitle: reportSubtitle,
            metaLines: [
              '$datePrefix: $nowStr',
              '$totalWorksLabel: $totalCountStr',
            ],
            lang: activeLang,
          );
        },
        footer: (pw.Context context) => WebReportTheme.buildFooter(context, lang: activeLang),
        build: (pw.Context context) {
          return [
            // Report Summary Box (matching web AhwalReportGenerator.tsx)
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              margin: const pw.EdgeInsets.only(bottom: 16),
              decoration: pw.BoxDecoration(
                color: WebReportTheme.brand50,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: WebReportTheme.brand600, width: 0.5),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        activeLang == 'en' ? totalWorksLabel.toUpperCase() : totalWorksLabel,
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand700),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        totalCountStr,
                        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand900),
                      ),
                    ],
                  ),
                  if (totalAmount > 0)
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          totalSpentLabel,
                          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand700),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          totalAmountStr,
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0369A1)),
                        ),
                      ],
                    ),
                ],
              ),
            ),

            if (selectedWorks.isEmpty)
              pw.Container(
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.all(40),
                child: pw.Text(
                  emptyMsg,
                  style: const pw.TextStyle(fontSize: 11, color: WebReportTheme.slate500),
                ),
              )
            else
              // Works List Cards (matching web AhwalReportGenerator.tsx)
              ...selectedWorks.asMap().entries.map((entry) {
                final idxStr = PdfTranslationHelper.formatNumber(entry.key + 1, activeLang);
                final work = entry.value;
                final workTitle = PdfTranslationHelper.resolve(textCache, work.title, activeLang);
                final workDate = work.date.trim().isNotEmpty
                    ? PdfTranslationHelper.parseAndFormatDateString(work.date, activeLang)
                    : '-';
                final locResolved = _resolveArea(textCache, work.location, activeLang);
                final areaResolved = _resolveArea(textCache, work.area, activeLang);
                final locLine = areaResolved.isNotEmpty && locResolved.isNotEmpty && areaResolved != locResolved
                    ? '$locResolved ($areaResolved)'
                    : (locResolved.isNotEmpty ? locResolved : (areaResolved.isNotEmpty ? areaResolved : '-'));
                final descResolved = work.description.trim().isNotEmpty
                    ? PdfTranslationHelper.resolve(textCache, work.description, activeLang)
                    : '';
                final statusResolved = _resolveStatus(textCache, work.status, activeLang);
                final amountStr = work.amount != null && work.amount! > 0
                    ? PdfTranslationHelper.formatCurrency(
                        NumberFormat.decimalPattern('en_IN').format(work.amount!.toInt()),
                        activeLang,
                      )
                    : null;

                return pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 12),
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: WebReportTheme.slate200, width: 0.8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              '$idxStr. $workTitle',
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                                color: WebReportTheme.slate900,
                              ),
                            ),
                          ),
                          pw.SizedBox(width: 8),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: pw.BoxDecoration(
                              color: WebReportTheme.slate50,
                              borderRadius: pw.BorderRadius.circular(12),
                              border: pw.Border.all(color: WebReportTheme.slate200, width: 0.5),
                            ),
                            child: pw.Text(
                              workDate,
                              style: const pw.TextStyle(fontSize: 8, color: WebReportTheme.slate600),
                            ),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        '$locationLabel: $locLine',
                        style: const pw.TextStyle(fontSize: 8.5, color: WebReportTheme.slate700),
                      ),
                      if (descResolved.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text(
                          descResolved,
                          style: const pw.TextStyle(fontSize: 8.5, color: WebReportTheme.slate800, lineSpacing: 1.5),
                        ),
                      ],
                      pw.SizedBox(height: 8),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            '$statusLabel: $statusResolved',
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: WebReportTheme.brand700),
                          ),
                          if (amountStr != null)
                            pw.Text(
                              amountStr,
                              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0369A1)),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }),

            // Signature Block
            pw.SizedBox(height: 20),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Container(
                  width: 180,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Container(
                        height: 40,
                        decoration: const pw.BoxDecoration(
                          border: pw.Border(
                            bottom: pw.BorderSide(color: WebReportTheme.slate400, width: 0.8),
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        sealSigLabel,
                        style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: WebReportTheme.slate700),
                      ),
                      pw.Text(
                        '$resolvedOffice • $resolvedWard',
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(fontSize: 7.5, color: WebReportTheme.slate500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ];
        },
      ),
    );
    }

    Future<List<int>> buildPdfBytes() async {
      if (!useHarfBuzz) return pdf.save();
      final totalWorksHeading = activeLang == 'en' ? totalWorksLabel.toUpperCase() : totalWorksLabel;
      final cardsHtml = selectedWorks.isEmpty
          ? '<div class="box-slate" style="text-align:center;padding:30px;">${WebReportTheme.escapeHtml(emptyMsg)}</div>'
          : resolvedCards.map((c) => '''
              <div class="card">
                <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;margin-bottom:4px;">
                  <strong style="font-size:11.5px;color:#0F172A;">${WebReportTheme.escapeHtml('${c.idxStr}. ${c.title}')}</strong>
                  <span class="badge">${WebReportTheme.escapeHtml(c.date)}</span>
                </div>
                <div style="font-size:9px;color:#475569;margin-bottom:4px;">${WebReportTheme.escapeHtml('$locationLabel: ${c.locLine}')}</div>
                ${c.desc.isNotEmpty ? '<div style="font-size:9px;color:#1E293B;margin-bottom:6px;line-height:1.45;">${WebReportTheme.escapeHtml(c.desc)}</div>' : ''}
                <div style="display:flex;justify-content:space-between;align-items:center;">
                  <span style="font-size:9px;font-weight:700;color:#0369A1;">${WebReportTheme.escapeHtml('$statusLabel: ${c.status}')}</span>
                  ${c.amount != null ? '<span style="font-size:10px;font-weight:700;color:#0369A1;">${WebReportTheme.escapeHtml(c.amount!)}</span>' : ''}
                </div>
              </div>
            ''').join();

      final bodyHtml = '''
        <div class="report-header">
          <div><h1 class="report-title">${WebReportTheme.escapeHtml(reportTitle)}</h1><p class="report-subtitle">${WebReportTheme.escapeHtml(reportSubtitle)}</p></div>
          <div class="meta-col">
            <div class="meta-line">${WebReportTheme.escapeHtml('$datePrefix: $nowStr')}</div>
            <div class="meta-line">${WebReportTheme.escapeHtml('$totalWorksLabel: $totalCountStr')}</div>
          </div>
        </div>
        <div class="box-blue" style="display:flex;justify-content:space-around;padding:12px;">
          <div>
            <div style="font-size:8.5px;font-weight:700;color:#0369A1;">${WebReportTheme.escapeHtml(totalWorksHeading)}</div>
            <div style="font-size:16px;font-weight:700;color:#0C4A6E;">${WebReportTheme.escapeHtml(totalCountStr)}</div>
          </div>
          ${totalAmount > 0 ? '<div><div style="font-size:8.5px;font-weight:700;color:#0369A1;">${WebReportTheme.escapeHtml(totalSpentLabel)}</div><div style="font-size:16px;font-weight:700;color:#0369A1;">${WebReportTheme.escapeHtml(totalAmountStr)}</div></div>' : ''}
        </div>
        $cardsHtml
        <div class="sig-row">
          <div class="sig-box">
            <div style="font-weight:700;color:#334155;">${WebReportTheme.escapeHtml(sealSigLabel)}</div>
            <div style="font-size:8px;color:#64748B;">${WebReportTheme.escapeHtml('$resolvedOffice • $resolvedWard')}</div>
          </div>
        </div>
        <div class="report-footer">${WebReportTheme.escapeHtml(AppTranslations.formatDigits(AppTranslations.t('common.generated_by', lang: activeLang), activeLang))}</div>
      ''';

      return WebReportTheme.generateCustomHtmlPdfBytes(
        bodyHtml: bodyHtml,
        lang: activeLang,
        fallbackTitle: reportTitle,
        fallbackSubtitle: reportSubtitle,
        fallbackLines: resolvedCards.map((c) => '${c.idxStr}. ${c.title} (${c.status}) - ${c.locLine}').toList(),
      );
    }

    final fileName = 'Ahwal_Report_${DateFormat('yyyyMMdd').format(now)}';
    if (context != null) {
      if (!context.mounted) return;
      await AppReportPreviewModal.show(
        context: context,
        title: reportTitle,
        subtitle: reportSubtitle,
        fileName: fileName,
        onBuildPdf: () async => (await buildPdfBytes()) as dynamic,
      );
    } else {
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => (await buildPdfBytes()) as dynamic,
        name: '$fileName.pdf',
      );
    }
  }
}
