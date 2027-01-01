import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/models/gallery_model.dart';
import '../../../data/repositories/gallery_repository.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/form_draft_service.dart';
import '../../../core/services/realtime_sync_service.dart';
import '../../../core/services/translation_service.dart';
import '../../../core/services/ward_setup_service.dart';
import '../../providers/language_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../desktop/common/desktop_responsive.dart';
import '../../navigation/app_drawer.dart';
import '../../widgets/app_modal_sheet.dart';
import '../../widgets/app_required_fields_dialog.dart';
import '../../widgets/app_image_picker.dart';
import '../../widgets/app_pdf_button.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/app_load_more_footer.dart';
import '../../widgets/app_shimmer_card.dart';
import '../../widgets/draft_status_banner.dart';
import '../../widgets/newspaper_clipping_image.dart';
import 'gallery_detail_screen.dart';
import 'gallery_report_generator.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/app_filter_pickers.dart';

class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['gallery'];

  @override
  void onRealtimeSync() => _loadGallery(showLoading: false);
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = 'all'; // 'all' or GalleryCategory.id
  String? _filterDateState;
  String get _filterDate => _filterDateState ?? '';
  set _filterDate(String val) => _filterDateState = val;
  int _displayedLimit = 20;

  bool _isLoading = true;
  List<GalleryItemModel> _allGalleryItems = [];

  List<GalleryItemModel> get _visibleItems =>
      _filteredItems.take(_displayedLimit).toList();

  @override
  void initState() {
    super.initState();
    _loadGallery();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadGallery({bool showLoading = true}) async {
    if (showLoading) setState(() => _isLoading = true);
    final repo = ref.read(galleryRepoProvider);
    final items = await repo.getGalleryItems();
    if (mounted) {
      setState(() {
        _allGalleryItems = items;
        _isLoading = false;
        _displayedLimit = 20;
      });
    }
  }

  List<GalleryItemModel> get _filteredItems {
    final q = AppTranslations.normalizeAsciiDigits(_searchCtrl.text.trim())
        .toLowerCase();
    return _allGalleryItems.where((item) {
      final matchesSearch = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.titleMr.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          item.descriptionMr.toLowerCase().contains(q) ||
          item.location.toLowerCase().contains(q);

      final matchesCategory = _selectedCategory == 'all' ||
          item.displayCategoryId.toLowerCase() == _selectedCategory.toLowerCase() ||
          item.category.id.toLowerCase() == _selectedCategory.toLowerCase();

      final itemDateKey = item.date.toIso8601String().split('T').first;
      final matchesDate = _filterDate.isEmpty || itemDateKey == _filterDate;

      return matchesSearch && matchesCategory && matchesDate;
    }).toList();
  }

  bool get _hasActiveFilters =>
      _selectedCategory != 'all' ||
      _filterDate.isNotEmpty ||
      _searchCtrl.text.trim().isNotEmpty;

  void _clearAllFilters() {
    setState(() {
      _selectedCategory = 'all';
      _filterDate = '';
      _searchCtrl.clear();
      _displayedLimit = 20;
    });
  }

  List<(String, String)> _categoryOptions(String lang) {
    final list = <(String, String)>[
      ('all', AppTranslations.pick(lang, en: 'All Categories', mr: 'सर्व प्रकार', hi: 'सभी श्रेणियां')),
      ('Event', lang == 'mr' ? 'कार्यक्रम व सोहळे' : (lang == 'hi' ? 'कार्यक्रम व समारोह' : 'Events & Functions')),
      ('Work', lang == 'mr' ? 'विकास कामे' : (lang == 'hi' ? 'विकास कार्य' : 'Development Works')),
      ('Award', lang == 'mr' ? 'पुरस्कार' : (lang == 'hi' ? 'पुरस्कार' : 'Awards')),
      ('Campaign', lang == 'mr' ? 'मोहिमा' : (lang == 'hi' ? 'अभियान' : 'Campaigns')),
    ];
    const baseSet = {'event', 'events', 'work', 'works', 'award', 'awards', 'campaign', 'campaigns', 'all'};
    for (final custom in ref.watch(wardSetupProvider).galleryCategories) {
      final trimmed = custom.trim();
      if (trimmed.isNotEmpty && !baseSet.contains(trimmed.toLowerCase())) {
        list.add((trimmed, trimmed));
      }
    }
    return list;
  }

  int _categoryCount(String id) {
    if (id == 'all') return _allGalleryItems.length;
    return _allGalleryItems
        .where((item) =>
            item.displayCategoryId.toLowerCase() == id.toLowerCase() ||
            item.category.id.toLowerCase() == id.toLowerCase())
        .length;
  }

  List<MapEntry<String, int>> get _uniqueDateCounts {
    final counts = <String, int>{};
    for (final item in _allGalleryItems) {
      final key = item.date.toIso8601String().split('T').first;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final list = counts.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    return list;
  }

  void _openDatePicker(String lang) {
    AppDateFilterSheet.show(
      context: context,
      initialDate: _filterDate,
      dates: _uniqueDateCounts,
      lang: lang,
      onPickCalendar: () async {
        final picked = await showThemedDatePicker(
          context: context,
          initialDate: DateTime.tryParse(_filterDate) ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2030),
        );
        if (picked != null && mounted) {
          final formatted =
              '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
          setState(() {
            _filterDate = formatted;
            _displayedLimit = 20;
          });
        }
      },
      onSelect: (selected) {
        setState(() {
          _filterDate = selected ?? '';
          _displayedLimit = 20;
        });
      },
    );
  }

  void _showAddPhotoDialog() {
    final lang = ref.read(appLanguageProvider);
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now();
    String selectedCat = GalleryCategory.event.id;
    XFile? pickedImage;
    bool isSaving = false;

    final initialDateStr = selectedDate.toIso8601String().split('T')[0];
    final draft = FormDraftBinding(
      draftKey: 'gallery_photo_form',
      tenantId: ref.read(tenantProvider).tenant?.id,
      controllers: {
        'title': titleCtrl,
        'desc': descCtrl,
        'imageUrl': urlCtrl,
      },
      extraValues: () => {
        'category': selectedCat,
        'date': selectedDate.toIso8601String().split('T')[0],
      },
      restoreExtra: (data) {
        if (data['category'] is String && (data['category'] as String).isNotEmpty) {
          selectedCat = data['category'] as String;
        }
        final d = DateTime.tryParse(data['date']?.toString() ?? '');
        if (d != null) selectedDate = d;
      },
      hasExtraChanges: () =>
          selectedCat != GalleryCategory.event.id ||
          selectedDate.toIso8601String().split('T')[0] != initialDateStr ||
          pickedImage != null,
      resetExtra: () {
        selectedCat = GalleryCategory.event.id;
        selectedDate = DateTime.tryParse(initialDateStr) ?? DateTime.now();
        pickedImage = null;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    InputDecoration inputDec({String? hintText, Widget? prefixIcon, Widget? suffixIcon}) {
      return InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          draft.onChanged = () {
            if (modalAlive && ctx.mounted) setModalState(() {});
          };
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.90,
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
                // 1. FIXED HEADER
                AppModalHeader(
                  icon: Icons.add_photo_alternate_rounded,
                  title: AppTranslations.pick(
                    lang,
                    en: 'Add New Photo',
                    mr: 'नवीन फोटो जोडा',
                    hi: 'नया फ़ोटो जोड़ें',
                  ),
                  subtitle: AppTranslations.pick(
                    lang,
                    en: 'Add media files, category and event details',
                    mr: 'गॅलरीमध्ये फोटो, श्रेणी व माहिती जोडा',
                    hi: 'गैलरी में फ़ोटो, श्रेणी और विवरण जोड़ें',
                  ),
                  onClose: () => Navigator.pop(ctx),
                ),

                // 2. SCROLLABLE FORM BODY & BUTTONS
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      16,
                      20,
                      MediaQuery.of(ctx).viewInsets.bottom + 24,
                    ),
                    children: [
                      DraftStatusBanner(
                        visible: draft.hasDraft,
                        lang: lang,
                        onClear: () => draft.clearDraft(),
                      ),
                      if (draft.hasDraft) const SizedBox(height: 12),
                      // Title & Category side-by-side
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppFieldLabel(
                                  label: AppTranslations.pick(
                                    lang,
                                    en: 'Photo Title',
                                    mr: 'फोटोचे नाव / शीर्षक',
                                    hi: 'फ़ोटो का शीर्षक',
                                  ),
                                  isRequired: true,
                                ),
                                TextField(
                                  controller: titleCtrl,
                                  decoration: inputDec(
                                    hintText: AppTranslations.pick(
                                      lang,
                                      en: 'e.g. Ward Development 2024',
                                      mr: 'उदा. प्रभाग विकास पाहणी २०२४',
                                      hi: 'उदा. वार्ड विकास निरीक्षण २०२४',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppDropdownFormField<String>(
                                  label: AppTranslations.pick(
                                    lang,
                                    en: 'Category',
                                    mr: 'श्रेणी',
                                    hi: 'श्रेणी',
                                  ),
                                  value: selectedCat,
                                  isExpanded: true,
                                  items: {
                                    GalleryCategory.event.id,
                                    GalleryCategory.work.id,
                                    GalleryCategory.award.id,
                                    GalleryCategory.campaign.id,
                                    ...ref.watch(wardSetupProvider).galleryCategories.where((e) => e.trim().isNotEmpty),
                                    selectedCat,
                                  }.map((key) {
                                    GalleryCategory parsed = GalleryCategory.event;
                                    String label = key;
                                    for (final gc in GalleryCategory.values) {
                                      if (gc.id.toLowerCase() == key.toLowerCase()) {
                                        parsed = gc;
                                        label = gc.title(lang);
                                        break;
                                      }
                                    }
                                    return DropdownMenuItem(
                                      value: key,
                                      child: Row(
                                        children: [
                                          Icon(parsed.icon, size: 14, color: parsed.color),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              label,
                                              style: const TextStyle(fontSize: 12),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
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

                      // STANDARDIZED IMAGE UPLOAD
                      AppImagePickerField(
                        label: AppTranslations.pick(
                          lang,
                          en: 'Select Photo (Camera & Phone Storage)',
                          mr: 'फोटो निवडा (कॅमेरा व मोबाइल स्टोरेज)',
                          hi: 'फ़ोटो चुनें (कैमरा और फ़ोन स्टोरेज)',
                        ),
                        isRequired: true,
                        isMarathi: lang == 'mr',
                        initialFiles: pickedImage != null ? [pickedImage!] : [],
                        onFilesChanged: (files) {
                          setModalState(() {
                            pickedImage = files.isNotEmpty ? files.first : null;
                            if (pickedImage != null) {
                              urlCtrl.clear();
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 14),

                      if (pickedImage == null) ...[
                        // Optional Image URL
                        AppFieldLabel(
                          label: AppTranslations.pick(
                            lang,
                            en: 'Or Image Web URL',
                            mr: 'किंवा फोटो वेब लिंक / URL',
                            hi: 'या फ़ोटो वेब लिंक / URL',
                          ),
                          isRequired: false,
                          optionalHint: AppTranslations.pick(
                            lang,
                            en: 'Optional',
                            mr: 'ऐच्छिक',
                            hi: 'वैकल्पिक',
                          ),
                        ),
                        TextField(
                          controller: urlCtrl,
                          keyboardType: TextInputType.url,
                          decoration: inputDec(
                            hintText: 'https://...',
                            prefixIcon: const Icon(Icons.link_rounded, size: 18, color: Color(0xFF64748B)),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Date Picker
                      AppFieldLabel(
                        label: AppTranslations.pick(
                          lang,
                          en: 'Date',
                          mr: 'तारीख',
                          hi: 'दिनांक',
                        ),
                        isRequired: false,
                      ),
                      InkWell(
                        onTap: () async {
                          final picked = await showThemedDatePicker(
                            context: ctx,
                            initialDate: selectedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setModalState(() => selectedDate = picked);
                            draft.notifyChanged();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF0284C7)),
                              const SizedBox(width: 8),
                              Text(
                                AppTranslations.formatDate(
                                  selectedDate,
                                  lang,
                                  pattern: 'dd/MM/yyyy',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Description
                      AppFieldLabel(
                        label: AppTranslations.pick(
                          lang,
                          en: 'Description',
                          mr: 'तपशील / वर्णन',
                          hi: 'विवरण',
                        ),
                        isRequired: false,
                        optionalHint: AppTranslations.pick(
                          lang,
                          en: 'Optional',
                          mr: 'ऐच्छिक',
                          hi: 'वैकल्पिक',
                        ),
                      ),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: inputDec(
                          hintText: AppTranslations.pick(
                            lang,
                            en: 'Brief details about this photo or event...',
                            mr: 'फोटो किंवा कार्यक्रमाविषयी थोडक्यात माहिती...',
                            hi: 'इस फ़ोटो या कार्यक्रम के बारे में संक्षिप्त जानकारी...',
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // SCROLLABLE ACTION BUTTONS
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                side: const BorderSide(color: Color(0xFFCBD5E1)),
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Cancel',
                                  mr: 'रद्द करा',
                                  hi: 'रद्द करें',
                                ),
                                style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      final title = titleCtrl.text.trim();
                                      final typedUrl = urlCtrl.text.trim();
                                      final ok = await validateAndShowRequiredPopup(
                                        ctx,
                                        lang: lang,
                                        fields: [
                                          RequiredFieldCheck(
                                            AppTranslations.pick(lang, en: 'Title', mr: 'शीर्षक', hi: 'शीर्षक'),
                                            title.isEmpty,
                                          ),
                                          RequiredFieldCheck(
                                            AppTranslations.pick(lang, en: 'Select Photo or Image URL', mr: 'फोटो निवडा किंवा इमेज URL', hi: 'फ़ोटो चुनें या छवि URL'),
                                            pickedImage == null && typedUrl.isEmpty,
                                          ),
                                        ],
                                      );
                                      if (!ok) return;

                                      setModalState(() => isSaving = true);
                                      try {
                                        final repo = ref.read(galleryRepoProvider);
                                        final finalImageUrl = pickedImage != null
                                            ? await repo.uploadGalleryImage(pickedImage!)
                                            : typedUrl;

                                        final desc = descCtrl.text.trim();
                                        GalleryCategory parsedCat = GalleryCategory.event;
                                        for (final gc in GalleryCategory.values) {
                                          if (gc.id.toLowerCase() == selectedCat.toLowerCase()) {
                                            parsedCat = gc;
                                            break;
                                          }
                                        }
                                        final newItem = GalleryItemModel(
                                          id: '',
                                          title: title,
                                          titleMr: title,
                                          category: parsedCat,
                                          rawCategory: selectedCat,
                                          imageUrl: finalImageUrl,
                                          description: desc,
                                          descriptionMr: desc,
                                          date: selectedDate,
                                          location: '',
                                          createdAt: DateTime.now(),
                                        );

                                        await repo.addGalleryItem(newItem);
                                        await draft.markSubmitted();
                                        if (ctx.mounted) {
                                          Navigator.pop(ctx);
                                        }
                                        if (mounted) {
                                          await _loadGallery(showLoading: false);
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                AppTranslations.pick(
                                                  lang,
                                                  en: 'Photo added to gallery successfully!',
                                                  mr: 'फोटो गॅलरीमध्ये यशस्वीरित्या जोडला गेला!',
                                                  hi: 'फ़ोटो गैलरी में सफलतापूर्वक जोड़ी गई!',
                                                ),
                                              ),
                                              backgroundColor: const Color(0xFF0284C7),
                                            ),
                                          );
                                        }
                                      } catch (e) {
                                        if (ctx.mounted) setModalState(() => isSaving = false);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Failed to add photo: $e'),
                                              backgroundColor: const Color(0xFFDC2626),
                                            ),
                                          );
                                        }
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                              label: Text(
                                isSaving
                                    ? AppTranslations.pick(
                                        lang,
                                        en: 'Uploading...',
                                        mr: 'अपलोड होत आहे...',
                                        hi: 'अपलोड हो रहा है...',
                                      )
                                    : AppTranslations.pick(
                                        lang,
                                        en: 'Add to Gallery',
                                        mr: 'गॅलरीत जोडा',
                                        hi: 'गैलरी में जोड़ें',
                                      ),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }


  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final isMarathi = lang == 'mr';
    final filtered = _filteredItems;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0284C7),
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFF8FAFC),
        drawer: const NagarsevakAppDrawer(),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0284C7),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 24),
              tooltip: AppTranslations.pick(
                lang,
                en: 'Open Menu Drawer',
                mr: 'मेनू उघडा',
                hi: 'मेनू खोलें',
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                Scaffold.of(ctx).openDrawer();
              },
            ),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppTranslations.getNavTitle('gallery', lang),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                lang == 'mr'
                    ? 'अधिकृत फोटो संग्रहण, विकास कामे आणि अल्बम'
                    : (lang == 'hi'
                        ? 'आधिकारिक फोटो संग्रह, विकास कार्य और एल्बम'
                        : 'Official photo archive, development work images and press albums'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFFE0F2FE),
                ),
              ),
            ],
          ),
          actions: const [],
        ),
        body: _isLoading
            ? const AppShimmerList(count: 6)
            : Column(
                children: [
                  _buildPinnedFiltersHeader(filtered, lang),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _loadGallery,
                      color: const Color(0xFF0284C7),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildGridView(_visibleItems, lang),
                            if (filtered.isNotEmpty)
                              AppLoadMoreFooter(
                                currentCount: _visibleItems.length,
                                totalCount: filtered.length,
                                pageSize: 20,
                                onLoadMore: () =>
                                    setState(() => _displayedLimit += 20),
                                label: AppTranslations.pick(
                                  lang,
                                  en: 'photos',
                                  mr: 'छायाचित्रे',
                                  hi: 'फ़ोटो',
                                ),
                                isMarathi: isMarathi,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddPhotoDialog,
          backgroundColor: const Color(0xFF0284C7),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_photo_alternate_rounded),
          label: Text(
            lang == 'mr' ? 'फोटो जोडा' : (lang == 'hi' ? 'फोटो जोड़ें' : 'Add Photo'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildPinnedFiltersHeader(List<GalleryItemModel> filtered, String lang) {
    final catOptions = _categoryOptions(lang);
    final selectedCatLabel = catOptions
        .firstWhere(
          (e) => e.$1 == _selectedCategory,
          orElse: () => catOptions.first,
        )
        .$2;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          // Row 1: Search Input + PDF Download Icon
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: lang == 'mr'
                          ? 'गॅलरी किंवा फोटो शोधा...'
                          : (lang == 'hi' ? 'गैलरी या फोटो खोजें...' : 'Search gallery or photos...'),
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF94A3B8)),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                              onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _displayedLimit = 20;
                              }),
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF0284C7)),
                      ),
                    ),
                    onChanged: (_) => setState(() => _displayedLimit = 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppPdfButton.icon(
                tooltip: AppTranslations.getDownloadReport(lang),
                onPressed: () => GalleryReportGenerator.generateAndPrintReport(
                  items: filtered,
                  lang: lang,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Row 2: Category Dropdown + Date Picker Pill
          Row(
            children: [
              Expanded(
                child: AppDropdown<String>(
                  title: AppTranslations.pick(
                    lang,
                    en: 'Filter by Category',
                    mr: 'प्रकार निवडा',
                    hi: 'श्रेणी चुनें',
                  ),
                  value: catOptions.any((e) => e.$1 == _selectedCategory)
                      ? _selectedCategory
                      : 'all',
                  height: 38,
                  isExpanded: true,
                  backgroundColor: const Color(0xFFF8FAFC),
                  borderColor: const Color(0xFFE2E8F0),
                  prefixIcon: const Icon(
                    Icons.photo_library_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  items: catOptions.map((opt) {
                    final count = AppTranslations.formatDigits(_categoryCount(opt.$1), lang);
                    return DropdownMenuItem(
                      value: opt.$1,
                      child: Text(
                        '${opt.$2} ($count)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedCategory = val;
                        _displayedLimit = 20;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppFilterPickerButton(
                  icon: Icons.calendar_today_outlined,
                  placeholder: AppTranslations.pick(
                    lang,
                    en: 'Filter by date...',
                    mr: 'तारीख निवडा...',
                    hi: 'तारीख चुनें...',
                  ),
                  value: _filterDate.isEmpty ? null : _filterDate,
                  lang: lang,
                  onTap: () => _openDatePicker(lang),
                  onClear: () => setState(() {
                    _filterDate = '';
                    _displayedLimit = 20;
                  }),
                ),
              ),
            ],
          ),

          // Active Filter Chips Bar
          if (_hasActiveFilters) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_selectedCategory != 'all')
                    AppActiveFilterChip(
                      label: selectedCatLabel,
                      lang: lang,
                      onDelete: () => setState(() {
                        _selectedCategory = 'all';
                        _displayedLimit = 20;
                      }),
                    ),
                  if (_filterDate.isNotEmpty)
                    AppActiveFilterChip(
                      label: _filterDate,
                      prefix: '${AppTranslations.pick(lang, en: "Date", mr: "तारीख", hi: "तिथि")}: ',
                      lang: lang,
                      onDelete: () => setState(() {
                        _filterDate = '';
                        _displayedLimit = 20;
                      }),
                    ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    AppActiveFilterChip(
                      label: _searchCtrl.text.trim(),
                      prefix: '${AppTranslations.pick(lang, en: "Search", mr: "शोध", hi: "खोज")}: ',
                      lang: lang,
                      onDelete: () => setState(() {
                        _searchCtrl.clear();
                        _displayedLimit = 20;
                      }),
                    ),
                  InkWell(
                    onTap: _clearAllFilters,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Clear all',
                          mr: 'सर्व काढा',
                          hi: 'सभी हटाएं',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // VIEW MODE 1: GRID VIEW (2 COLUMNS)
  // ==========================================
  Widget _buildGridView(List<GalleryItemModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40),
        alignment: Alignment.center,
        child: Column(
          children: [
            Icon(Icons.photo_library_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              lang == 'mr'
                  ? 'कोणतीही छायाचित्रे सापडली नाहीत.'
                  : (lang == 'hi' ? 'कोई फ़ोटो नहीं मिली.' : 'No photos found.'),
              style: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 200,
          spacing: 12,
          minColumns: 2,
          maxColumns: 6,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (ctx, idx) {
            final item = items[idx];
            return _buildGridCard(item, lang);
          },
        );
      },
    );
  }

  Widget _buildGridCard(GalleryItemModel item, String lang) {
    final rawTitle =
        lang == 'mr' && item.titleMr.isNotEmpty ? item.titleMr : item.title;
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => GalleryDetailScreen(item: item)),
        );
        _loadGallery();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Stack with Badges
            Expanded(
              flex: 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildGalleryImage(
                    item.imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (ctx, error, stackTrace) {
                      return Container(
                        color: const Color(0xFFF1F5F9),
                        child: Center(
                          child: Icon(item.category.icon, size: 32, color: Colors.grey.shade400),
                        ),
                      );
                    },
                    loadingBuilder: (ctx, child, progress) {
                      if (progress == null) return child;
                      return Container(
                        color: const Color(0xFFF8FAFC),
                        child: const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
                          ),
                        ),
                      );
                    },
                  ),
                  // Category Tag Overlay
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.category.title(lang),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  // Favorite Heart
                  if (item.isFavorite)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.favorite_rounded,
                          size: 12,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Card Body (Title, Date, Views)
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppTranslatedText(
                      rawTitle,
                      targetLanguage: lang,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                        height: 1.25,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 11, color: Color(0xFF64748B)),
                        const SizedBox(width: 2),
                        Expanded(
                          child: AppTranslatedText(
                            AppTranslations.getAreaName(item.location, lang),
                            targetLanguage: lang,
                            style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            item.formattedDateFor(lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${AppTranslations.formatDigits(item.viewsCount, lang)} ${lang == 'mr' ? 'दृश्य' : (lang == 'hi' ? 'व्यूज' : 'views')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGalleryImage(
    String url, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
    Widget Function(BuildContext, Widget, ImageChunkEvent?)? loadingBuilder,
  }) {
    final placeholder = errorBuilder != null
        ? errorBuilder(context, Exception('Image unavailable'), null)
        : const SizedBox();
    return NewspaperClippingImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: fit,
      placeholder: placeholder,
    );
  }
}
