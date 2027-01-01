import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/providers/tenant_provider.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/translation_service.dart';
import '../../providers/language_provider.dart';
import '../../../data/models/scheme_model.dart';
import '../../../data/models/voter_model.dart';
import '../../../data/repositories/schemes_repository.dart';
import '../../../data/repositories/voters_repository.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_pdf_button.dart';
import 'scheme_report_generator.dart';
import '../../widgets/app_dropdown.dart';

class SchemeDetailScreen extends ConsumerStatefulWidget {
  final SchemeModel scheme;
  final VoidCallback? onSchemeUpdated;

  const SchemeDetailScreen({
    super.key,
    required this.scheme,
    this.onSchemeUpdated,
  });

  @override
  ConsumerState<SchemeDetailScreen> createState() => _SchemeDetailScreenState();
}

class _SchemeDetailScreenState extends ConsumerState<SchemeDetailScreen> {
  late SchemeModel _scheme;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _scheme = widget.scheme;
  }

  String _categoryLabel(String categoryId, String lang) {
    switch (categoryId.trim().toLowerCase()) {
      case 'all':
        return AppTranslations.pick(lang, en: 'All', mr: 'सर्व', hi: 'सभी');
      case 'women':
        return AppTranslations.pick(lang, en: 'Women', mr: 'महिला', hi: 'महिला');
      case 'student':
        return AppTranslations.pick(lang, en: 'Student', mr: 'विद्यार्थी', hi: 'विद्यार्थी');
      case 'senior citizen':
        return AppTranslations.pick(lang, en: 'Senior Citizen', mr: 'ज्येष्ठ नागरिक', hi: 'वरिष्ठ नागरिक');
      case 'farmer':
        return AppTranslations.pick(lang, en: 'Farmer', mr: 'शेतकरी', hi: 'किसान');
      case 'health':
        return AppTranslations.pick(lang, en: 'Health', mr: 'आरोग्य', hi: 'स्वास्थ्य');
      case 'youth':
        return AppTranslations.pick(lang, en: 'Youth', mr: 'तरुण / युवक', hi: 'युवा');
      case 'housing':
        return AppTranslations.pick(lang, en: 'Housing', mr: 'घरकुल / आवास', hi: 'आवास');
      default:
        return categoryId;
    }
  }

  void _showApplyModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => SchemeApplicationSheet(
        scheme: _scheme,
        onApplied: () {
          final lang = ref.read(appLanguageProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Application registered successfully!',
                  mr: 'अर्ज यशस्वीरित्या नोंदवला गेला!',
                  hi: 'आवेदन सफलतापूर्वक दर्ज किया गया!',
                ),
              ),
              backgroundColor: const Color(0xFF0284C7),
            ),
          );
          if (widget.onSchemeUpdated != null) widget.onSchemeUpdated!();
        },
      ),
    );
  }

  void _showEditSchemeSheet() {
    final lang = ref.read(appLanguageProvider);
    final nameCtrl = TextEditingController(text: _scheme.name);
    final descCtrl = TextEditingController(text: _scheme.description);
    final eligCtrl = TextEditingController(text: _scheme.eligibility);
    final benCtrl = TextEditingController(text: _scheme.benefits);
    final docCtrl = TextEditingController(text: _scheme.documents);
    String selectedCat = _scheme.category;

    final initialCat = selectedCat;
    final draft = FormDraftBinding(
      draftKey: 'scheme_edit_${_scheme.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': nameCtrl,
        'desc': descCtrl,
        'elig': eligCtrl,
        'ben': benCtrl,
        'doc': docCtrl,
      },
      extraValues: () => {'category': selectedCat},
      restoreExtra: (extra) {
        if (extra['category'] is String && extra['category'].toString().isNotEmpty) {
          selectedCat = extra['category'].toString();
        }
      },
      hasExtraChanges: () => selectedCat != initialCat,
      resetExtra: () => selectedCat = initialCat,
    );
    draft.attachAndRestore();
    var modalAlive = true;

    final categories = ['All', 'Women', 'Student', 'Senior Citizen', 'Farmer', 'Health', 'Youth', 'Housing'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (stCtx, setModalState) {
            draft.onChanged = () {
              if (modalAlive && stCtx.mounted) setModalState(() {});
            };
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.88,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 20,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  AppModalHeader(
                    icon: Icons.edit_note_rounded,
                    title: AppTranslations.pick(lang, en: 'Edit Scheme Details', mr: 'योजनेचा तपशील सुधारा', hi: 'योजना विवरण संपादित करें'),
                    subtitle: AppTranslations.pick(
                      lang,
                      en: 'Update government scheme criteria and details',
                      mr: 'शासकीय योजनेचे निकष व तपशील अद्यतनित करा',
                      hi: 'सरकारी योजना के मानदंड और विवरण अपडेट करें',
                    ),
                    onClose: () => Navigator.pop(sheetCtx),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: 16,
                        bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
                      ),
                      children: [
                        DraftStatusBanner(
                          visible: draft.hasDraft,
                          lang: lang,
                          onClear: () => draft.clearDraft(),
                        ),
                        // Scheme Name & Category side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.pick(lang, en: 'Scheme Name', mr: 'योजनेचे नाव', hi: 'योजना का नाम'),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: nameCtrl,
                                    decoration: appInputDecoration(hint: AppTranslations.pick(lang, en: 'e.g. PM Awas Yojana', mr: 'उदा. प्रधानमंत्री आवास योजना', hi: 'उदा. प्रधानमंत्री आवास योजना')),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 4,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppDropdownFormField<String>(
                                    label: AppTranslations.pick(lang, en: 'Category', mr: 'वर्ग / विभाग', hi: 'श्रेणी / विभाग'),
                                    isRequired: true,
                                    value: categories.contains(selectedCat) ? selectedCat : 'All',
                                    items: categories.map((c) => DropdownMenuItem(value: c, child: Text(_categoryLabel(c, lang)))).toList(),
                                    onChanged: (val) {
                                      if (val != null) {
                                        setModalState(() => selectedCat = val);
                                        draft.notifyChanged();
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Benefits & Eligibility side-by-side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.pick(lang, en: 'Benefits & Entitlements', mr: 'आर्थिक लाभ व अनुदान', hi: 'वित्तीय लाभ और पात्रता'),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: benCtrl,
                                    maxLines: 2,
                                    decoration: appInputDecoration(
                                      hint: AppTranslations.formatDigits(
                                        AppTranslations.pick(lang, en: 'e.g. ₹2.5 Lakhs grant...', mr: 'उदा. ₹2.5 लाख अनुदान...', hi: 'उदा. ₹2.5 लाख अनुदान...'),
                                        lang,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppFieldLabel(
                                    label: AppTranslations.pick(lang, en: 'Eligibility Criteria', mr: 'पात्रता अटी', hi: 'पात्रता मानदंड'),
                                    isRequired: true,
                                  ),
                                  TextField(
                                    controller: eligCtrl,
                                    maxLines: 2,
                                    decoration: appInputDecoration(hint: AppTranslations.pick(lang, en: 'Income limit, age...', mr: 'उत्पन्न मर्यादा, वय...', hi: 'आय सीमा, आयु...')),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Documents
                        AppFieldLabel(
                          label: AppTranslations.pick(lang, en: 'Required Documents Checklist', mr: 'आवश्यक कागदपत्रे', hi: 'आवश्यक दस्तावेज़ सूची'),
                          isRequired: true,
                        ),
                        TextField(
                          controller: docCtrl,
                          maxLines: 2,
                          decoration: appInputDecoration(hint: AppTranslations.pick(lang, en: 'Aadhaar, Ration card, Income proof...', mr: 'आधार कार्ड, रेशन कार्ड, उत्पन्न दाखला...', hi: 'आधार कार्ड, राशन कार्ड, आय प्रमाणपत्र...')),
                        ),
                        const SizedBox(height: 14),

                        // Description
                        AppFieldLabel(
                          label: AppTranslations.pick(lang, en: 'Description & Objectives', mr: 'योजनेचा तपशील व उद्दिष्ट', hi: 'विवरण और उद्देश्य'),
                          isRequired: true,
                        ),
                        TextField(
                          controller: descCtrl,
                          maxLines: 2,
                          decoration: appInputDecoration(hint: AppTranslations.pick(lang, en: 'Brief objective and overview...', mr: 'योजनेची संक्षिप्त उद्दिष्टे...', hi: 'योजना का संक्षिप्त विवरण...')),
                        ),
                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: _isSaving
                                ? null
                                : () async {
                                    final ok = await validateAndShowRequiredPopup(
                                      sheetCtx,
                                      lang: lang,
                                      fields: [
                                        RequiredFieldCheck(
                                          AppTranslations.pick(lang, en: 'Scheme Name', mr: 'योजनेचे नाव', hi: 'योजना का नाम'),
                                          nameCtrl.text.trim().isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.pick(lang, en: 'Benefits & Entitlements', mr: 'आर्थिक लाभ व अनुदान', hi: 'वित्तीय लाभ और पात्रता'),
                                          benCtrl.text.trim().isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.pick(lang, en: 'Eligibility Criteria', mr: 'पात्रता अटी', hi: 'पात्रता मानदंड'),
                                          eligCtrl.text.trim().isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.pick(lang, en: 'Required Documents Checklist', mr: 'आवश्यक कागदपत्रे', hi: 'आवश्यक दस्तावेज़ सूची'),
                                          docCtrl.text.trim().isEmpty,
                                        ),
                                        RequiredFieldCheck(
                                          AppTranslations.pick(lang, en: 'Description & Objectives', mr: 'योजनेचा तपशील व उद्दिष्ट', hi: 'विवरण और उद्देश्य'),
                                          descCtrl.text.trim().isEmpty,
                                        ),
                                      ],
                                    );
                                    if (!ok) return;
                                    await draft.markSubmitted();
                                    final updated = _scheme.copyWith(
                                      name: nameCtrl.text.trim(),
                                      category: selectedCat,
                                      description: descCtrl.text.trim(),
                                      benefits: benCtrl.text.trim(),
                                      eligibility: eligCtrl.text.trim(),
                                      documents: docCtrl.text.trim(),
                                    );
                                    Navigator.pop(sheetCtx);
                                    setState(() {
                                      _scheme = updated;
                                      _isSaving = true;
                                    });
                                    await ref.read(schemesRepoProvider).updateScheme(updated);
                                    if (mounted) {
                                      setState(() => _isSaving = false);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(AppTranslations.pick(lang, en: 'Scheme updated successfully!', mr: 'योजना माहिती अद्यतनित केली!', hi: 'योजना विवरण सफलतापूर्वक अपडेट किया गया!')),
                                          backgroundColor: const Color(0xFF0284C7),
                                        ),
                                      );
                                      if (widget.onSchemeUpdated != null) widget.onSchemeUpdated!();
                                    }
                                  },
                            child: Text(
                              AppTranslations.pick(lang, en: 'Save Changes', mr: 'बदल जतन करा', hi: 'परिवर्तन सहेजें'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  void _confirmDelete() {
    final lang = ref.read(appLanguageProvider);
    final rawTitle = _scheme.localizedNameFor(lang);
    showDialog(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(AppTranslations.pick(lang, en: 'Delete Scheme?', mr: 'योजना हटवायची का?', hi: 'योजना हटाएँ?')),
        content: AppTranslatedText(
          rawTitle,
          targetLanguage: lang,
          builder: (_, translatedTitle) => Text(
            AppTranslations.pick(
              lang,
              en: 'Are you sure you want to delete "$translatedTitle"? This cannot be undone.',
              mr: 'तुम्हाला "$translatedTitle" ही योजना कायमची हटवायची आहे का? ही कृती पूर्ववत करता येणार नाही.',
              hi: 'क्या आप वाकई "$translatedTitle" को हटाना चाहते हैं? इसे पूर्ववत नहीं किया जा सकता।',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: Text(AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(dlgCtx);
              await ref.read(schemesRepoProvider).deleteScheme(_scheme.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(AppTranslations.pick(lang, en: 'Scheme deleted.', mr: 'योजना हटवली.', hi: 'योजना हटाई गई।'))),
                );
                if (widget.onSchemeUpdated != null) widget.onSchemeUpdated!();
                Navigator.pop(context);
              }
            },
            child: Text(AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएँ')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0284C7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
            tooltip: AppTranslations.pick(lang, en: 'Back', mr: 'मागे', hi: 'पीछे'),
            onPressed: () => Navigator.pop(context),
          ),
          titleSpacing: 0,
          title: Text(
            AppTranslations.pick(lang, en: 'Scheme Details', mr: 'योजनेचा तपशील', hi: 'योजना विवरण'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          actions: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: AppPdfButton.icon(
                  tooltip: AppTranslations.pick(lang, en: 'Download Report', mr: 'अहवाल डाउनलोड करा', hi: 'रिपोर्ट डाउनलोड करें'),
                  onPressed: () {
                    SchemeReportGenerator.generateAndPrintSingleSchemeFlyer(
                      scheme: _scheme,
                      isMarathi: lang == 'mr',
                      lang: lang,
                    );
                  },
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 22),
              tooltip: AppTranslations.pick(lang, en: 'Edit Scheme', mr: 'योजना संपादित करा', hi: 'योजना संपादित करें'),
              onPressed: _showEditSchemeSheet,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
              tooltip: AppTranslations.pick(lang, en: 'Delete Scheme', mr: 'योजना हटवा', hi: 'योजना हटाएँ'),
              onPressed: _confirmDelete,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Scheme Main Header Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: _scheme.bgColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _scheme.color.withValues(alpha: 0.3)),
                          ),
                          child: Icon(_scheme.icon, color: _scheme.color, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _scheme.color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: AppTranslatedText(
                                  _categoryLabel(_scheme.category, lang).toUpperCase(),
                                  targetLanguage: lang,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _scheme.color,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              AppTranslatedText(
                                _scheme.localizedNameFor(lang),
                                targetLanguage: lang,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AppTranslatedText(
                      _scheme.localizedDescriptionFor(lang),
                      targetLanguage: lang,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF475569),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Benefits & Entitlements Box
              _DetailSectionCard(
                icon: Icons.stars_rounded,
                iconColor: const Color(0xFF0284C7),
                borderColor: const Color(0xFFBAE6FD),
                bgColor: const Color(0xFFF0F9FF),
                title: AppTranslations.pick(lang, en: 'Financial Benefits & Entitlements', mr: 'योजनेचे लाभ व अनुदान', hi: 'वित्तीय लाभ और पात्रता'),
                content: _scheme.localizedBenefitsFor(lang),
              ),

              const SizedBox(height: 14),

              // Eligibility Criteria Box
              _DetailSectionCard(
                icon: Icons.verified_user_rounded,
                iconColor: const Color(0xFF0284C7),
                borderColor: const Color(0xFFBAE6FD),
                bgColor: const Color(0xFFF0F9FF),
                title: AppTranslations.pick(lang, en: 'Eligibility Criteria', mr: 'पात्रता निकष', hi: 'पात्रता मानदंड'),
                content: _scheme.localizedEligibilityFor(lang),
              ),

              const SizedBox(height: 14),

              // Documents Required Box
              _DetailSectionCard(
                icon: Icons.checklist_rounded,
                iconColor: const Color(0xFF475569),
                borderColor: const Color(0xFFCBD5E1),
                bgColor: const Color(0xFFF8FAFC),
                title: AppTranslations.pick(lang, en: 'Required Documents Checklist', mr: 'आवश्यक कागदपत्रे', hi: 'आवश्यक दस्तावेज़ सूची'),
                content: _scheme.localizedDocumentsFor(lang),
              ),

              const SizedBox(height: 16),

              // Helpdesk & Ward Office Contact
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.support_agent_rounded, color: Color(0xFF0284C7), size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Ward Office Citizen Helpdesk',
                              mr: 'नगरसेवक कार्यालय सहाय्यता कक्ष',
                              hi: 'वार्ड कार्यालय नागरिक सहायता केंद्र',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppTranslations.formatDigits(
                              AppTranslations.pick(
                                lang,
                                en: 'Ward 12 Office | Mon - Sat, 10:00 AM - 6:00 PM',
                                mr: 'प्रभाग 12 कार्यालय | सोमवार - शनिवार, स. 10 ते सायं. 6',
                                hi: 'वार्ड 12 कार्यालय | सोमवार - शनिवार, सुबह 10 से शाम 6 बजे',
                              ),
                              lang,
                            ),
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            children: [
              AppPdfButton(
                style: AppPdfButtonStyle.iconOnly,
                isCompact: false,
                tooltip: AppTranslations.getDownloadReport(lang),
                onPressed: () {
                  SchemeReportGenerator.generateAndPrintSingleSchemeFlyer(
                    scheme: _scheme,
                    isMarathi: lang == 'mr',
                    lang: lang,
                  );
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _showApplyModal,
                  icon: const Icon(Icons.assignment_ind_rounded, size: 20),
                  label: Text(
                    AppTranslations.pick(lang, en: 'Apply for Citizen', mr: 'नागरिकाचा अर्ज भरा', hi: 'नागरिक आवेदन भरें'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailSectionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color borderColor;
  final Color bgColor;
  final String title;
  final String content;

  const _DetailSectionCard({
    required this.icon,
    required this.iconColor,
    required this.borderColor,
    required this.bgColor,
    required this.title,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    // Split bullet points if text contains commas or bullet markers
    final lines = content.split(RegExp(r'[,;]|\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: iconColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (lines.length > 1)
            ...lines.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 6, right: 8),
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: iconColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: AppTranslatedText(
                        line,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF1E293B),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            AppTranslatedText(
              content,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF1E293B),
                height: 1.4,
              ),
            ),
        ],
      ),
    );
  }
}

class SchemeApplicationSheet extends ConsumerStatefulWidget {
  final SchemeModel scheme;
  final VoidCallback onApplied;

  const SchemeApplicationSheet({
    super.key,
    required this.scheme,
    required this.onApplied,
  });

  @override
  ConsumerState<SchemeApplicationSheet> createState() => _SchemeApplicationSheetState();
}

class _SchemeApplicationSheetState extends ConsumerState<SchemeApplicationSheet> {
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _benefitCtrl = TextEditingController();
  final _rejectionReasonCtrl = TextEditingController();
  final _voterSearchCtrl = TextEditingController();

  int? _selectedVoterId;
  bool _isSubmitting = false;
  bool _isSearchMode = false;
  bool _isSearching = false;
  List<VoterModel> _searchResults = [];
  int _searchSeq = 0;
  FormDraftBinding? _appDraft;

  @override
  void initState() {
    super.initState();
    _appDraft = FormDraftBinding(
      draftKey: 'scheme_apply_${widget.scheme.id}',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'name': _nameCtrl,
        'mobile': _mobileCtrl,
        'address': _addressCtrl,
        'notes': _notesCtrl,
        'benefit': _benefitCtrl,
        'rejectionReason': _rejectionReasonCtrl,
      },
      extraValues: () => {'voterId': _selectedVoterId},
      restoreExtra: (extra) {
        final v = extra['voterId'];
        if (v is int) _selectedVoterId = v;
      },
      hasExtraChanges: () => _selectedVoterId != null,
      resetExtra: () => _selectedVoterId = null,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _appDraft!.attachAndRestore();
  }

  @override
  void dispose() {
    _appDraft?.dispose();
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    _benefitCtrl.dispose();
    _rejectionReasonCtrl.dispose();
    _voterSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runVoterSearch(String rawQuery) async {
    final q = rawQuery.trim();
    final mySeq = ++_searchSeq;
    if (q.isEmpty) {
      setState(() {
        _isSearching = false;
        _searchResults = [];
      });
      return;
    }
    setState(() => _isSearching = true);
    try {
      final results = await ref.read(votersRepoProvider).searchVoters(
            query: q,
            pageSize: 10,
          );
      if (mounted && mySeq == _searchSeq) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted && mySeq == _searchSeq) {
        setState(() => _isSearching = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final rawSchemeTitle = widget.scheme.localizedNameFor(lang);
    final subtitleScheme = DynamicTranslationService.getCachedTranslation(rawSchemeTitle, lang) ??
        rawSchemeTitle;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          AppModalHeader(
            icon: Icons.person_add_alt_1_rounded,
            title: AppTranslations.pick(lang, en: 'Apply for Scheme', mr: 'योजनेसाठी अर्ज करा', hi: 'योजना के लिए आवेदन करें'),
            subtitle: subtitleScheme,
            onClose: () => Navigator.pop(context),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              children: [
                DraftStatusBanner(
                  visible: _appDraft?.hasDraft ?? false,
                  lang: lang,
                  onClear: () => _appDraft?.clearDraft(),
                ),
                // Link a Voter? toggle / Search Mode (matching SchemeApplicationModal.tsx)
                if (!_isSearchMode)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE0F2FE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.search_rounded, size: 19, color: Color(0xFF0284C7)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppTranslations.pick(lang, en: 'Link a Voter?', mr: 'मतदार जोडायचा का?', hi: 'मतदाता जोड़ें?'),
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Search and select a voter to auto-fill details',
                            mr: 'तपशील आपोआप भरण्यासाठी मतदार शोधा आणि निवडा',
                            hi: 'विवरण स्वतः भरने के लिए मतदाता खोजें और चुनें',
                          ),
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _isSearchMode = true),
                          icon: const Icon(Icons.person_search_rounded, size: 16),
                          label: Text(
                            AppTranslations.pick(lang, en: 'Search Voter List', mr: 'मतदार यादी शोधा', hi: 'मतदाता सूची खोजें'),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0284C7),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFBAE6FD)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => setState(() => _isSearchMode = false),
                              icon: const Icon(Icons.arrow_back_rounded, size: 14),
                              label: Text(
                                AppTranslations.pick(lang, en: 'Back to form', mr: 'फॉर्मवर परत जा', hi: 'फ़ॉर्म पर वापस जाएं'),
                                style: const TextStyle(fontSize: 12),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              AppTranslations.pick(lang, en: 'Search Voter', mr: 'मतदार शोधा', hi: 'मतदाता खोजें'),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _voterSearchCtrl,
                          autofocus: true,
                          onChanged: _runVoterSearch,
                          decoration: appInputDecoration(
                            hint: AppTranslations.pick(
                              lang,
                              en: 'Search by Name, Mobile or EPIC...',
                              mr: 'नाव, मोबाईल किंवा EPIC ने शोधा...',
                              hi: 'नाम, मोबाइल या EPIC से खोजें...',
                            ),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 190),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: _isSearching
                              ? const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                )
                              : _searchResults.isNotEmpty
                                  ? ListView.separated(
                                      shrinkWrap: true,
                                      itemCount: _searchResults.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (_, idx) {
                                        final v = _searchResults[idx];
                                        final vName = v.displayNameFor(lang);
                                        return ListTile(
                                          dense: true,
                                          title: Text(
                                            vName,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                          subtitle: Text(
                                            '${v.age}Y • ${v.gender}${v.epicNo.isNotEmpty ? ' • ${v.epicNo}' : ''}',
                                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                          ),
                                          trailing: const Icon(Icons.add_circle_outline_rounded, size: 18, color: Color(0xFF0284C7)),
                                          onTap: () {
                                            setState(() {
                                              _selectedVoterId = int.tryParse(v.id);
                                              _nameCtrl.text = vName;
                                              _mobileCtrl.text = v.mobile ?? '';
                                              _addressCtrl.text = v.address;
                                              _isSearchMode = false;
                                            });
                                          },
                                        );
                                      },
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Center(
                                        child: Text(
                                          _voterSearchCtrl.text.trim().isNotEmpty
                                              ? AppTranslations.pick(lang, en: 'No voters found', mr: 'कोणतेही मतदार सापडले नाहीत', hi: 'कोई मतदाता नहीं मिला')
                                              : AppTranslations.pick(lang, en: 'Type to search...', mr: 'शोधण्यासाठी टाइप करा...', hi: 'खोजने के लिए टाइप करें...'),
                                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                        ),
                                      ),
                                    ),
                        ),
                      ],
                    ),
                  ),

                // 1. Applicant Name *
                AppFieldLabel(
                  label: AppTranslations.pick(lang, en: 'Applicant Name', mr: 'अर्जदाराचे नाव', hi: 'आवेदक का नाम'),
                  isRequired: true,
                ),
                TextField(
                  controller: _nameCtrl,
                  decoration: appInputDecoration(
                    hint: AppTranslations.pick(lang, en: 'Full Name', mr: 'पूर्ण नाव', hi: 'पूरा नाम'),
                    prefixIcon: const Icon(Icons.person_outline_rounded, size: 18, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Mobile Number
                AppFieldLabel(
                  label: AppTranslations.pick(lang, en: 'Mobile Number', mr: 'मोबाईल क्रमांक', hi: 'मोबाइल नंबर'),
                ),
                TextField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: appInputDecoration(
                    hint: '+91...',
                    prefixIcon: const Icon(Icons.phone_outlined, size: 18, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Address
                AppFieldLabel(
                  label: AppTranslations.pick(lang, en: 'Address', mr: 'पत्ता', hi: 'पता'),
                ),
                TextField(
                  controller: _addressCtrl,
                  maxLines: 2,
                  decoration: appInputDecoration(
                    hint: AppTranslations.pick(lang, en: 'Current Address', mr: 'सध्याचा पत्ता', hi: 'वर्तमान पता'),
                    prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Notes / Documents Submitted
                AppFieldLabel(
                  label: AppTranslations.pick(
                    lang,
                    en: 'Notes / Documents Submitted',
                    mr: 'टिपा / सादर केलेली कागदपत्रे',
                    hi: 'टिप्पणी / जमा किए गए दस्तावेज़',
                  ),
                ),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: appInputDecoration(
                    hint: AppTranslations.pick(lang, en: 'Any additional details...', mr: 'इतर कोणताही तपशील...', hi: 'कोई अतिरिक्त विवरण...'),
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Benefit
                AppFieldLabel(
                  label: AppTranslations.pick(lang, en: 'Benefit', mr: 'लाभ', hi: 'लाभ'),
                ),
                TextField(
                  controller: _benefitCtrl,
                  maxLines: 2,
                  decoration: appInputDecoration(
                    hint: AppTranslations.pick(
                      lang,
                      en: 'Details about benefit provided...',
                      mr: 'दिलेल्या लाभाचा तपशील...',
                      hi: 'प्रदान किए गए लाभ का विवरण...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 6. Rejection Reason
                AppFieldLabel(
                  label: AppTranslations.pick(lang, en: 'Rejection Reason', mr: 'नाकारण्याचे कारण', hi: 'अस्वीकृति का कारण'),
                ),
                TextField(
                  controller: _rejectionReasonCtrl,
                  maxLines: 2,
                  decoration: appInputDecoration(
                    hint: AppTranslations.pick(
                      lang,
                      en: 'If rejected, provide reason...',
                      mr: 'नाकारल्यास कारण लिहा...',
                      hi: 'यदि अस्वीकृत हो, तो कारण लिखें...',
                    ),
                  ),
                ),

                if (_selectedVoterId != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline_rounded, size: 17, color: Color(0xFF0284C7)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Linked to Voter ID: $_selectedVoterId',
                              mr: 'मतदार क्रमांक जोडला: $_selectedVoterId',
                              hi: 'मतदाता आईडी से लिंक: $_selectedVoterId',
                            ),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedVoterId = null;
                              _nameCtrl.clear();
                              _mobileCtrl.clear();
                              _addressCtrl.clear();
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF0369A1),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            AppTranslations.pick(lang, en: 'Remove', mr: 'काढा', hi: 'हटाएं'),
                            style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),

                // Submit button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _isSubmitting
                        ? null
                        : () async {
                            final ok = await validateAndShowRequiredPopup(
                              context,
                              lang: lang,
                              fields: [
                                RequiredFieldCheck(
                                  AppTranslations.pick(lang, en: 'Applicant Name', mr: 'अर्जदाराचे नाव', hi: 'आवेदक का नाम'),
                                  _nameCtrl.text.trim().isEmpty,
                                ),
                              ],
                            );
                            if (!ok) return;

                            setState(() => _isSubmitting = true);
                            final nav = Navigator.of(context);
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final app = SchemeApplicationModel(
                                id: 0,
                                schemeId: widget.scheme.id,
                                schemeName: widget.scheme.name,
                                voterId: _selectedVoterId,
                                applicantName: _nameCtrl.text.trim(),
                                mobile: _mobileCtrl.text.trim(),
                                address: _addressCtrl.text.trim(),
                                status: 'Pending',
                                benefit: _benefitCtrl.text.trim(),
                                rejectionReason: _rejectionReasonCtrl.text.trim(),
                                notes: _notesCtrl.text.trim(),
                                createdAt: DateTime.now(),
                              );

                              await ref.read(schemesRepoProvider).createApplication(app);
                              await _appDraft?.markSubmitted();
                              if (!mounted) return;
                              nav.pop();
                              widget.onApplied();
                            } catch (e) {
                              if (!mounted) return;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Failed to submit application: $e',
                                      mr: 'अर्ज सादर करण्यात अयशस्वी: $e',
                                      hi: 'आवेदन जमा करने में विफल: $e',
                                    ),
                                  ),
                                  backgroundColor: const Color(0xFFDC2626),
                                ),
                              );
                            } finally {
                              if (mounted) {
                                setState(() => _isSubmitting = false);
                              }
                            }
                          },
                    child: _isSubmitting
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : Text(
                            AppTranslations.pick(lang, en: 'Submit Application', mr: 'अर्ज सादर करा', hi: 'आवेदन जमा करें'),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

