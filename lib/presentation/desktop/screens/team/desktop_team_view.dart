import '../../../../core/constants/staff_permissions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/realtime_sync_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../shell/desktop_sidebar.dart';
import '../../common/desktop_modal_dialog.dart';
import '../../common/desktop_overview_card.dart';
import '../../common/desktop_responsive.dart';
import 'package:flutter/material.dart';
import 'package:nagarsevak_mobile/core/services/form_draft_service.dart';
import 'package:nagarsevak_mobile/presentation/widgets/draft_status_banner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../data/models/team_model.dart';
import '../../../../data/repositories/team_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/tenant_provider.dart';
import '../../../screens/team/team_report_generator.dart';
import '../../../widgets/app_dropdown.dart';
import '../../../widgets/app_load_more_footer.dart';
import '../../../widgets/app_required_fields_dialog.dart';

class DesktopTeamView extends ConsumerStatefulWidget {
  const DesktopTeamView({super.key});

  @override
  ConsumerState<DesktopTeamView> createState() => _DesktopTeamViewState();
}

class _DesktopTeamViewState extends ConsumerState<DesktopTeamView>
    with RealtimeSyncMixin {
  @override
  List<String> get realtimeTables => const ['staff', 'tasks'];

  @override
  void onRealtimeSync() => _fetchTeam(showLoading: false);
  bool _loading = true;
  List<TeamMemberModel> _teamMembers = [];
  String _activeTab = 'Office'; // 'Office', 'Party', 'Cooperative'
  String _searchTerm = '';
  String _selectedArea = 'All';
  String _selectedWing = 'All';
  int _displayedLimit = 20;

  List<TeamMemberModel> get _visibleMembers =>
      _filteredMembers.take(_displayedLimit).toList();

  List<String> get _uniqueAreas {
    final areas = _teamMembers
        .map((m) => (m.area ?? '').trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...areas];
  }

  List<String> get _uniqueWings {
    final wings = <String>{
      ...TeamRepository.defaultPartyWings,
      ..._teamMembers
          .map((m) => (m.partyWing ?? '').trim())
          .where((w) => w.isNotEmpty),
    }.toList()
      ..sort();
    return ['All', ...wings];
  }

  @override
  void initState() {
    super.initState();
    _fetchTeam();
  }

  Future<void> _fetchTeam({bool showLoading = true}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final repo = ref.read(teamRepoProvider);
      final list = await repo.getTeamMembers(category: _activeTab);
      if (mounted) {
        setState(() {
          _teamMembers = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _teamMembers = [];
          _loading = false;
        });
      }
    }
  }

  List<TeamMemberModel> get _filteredMembers {
    final rawQuery = _searchTerm.trim().toLowerCase();
    final normalizedQuery = AppTranslations.normalizeAsciiDigits(rawQuery);
    return _teamMembers.where((m) {
      final matchesSearch = rawQuery.isEmpty ||
          m.name.toLowerCase().contains(normalizedQuery) ||
          (m.nameMarathi?.toLowerCase().contains(rawQuery) ?? false) ||
          AppTranslations.normalizeAsciiDigits(m.mobile).contains(normalizedQuery) ||
          m.role.toLowerCase().contains(normalizedQuery) ||
          m.roleLabel('mr').toLowerCase().contains(rawQuery) ||
          m.roleLabel('hi').toLowerCase().contains(rawQuery) ||
          AppTranslations.normalizeAsciiDigits(m.area ?? '').toLowerCase().contains(normalizedQuery) ||
          AppTranslations.getAreaName(m.area ?? '', 'mr').toLowerCase().contains(rawQuery) ||
          AppTranslations.getAreaName(m.area ?? '', 'hi').toLowerCase().contains(rawQuery);

      final matchesArea = _selectedArea == 'All' ||
          (m.area != null && m.area!.toLowerCase().contains(_selectedArea.toLowerCase()));

      final matchesWing = _selectedWing == 'All' ||
          (m.partyWing != null && m.partyWing!.toLowerCase() == _selectedWing.toLowerCase());

      return matchesSearch && matchesArea && matchesWing;
    }).toList();
  }

  void _showAddStaffModal({TeamMemberModel? item}) {
    final currentLang = ref.read(desktopLanguageProvider);
    final nameController = TextEditingController(text: item?.displayNameFor(currentLang) ?? '');
    final mobileController = TextEditingController(
      text: item != null ? AppTranslations.formatDigits(item.localMobileDigits, currentLang) : '',
    );
    final roleController = TextEditingController(text: item?.role ?? '');
    final areaController = TextEditingController(text: item?.area ?? '');
    final societyController = TextEditingController(text: item?.societyName ?? '');
    final partyWingController = TextEditingController(text: item?.partyWing ?? '');
    final padController = TextEditingController(text: item?.pad ?? '');
    final emailController = TextEditingController(text: item?.email ?? '');
    final passwordController = TextEditingController();
    bool showPassword = false;
    bool isSaving = false;
    String? formError;
    String category = item?.category ?? _activeTab;
    if (category != 'Office' && category != 'Party' && category != 'Cooperative') {
      category = 'Office';
    }
    String paksh = item?.paksh ?? '';
    bool canAssignWork = item?.canAssignWork ?? false;
    String? nameError;
    String permSearch = '';
    List<String> selectedCategories = (item?.keywords ?? const <String>[])
        .where((k) => TeamRepository.complaintCategories.any((c) => c.id == k))
        .toList();
    final keywordsController = TextEditingController(
      text: (item?.keywords ?? const <String>[])
          .where((k) => !TeamRepository.complaintCategories.any((c) => c.id == k))
          .join(', '),
    );
    final initialTenantState = ref.read(tenantProvider);
    List<String> selectedPermissions = item?.permissions != null
        ? sanitizeSelectedStaffPermissions(item!.permissions, initialTenantState)
        : sanitizeSelectedStaffPermissions(
            const ['complaints', 'letters', 'tasks', 'visitors', 'ward_problems'],
            initialTenantState,
          );

    final initialCategory = category;
    final initialPaksh = paksh;
    final initialCanAssign = canAssignWork;
    final draft = FormDraftBinding(
      draftKey: item == null ? 'team_member_form' : 'team_member_edit_${item.id}',
      tenantId: initialTenantState.tenant?.id,
      controllers: {
        'name': nameController,
        'mobile': mobileController,
        'role': roleController,
        'area': areaController,
        'society': societyController,
        'partyWing': partyWingController,
        'pad': padController,
        'email': emailController,
        'keywords': keywordsController,
      },
      extraValues: () => {
        'category': category,
        'paksh': paksh,
        'canAssignWork': canAssignWork,
      },
      restoreExtra: (extra) {
        if (extra['category'] is String && extra['category'].toString().isNotEmpty) {
          category = extra['category'].toString();
        }
        if (extra['paksh'] is String) paksh = extra['paksh'].toString();
        if (extra['canAssignWork'] is bool) canAssignWork = extra['canAssignWork'] as bool;
      },
      hasExtraChanges: () =>
          category != initialCategory ||
          paksh != initialPaksh ||
          canAssignWork != initialCanAssign,
      resetExtra: () {
        category = initialCategory;
        paksh = initialPaksh;
        canAssignWork = initialCanAssign;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final lang = dialogRef.watch(desktopLanguageProvider);
          final tenantState = dialogRef.watch(tenantProvider);
          final availablePermissions = getAvailableStaffPermissions(lang, tenantState);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              draft.onChanged = () {
                if (modalAlive && ctx.mounted) setModalState(() {});
              };
              final availableIdSet = availablePermissions.map((e) => e.id).toSet();
              final normalizedSelected = selectedPermissions.where(availableIdSet.contains).toList();
              final allPermsSelected = availablePermissions.isNotEmpty &&
                  availablePermissions.every((p) => normalizedSelected.contains(p.id));
              final filteredPermissions = permSearch.trim().isEmpty
                  ? availablePermissions
                  : availablePermissions.where((p) {
                      final q = permSearch.trim().toLowerCase();
                      return p.label.toLowerCase().contains(q) || p.id.toLowerCase().contains(q);
                    }).toList();
              return DesktopModalDialog(
                title: item == null
                    ? AppTranslations.pick(lang, en: 'Add Team Member', mr: 'टीम सदस्य जोडा', hi: 'टीम सदस्य जोड़ें')
                    : AppTranslations.pick(lang, en: 'Edit Staff Details', mr: 'कर्मचारी तपशील संपादित करा', hi: 'स्टाफ विवरण संपादित करें'),
                subtitle: AppTranslations.pick(
                  lang,
                  en: 'Office team, government liaisons, and political party workers',
                  mr: 'कार्यालयीन टीम, शासकीय समन्वयक आणि पक्ष कार्यकर्ते',
                  hi: 'कार्यालय टीम, सरकारी समन्वयक और पार्टी कार्यकर्ता',
                ),
                icon: Icons.badge_rounded,
                width: 640,
                onClose: isSaving ? null : () => Navigator.pop(ctx),
                actions: [
                  DesktopModalDialog.cancelButton(
                    ctx,
                    text: AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
                    onPressed: isSaving ? () {} : null,
                  ),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    isLoading: isSaving,
                    text: item == null
                        ? AppTranslations.pick(lang, en: 'Add Member', mr: 'सदस्य जोडा', hi: 'सदस्य जोड़ें')
                        : AppTranslations.pick(lang, en: 'Save Changes', mr: 'बदल जतन करा', hi: 'परिवर्तन सहेजें'),
                    onPressed: () async {
                      final cleanDigits = AppTranslations.normalizeAsciiDigits(mobileController.text.trim())
                          .replaceAll(RegExp(r'[^0-9]'), '');
                      final cleanEmail = emailController.text.trim();
                      final password = passwordController.text;
                      final emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
                      final validPermissions = sanitizeSelectedStaffPermissions(selectedPermissions, tenantState);

                      final checks = <RequiredFieldCheck>[
                        RequiredFieldCheck(
                          AppTranslations.pick(lang, en: 'Full Name', mr: 'पूर्ण नाव', hi: 'पूरा नाम'),
                          nameController.text.trim().isEmpty,
                        ),
                        RequiredFieldCheck(
                          AppTranslations.pick(lang, en: 'Mobile', mr: 'मोबाईल', hi: 'मोबाइल'),
                          cleanDigits.length != 10,
                          detail: AppTranslations.pick(lang, en: '10 digits required', mr: '१० अंकी आवश्यक', hi: '१० अंक आवश्यक'),
                        ),
                        if (item == null) ...[
                          RequiredFieldCheck(
                            AppTranslations.pick(lang, en: 'Email (Login ID)', mr: 'ईमेल (Login ID)', hi: 'ईमेल (Login ID)'),
                            cleanEmail.isEmpty || !emailRegex.hasMatch(cleanEmail),
                            detail: cleanEmail.isNotEmpty && !emailRegex.hasMatch(cleanEmail)
                                ? AppTranslations.pick(lang, en: 'Enter valid email', mr: 'वैध ईमेल भरा', hi: 'मान्य ईमेल भरें')
                                : null,
                          ),
                          RequiredFieldCheck(
                            AppTranslations.pick(lang, en: 'Password', mr: 'पासवर्ड', hi: 'पासवर्ड'),
                            password.isEmpty || password.length < 6,
                            detail: password.isNotEmpty && password.length < 6
                                ? AppTranslations.pick(lang, en: 'Minimum 6 characters', mr: 'किमान ६ अक्षरे', hi: 'कम से कम ६ अक्षर')
                                : null,
                          ),
                        ],
                        RequiredFieldCheck(
                          AppTranslations.pick(lang, en: 'Role / Designation', mr: 'पद / भूमिका', hi: 'पद / भूमिका'),
                          roleController.text.trim().isEmpty,
                        ),
                        if (item == null)
                          RequiredFieldCheck(
                            AppTranslations.pick(lang, en: 'Feature Permissions', mr: 'परवानग्या निवडा', hi: 'अनुमतियाँ चुनें'),
                            validPermissions.isEmpty,
                          ),
                      ];

                      final ok = await validateAndShowRequiredPopup(
                        ctx,
                        lang: lang,
                        fields: checks,
                      );
                      if (!ok) return;
                      final fullMobile = '+91$cleanDigits';

                      final manualKw = keywordsController.text
                          .split(',')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList();
                      final combinedKw = <String>{...manualKw, ...selectedCategories}.toList();

                      final newMember = TeamMemberModel(
                        id: item?.id ?? '',
                        name: nameController.text.trim(),
                        nameMarathi: nameController.text.trim(),
                        mobile: fullMobile,
                        role: roleController.text.trim(),
                        area: AppTranslations.normalizeAsciiDigits(areaController.text.trim()),
                        category: category,
                        email: emailController.text.trim().isNotEmpty ? emailController.text.trim() : null,
                        keywords: combinedKw,
                        permissions: validPermissions,
                        paksh: paksh.trim().isNotEmpty ? paksh.trim() : null,
                        partyWing: partyWingController.text.trim().isNotEmpty ? partyWingController.text.trim() : null,
                        pad: padController.text.trim().isNotEmpty ? padController.text.trim() : null,
                        societyName: societyController.text.trim().isNotEmpty ? societyController.text.trim() : null,
                        canAssignWork: canAssignWork,
                        tenantId: item?.tenantId ?? tenantState.tenant?.id,
                        joinedDate: item?.joinedDate ?? DateTime.now(),
                      );

                      setModalState(() {
                        isSaving = true;
                        formError = null;
                      });

                      try {
                        final messenger = ScaffoldMessenger.of(context);
                        final repo = ref.read(teamRepoProvider);
                        if (item == null) {
                          await repo.createStaffUser(
                            member: newMember,
                            email: emailController.text.trim(),
                            password: passwordController.text,
                          );
                        } else {
                          final updated = await repo.updateTeamMember(newMember);
                          ref.read(authStateProvider.notifier).syncMemberPermissionsIfSelf(
                                updated.id,
                                updated.permissions ?? validPermissions,
                              );
                        }
                        await draft.markSubmitted();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        _fetchTeam();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              item == null
                                  ? AppTranslations.pick(lang, en: 'New member added successfully!', mr: 'नवीन सदस्य यशस्वीरित्या जोडला गेला!', hi: 'नया सदस्य सफलतापूर्वक जोड़ा गया!')
                                  : AppTranslations.pick(lang, en: 'Member updated successfully!', mr: 'सदस्याची माहिती अद्यतनित केली!', hi: 'सदस्य की जानकारी अपडेट की गई!'),
                            ),
                            backgroundColor: const Color(0xFF0284C7),
                          ),
                        );
                      } catch (e) {
                        setModalState(() {
                          isSaving = false;
                          formError = TeamRepository.formatCreateStaffError(e);
                        });
                      }
                    },
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DraftStatusBanner(
                      visible: draft.hasDraft,
                      lang: lang,
                      onClear: () => draft.clearDraft(),
                    ),
                    if (formError != null) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                formError!,
                                style: const TextStyle(fontSize: 12.5, color: Color(0xFFB91C1C), fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Category & Political Party (Paksh) - Row 1 matching Web StaffList.tsx
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Category *', mr: 'श्रेणी *', hi: 'श्रेणी *'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              AppDropdown<String>(
                                value: category,
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: AppColors.slate200,
                                items: [
                                  DropdownMenuItem(
                                    value: 'Office',
                                    child: Text(
                                      AppTranslations.pick(lang, en: 'Office Team', mr: 'कार्यालयीन टीम', hi: 'कार्यालय टीम'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Party',
                                    child: Text(
                                      AppTranslations.pick(lang, en: 'Party Workers', mr: 'पक्ष कार्यकर्ते', hi: 'पार्टी कार्यकर्ता'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Cooperative',
                                    child: Text(
                                      AppTranslations.pick(lang, en: 'Govt & Cooperative', mr: 'शासकीय व सहकार', hi: 'सरकारी और सहकार'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => category = val);
                                    draft.notifyChanged();
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Political Party (Paksh) (Optional)',
                                  mr: 'राजकीय पक्ष (पक्ष) (ऐच्छिक)',
                                  hi: 'राजनीतिक दल (पक्ष) (वैकल्पिक)',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              AppDropdown<String>(
                                value: TeamRepository.politicalParties.any((p) => p.val == paksh) || paksh.isEmpty ? paksh : '',
                                height: 44,
                                backgroundColor: const Color(0xFFF8FAFC),
                                borderColor: AppColors.slate200,
                                items: [
                                  DropdownMenuItem(
                                    value: '',
                                    child: Text(
                                      AppTranslations.pick(lang, en: 'Select Party', mr: 'पक्ष निवडा', hi: 'पार्टी चुनें'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ...TeamRepository.politicalParties.map((p) => DropdownMenuItem(
                                        value: p.val,
                                        child: Text(
                                          AppTranslations.pick(lang, en: p.en, mr: p.mr, hi: p.hi),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      )),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => paksh = val);
                                    draft.notifyChanged();
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Name & Mobile
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Full Name *', mr: 'पूर्ण नाव *', hi: 'पूरा नाम *'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: nameController,
                                onChanged: (_) {
                                  if (nameError != null || formError != null) {
                                    setModalState(() {
                                      nameError = null;
                                      formError = null;
                                    });
                                  }
                                },
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'e.g. Sagar R. Shinde',
                                    mr: 'उदा. सागर रा. शिंदे',
                                    hi: 'उदा. सागर रा. शिंदे',
                                  ),
                                  errorText: nameError,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Mobile *', mr: 'मोबाईल *', hi: 'मोबाइल *'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: mobileController,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                onChanged: (_) {
                                  if (formError != null) setModalState(() => formError = null);
                                },
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.formatDigits('9876543210', lang),
                                ).copyWith(
                                  counterText: '',
                                  prefixText: AppTranslations.formatDigits('+91 ', lang),
                                  prefixStyle: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Email & Password for New Users (matching web StaffList.tsx)
                    if (item == null) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Email (Login ID) *', mr: 'ईमेल (Login ID) *', hi: 'ईमेल (Login ID) *'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  onChanged: (_) {
                                    if (formError != null) setModalState(() => formError = null);
                                  },
                                  decoration: desktopInputDecoration(hintText: 'staff@example.com'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppTranslations.pick(lang, en: 'Password *', mr: 'पासवर्ड *', hi: 'पासवर्ड *'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: passwordController,
                                  obscureText: !showPassword,
                                  onChanged: (_) {
                                    if (formError != null) setModalState(() => formError = null);
                                  },
                                  decoration: desktopInputDecoration(
                                    hintText: '••••••••',
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                        size: 18,
                                        color: const Color(0xFF64748B),
                                      ),
                                      onPressed: () => setModalState(() => showPassword = !showPassword),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Role / Designation with quick suggestions (matching Web datalist id="roles")
                    Text(
                      AppTranslations.pick(lang, en: 'Role / Designation *', mr: 'पद / भूमिका *', hi: 'पद / भूमिका *'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: roleController,
                      onChanged: (_) {
                        if (formError != null) setModalState(() => formError = null);
                      },
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'e.g. Office Admin, Ward President, Karyakarta',
                          mr: 'उदा. कार्यालय प्रशासक, प्रभाग अध्यक्ष, कार्यकर्ता',
                          hi: 'उदा. कार्यालय प्रशासक, वार्ड अध्यक्ष, कार्यकर्ता',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: TeamRepository.roleSuggestions.map((r) {
                        return ActionChip(
                          label: Text(
                            AppTranslations.pick(lang, en: r.en, mr: r.mr, hi: r.hi),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          backgroundColor: const Color(0xFFF1F5F9),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          onPressed: () => setModalState(() {
                            roleController.text = r.val;
                            formError = null;
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Area & Society Name (matching Web StaffList.tsx)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(lang, en: 'Assigned Area', mr: 'नेमलेला परिसर', hi: 'निर्धारित क्षेत्र'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: areaController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'e.g. Shaniwar Peth, Ward 12',
                                    mr: 'उदा. शनिवार पेठ, प्रभाग १२',
                                    hi: 'उदा. शनिवार पेठ, वार्ड १२',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Society Name (Optional)',
                                  mr: 'सोसायटीचे नाव (ऐच्छिक)',
                                  hi: 'सोसायटी का नाम (वैकल्पिक)',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: societyController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'e.g. Royal Heights',
                                    mr: 'उदा. रॉयल हाईट्स',
                                    hi: 'उदा. रॉयल हाइट्स',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Party Wing (Paksh Wing) & Designation/Post (Pad) matching Web StaffList.tsx
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Party Wing (Paksh Wing) (Optional)',
                                  mr: 'पक्ष आघाडी / सेल (ऐच्छिक)',
                                  hi: 'पार्टी प्रकोष्ठ / सेल (वैकल्पिक)',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: partyWingController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'Select or type party wing',
                                    mr: 'पक्ष आघाडी निवडा किंवा टाईप करा',
                                    hi: 'पार्टी प्रकोष्ठ चुनें या लिखें',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 5,
                                runSpacing: 5,
                                children: TeamRepository.partyWingsOptions.take(6).map((w) {
                                  return ActionChip(
                                    label: Text(
                                      AppTranslations.pick(lang, en: w.en, mr: w.mr, hi: w.hi),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0xFFF8FAFC),
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    onPressed: () => setModalState(() => partyWingController.text = w.val),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Designation / Post (Pad) (Optional)',
                                  mr: 'पद (पक्ष आघाडीतील पद) (ऐच्छिक)',
                                  hi: 'पद (पार्टी प्रकोष्ठ पद) (वैकल्पिक)',
                                ),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: padController,
                                decoration: desktopInputDecoration(
                                  hintText: AppTranslations.pick(
                                    lang,
                                    en: 'e.g. President, Secretary',
                                    mr: 'उदा. अध्यक्ष, सचिव',
                                    hi: 'उदा. अध्यक्ष, सचिव',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 5,
                                runSpacing: 5,
                                children: TeamRepository.partyPostSuggestions.map((p) {
                                  final localizedPost = AppTranslations.pick(lang, en: p.en, mr: p.mr, hi: p.hi);
                                  return ActionChip(
                                    label: Text(localizedPost, style: const TextStyle(fontSize: 11)),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0xFFF8FAFC),
                                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                                    onPressed: () => setModalState(() => padController.text = localizedPost),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Keywords (Optional) matching Web StaffList.tsx
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Keywords (Optional)',
                        mr: 'ऑटो कीवर्ड्स (ऐच्छिक)',
                        hi: 'ऑटो कीवर्ड (वैकल्पिक)',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: keywordsController,
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'e.g. water, drainage, light (comma separated)',
                          mr: 'उदा. पाणी, गटार, वीज (स्वल्पविरामाने वेगळे करा)',
                          hi: 'उदा. पानी, नाली, बिजली (अल्पविराम से अलग करें)',
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Keywords used to auto-assign incoming citizen complaints',
                        mr: 'तक्रारींचे स्वयंचलित वाटप करण्यासाठी कीवर्ड्स',
                        hi: 'नागरिक शिकायतों को स्वतः आवंटित करने के लिए कीवर्ड',
                      ),
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 16),

                    // Complaint Categories (Auto-Assign) matching Web StaffList.tsx
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Complaint Categories (Auto-Assign)',
                        mr: 'तक्रार श्रेणी (स्वयंचलित वाटप)',
                        hi: 'शिकायत श्रेणियां (स्वतः आवंटन)',
                      ),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF).withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE0F2FE)),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: TeamRepository.complaintCategories.map((cat) {
                          final isChecked = selectedCategories.contains(cat.id);
                          return FilterChip(
                            label: Text(
                              cat.label,
                              style: TextStyle(
                                fontSize: 12,
                                color: isChecked ? const Color(0xFF075985) : const Color(0xFF334155),
                                fontWeight: isChecked ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                            selected: isChecked,
                            selectedColor: const Color(0xFFBAE6FD),
                            checkmarkColor: const Color(0xFF075985),
                            backgroundColor: Colors.white,
                            side: BorderSide(color: isChecked ? const Color(0xFF38BDF8) : const Color(0xFFE2E8F0)),
                            onSelected: (selected) {
                              setModalState(() {
                                if (selected) {
                                  if (!selectedCategories.contains(cat.id)) {
                                    selectedCategories.add(cat.id);
                                  }
                                } else {
                                  selectedCategories.remove(cat.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Permissions (Access Control / Features) matching web StaffList.tsx
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Permissions (Access Control)',
                              mr: 'परवानग्या व अधिकार (Access Control)',
                              hi: 'अनुमतियाँ और अधिकार (Access Control)',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          children: [
                            Text(
                              '${normalizedSelected.length}/${availablePermissions.length}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0369A1)),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                setModalState(() {
                                  if (allPermsSelected) {
                                    selectedPermissions.clear();
                                  } else {
                                    selectedPermissions = availablePermissions.map((p) => p.id).toList();
                                  }
                                });
                              },
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                allPermsSelected
                                    ? AppTranslations.pick(lang, en: 'Clear All', mr: 'सर्व काढा', hi: 'सभी हटाएं')
                                    : AppTranslations.pick(lang, en: 'Select All', mr: 'सर्व निवडा', hi: 'सभी चुनें'),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (val) => setModalState(() => permSearch = val),
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Filter features...',
                          mr: 'वैशिष्ट्ये शोधा...',
                          hi: 'सुविधाएं खोजें...',
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 17, color: Color(0xFF94A3B8)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 220),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: filteredPermissions.map((perm) {
                            final permId = perm.id;
                            final isChecked = normalizedSelected.contains(permId);
                            return InkWell(
                              onTap: () {
                                setModalState(() {
                                  if (isChecked) {
                                    selectedPermissions.remove(permId);
                                  } else {
                                    selectedPermissions.add(permId);
                                  }
                                });
                                draft.notifyChanged();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 252,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: isChecked ? const Color(0xFFF0F9FF) : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isChecked ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isChecked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                      size: 18,
                                      color: isChecked ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        perm.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: isChecked ? FontWeight.w600 : FontWeight.w500,
                                          color: isChecked ? const Color(0xFF0369A1) : const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Management Access: Assign Work to Other Staff (matching web StaffList.tsx)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: InkWell(
                        onTap: () {
                          setModalState(() => canAssignWork = !canAssignWork);
                          draft.notifyChanged();
                        },
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: canAssignWork,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                setModalState(() => canAssignWork = val ?? false);
                                draft.notifyChanged();
                              },
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppTranslations.pick(lang, en: 'Assign Work to Other Staff', mr: 'इतर कर्मचाऱ्यांना काम सोपवण्याची परवानगी द्या', hi: 'अन्य कर्मचारियों को कार्य सौंपने की अनुमति दें'),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Allow this user to delegate tasks and citizen complaints to other staff members.',
                                      mr: 'या युझरला इतर कर्मचाऱ्यांना तक्रारी व कार्ये वाटप करण्याचे अधिकार मिळतील.',
                                      hi: 'इस उपयोगकर्ता को अन्य कर्मचारियों को शिकायतें और कार्य आवंटित करने की अनुमति मिलेगी।',
                                    ),
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  void _showDeleteConfirm(TeamMemberModel item) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final lang = dialogRef.watch(desktopLanguageProvider);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(AppTranslations.pick(lang, en: 'Delete Staff', mr: 'कर्मचारी हटवा', hi: 'स्टाफ हटाएं')),
            content: AppTranslatedText(
              item.displayNameFor(lang),
              isName: true,
              targetLanguage: lang,
              builder: (_, translatedName) => Text(
                AppTranslations.pick(
                  lang,
                  en: 'Are you sure you want to delete "$translatedName"?',
                  mr: 'तुम्हाला खात्री आहे की तुम्ही "$translatedName" यांना हटवू इच्छिता?',
                  hi: 'क्या आप वाकई "$translatedName" को हटाना चाहते हैं?',
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें')),
              ),
              ElevatedButton(
                onPressed: () async {
                  final repo = ref.read(teamRepoProvider);
                  await repo.deleteTeamMember(item.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _fetchTeam();
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                child: Text(
                  AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(desktopLanguageProvider);
    final filtered = _filteredMembers;
    final visible = _visibleMembers;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          _buildHeader(filtered.length, lang),
          const SizedBox(height: 20),

          DesktopOverviewCard(
            title: AppTranslations.pick(
              lang,
              en: 'Team Overview',
              mr: 'टीम आढावा',
              hi: 'टीम अवलोकन',
            ),
            count: filtered.length,
            lang: lang,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Tab Bar
                _buildTabBar(lang),
                const SizedBox(height: 16),

                // Search Row
                _buildSearchRow(lang),
                const SizedBox(height: 24),

                // Grid
                if (_loading)
                  _buildLoadingGrid()
                else
                  _buildCardGrid(visible, lang),

                // Load More Footer
                if (!_loading && filtered.isNotEmpty)
                  AppLoadMoreFooter(
                    currentCount: visible.length,
                    totalCount: filtered.length,
                    pageSize: 20,
                    onLoadMore: () {
                      setState(() => _displayedLimit += 20);
                    },
                    label: 'members',
                    isMarathi: lang == 'mr',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int count, String lang) {
    final formattedCount = AppTranslations.formatDigits(count, lang);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.supervised_user_circle_outlined, size: 26, color: Color(0xFF0369A1)),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppTranslations.pick(lang, en: 'My Team', mr: 'माझी टीम', hi: 'मेरी टीम'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: -0.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Total: $formattedCount',
                        mr: 'एकूण: $formattedCount',
                        hi: 'कुल: $formattedCount',
                      ),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Office team, government liaisons, and political party workers',
                  mr: 'कार्यालयीन टीम, शासकीय समन्वयक आणि पक्ष कार्यकर्ते',
                  hi: 'कार्यालय टीम, सरकारी समन्वयक और पार्टी कार्यकर्ता',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),

        // Actions Row matching StaffList.tsx
        Row(
          children: [
            // Download Report
            OutlinedButton.icon(
              onPressed: () {
                TeamReportGenerator.generateAndPrintReport(
                  context: context,
                  staffList: _filteredMembers,
                  activeCategory: _activeTab,
                  lang: lang,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 16, color: Color(0xFF0284C7)),
              label: Text(
                AppTranslations.getDownloadReport(lang),
                style: const TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600, fontSize: 14),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xFFF0F9FF),
                side: const BorderSide(color: Color(0xFFBAE6FD)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 8),

            // Add Member
            ElevatedButton(
              onPressed: () => _showAddStaffModal(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 16, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    AppTranslations.pick(lang, en: 'Add Staff', mr: 'कर्मचारी जोडा', hi: 'स्टाफ जोड़ें'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTabBar(String lang) {
    final tabs = [
      {
        'key': 'Office',
        'label': AppTranslations.pick(lang, en: 'Office Team', mr: 'कार्यालयीन टीम', hi: 'कार्यालय टीम'),
        'icon': Icons.apartment_rounded,
      },
      {
        'key': 'Party',
        'label': AppTranslations.pick(lang, en: 'Party Workers', mr: 'पक्ष कार्यकर्ते', hi: 'पार्टी कार्यकर्ता'),
        'icon': Icons.flag_outlined,
      },
    ];

    return Row(
      children: tabs.map((t) {
        final key = t['key'] as String;
        final label = t['label'] as String;
        final icon = t['icon'] as IconData;
        final isSelected = _activeTab == key;

        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: InkWell(
            onTap: () {
              setState(() {
                _activeTab = key;
                _displayedLimit = 20;
              });
              _fetchTeam();
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF0284C7) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: isSelected ? Colors.white : const Color(0xFF64748B)),
                  const SizedBox(width: 8),
                  Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : const Color(0xFF475569))),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSearchRow(String lang) {
    return Row(
      children: [
        // Name / Mobile Search (Col 6)
        Expanded(
          flex: 6,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: TextField(
              onChanged: (val) => setState(() {
                _searchTerm = val;
                _displayedLimit = 20;
              }),
              decoration: InputDecoration(
                hintText: AppTranslations.pick(
                  lang,
                  en: 'Search staff by name, role, mobile...',
                  mr: 'नाव, पद, मोबाईलद्वारे कर्मचारी शोधा...',
                  hi: 'नाम, पद, मोबाइल से स्टाफ खोजें...',
                ),
                hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),

        // Area Filter (Col 3)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _selectedArea,
            height: 44,
            prefixIcon: const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: _uniqueAreas.map((area) {
              if (area == 'All') {
                return DropdownMenuItem(
                  value: area,
                  child: Padding(
                    padding: EdgeInsets.zero,
                    child: Text(
                      AppTranslations.getAllAreas(lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                );
              }
              final areaLabel = AppTranslations.getAreaName(area, lang);
              return DropdownMenuItem(
                value: area,
                child: areaLabel != area
                    ? Padding(
                        padding: EdgeInsets.zero,
                        child: Text(areaLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )
                    : Text(area, overflow: TextOverflow.ellipsis),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedArea = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
        ),
        const SizedBox(width: 14),

        // Wing Filter (Col 3)
        Expanded(
          flex: 3,
          child: AppDropdown<String>(
            value: _selectedWing,
            height: 44,
            prefixIcon: const Icon(Icons.flag_outlined, size: 18, color: Color(0xFF94A3B8)),
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFE2E8F0),
            items: [
              DropdownMenuItem(
                value: 'All',
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'All Wings / Cells',
                      mr: 'सर्व आघाड्या / सेल',
                      hi: 'सभी प्रकोष्ठ / सेल',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              ..._uniqueWings.where((w) => w != 'All').map((wing) {
                return DropdownMenuItem(value: wing, child: Text(wing, overflow: TextOverflow.ellipsis));
              }),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedWing = val;
                  _displayedLimit = 20;
                });
              }
            },
          ),
        ),
      ],
    );
  }

  static const Set<String> _knownRoleKeys = {
    'office admin',
    'supervisor',
    'staff',
    'executive',
    'driver',
    'peon',
    'helper',
    'sanitation worker',
    'karyakarta',
    'it cell head',
    'pro',
  };

  static const Set<String> _knownCategoryKeys = {
    'office',
    'party',
    'cooperative',
  };

  Widget _buildCardGrid(List<TeamMemberModel> items, String lang) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.badge_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 12),
            Text(
              AppTranslations.pick(
                lang,
                en: 'No staff members found',
                mr: 'कोणतेही कर्मचारी आढळले नाहीत',
                hi: 'कोई स्टाफ सदस्य नहीं मिला',
              ),
              style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 285,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );
        final cardWidth = (constraints.maxWidth - (crossAxisCount - 1) * 20) / crossAxisCount;

        return Wrap(
          spacing: 20,
          runSpacing: 20,
          children: items.map((item) {
            final memberName = item.displayNameFor(lang);
            final isKnownRole = _knownRoleKeys.contains(item.role.trim().toLowerCase());
            final isKnownCategory = _knownCategoryKeys.contains(item.category.trim().toLowerCase());
            final rawArea = (item.area ?? '').trim();
            final hasArea = rawArea.isNotEmpty;
            final mappedArea = hasArea ? AppTranslations.getAreaName(rawArea, lang) : '';

            return SizedBox(
              width: cardWidth,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 1))],
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: const Color(0xFFF0F9FF),
                          child: AppTranslatedText(
                            memberName,
                            isName: true,
                            targetLanguage: lang,
                            builder: (_, translatedName) {
                              final initial = translatedName.trim().isNotEmpty
                                  ? translatedName.trim()[0].toUpperCase()
                                  : AppTranslations.pick(lang, en: 'U', mr: 'स', hi: 'स');
                              return Text(
                                initial,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppTranslatedText(
                                memberName,
                                isName: true,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(height: 2),
                              if (isKnownRole)
                                Text(
                                  item.roleLabel(lang),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF0284C7)),
                                )
                              else
                                AppTranslatedText(
                                  item.role,
                                  targetLanguage: lang,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF0284C7)),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Optional party badges matching Web StaffList.tsx
                    if ((item.paksh != null && item.paksh!.trim().isNotEmpty) ||
                        (item.partyWing != null && item.partyWing!.trim().isNotEmpty) ||
                        (item.pad != null && item.pad!.trim().isNotEmpty)) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (item.paksh != null && item.paksh!.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F9FF),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: const Color(0xFFBAE6FD)),
                              ),
                              child: Text(
                                item.paksh!.trim(),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF075985)),
                              ),
                            ),
                          if (item.partyWing != null && item.partyWing!.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                item.pad != null && item.pad!.trim().isNotEmpty
                                    ? '${item.partyWing!.trim()} - ${item.pad!.trim()}'
                                    : item.partyWing!.trim(),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                              ),
                            )
                          else if (item.pad != null && item.pad!.trim().isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                item.pad!.trim(),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),

                    // Phone
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 6),
                        Text(
                          AppTranslations.formatDigits(item.displayMobile, lang),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                        ),
                      ],
                    ),
                    if (hasArea || (item.societyName != null && item.societyName!.trim().isNotEmpty)) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: hasArea
                                ? (mappedArea != rawArea
                                    ? Text(
                                        item.societyName != null && item.societyName!.trim().isNotEmpty
                                            ? '$mappedArea (${item.societyName!.trim()})'
                                            : mappedArea,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                      )
                                    : AppTranslatedText(
                                        item.societyName != null && item.societyName!.trim().isNotEmpty
                                            ? '$rawArea (${item.societyName!.trim()})'
                                            : rawArea,
                                        targetLanguage: lang,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                      ))
                                : AppTranslatedText(
                                    item.societyName!.trim(),
                                    targetLanguage: lang,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                          ),
                        ],
                      ),
                    ],
                    if (item.keywords.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: item.keywords.take(4).map((kw) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Text(
                              kw,
                              style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569)),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 10),

                    // Feature Access Control Summary Pill (click to grant/remove permissions)
                    Builder(
                      builder: (context) {
                        final permCount = (item.permissions ?? const <String>[]).length;
                        return InkWell(
                          onTap: () => _showManageAccessDialog(item),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: permCount > 0 ? const Color(0xFFF0F9FF) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: permCount > 0 ? const Color(0xFFBAE6FD) : const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.admin_panel_settings_outlined,
                                  size: 14,
                                  color: permCount > 0 ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    permCount > 0
                                        ? AppTranslations.formatDigits(
                                            AppTranslations.pick(
                                              lang,
                                              en: '$permCount Access Feature(s)',
                                              mr: '$permCount विभाग अधिकार',
                                              hi: '$permCount सुविधा अनुमति',
                                            ),
                                            lang,
                                          )
                                        : AppTranslations.pick(
                                            lang,
                                            en: 'No Features Assigned',
                                            mr: 'अधिकार नाहीत',
                                            hi: 'कोई अधिकार नहीं',
                                          ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: permCount > 0 ? const Color(0xFF0369A1) : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // Bottom Actions
                    Container(
                      padding: const EdgeInsets.only(top: 8),
                      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (isKnownCategory)
                            Text(
                              item.categoryLabel(lang),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                            )
                          else
                            AppTranslatedText(
                              item.category,
                              targetLanguage: lang,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                            ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.admin_panel_settings_outlined, size: 16, color: Color(0xFF0284C7)),
                                tooltip: AppTranslations.pick(
                                  lang,
                                  en: 'Manage Feature Access',
                                  mr: 'अधिकार व वैशिष्ट्ये बदला',
                                  hi: 'एक्सेस अनुमतियाँ संपादित करें',
                                ),
                                onPressed: () => _showManageAccessDialog(item),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                tooltip: AppTranslations.pick(lang, en: 'Edit', mr: 'संपादित करा', hi: 'संपादित करें'),
                                onPressed: () => _showAddStaffModal(item: item),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
                                tooltip: AppTranslations.pick(lang, en: 'Delete', mr: 'हटवा', hi: 'हटाएं'),
                                onPressed: () => _showDeleteConfirm(item),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  void _showManageAccessDialog(TeamMemberModel item) {
    final initialTenantState = ref.read(tenantProvider);
    List<String> selectedPermissions = sanitizeSelectedStaffPermissions(
      item.permissions ?? const <String>[],
      initialTenantState,
    );
    bool canAssignWork = item.canAssignWork;
    bool isSaving = false;
    String permSearch = '';
    String? formError;

    final initialPerms = List<String>.from(selectedPermissions);
    final initialCanAssign = item.canAssignWork;
    final draft = FormDraftBinding(
      draftKey: 'team_access_${item.id}',
      tenantId: item.tenantId ?? initialTenantState.tenant?.id,
      controllers: const {},
      extraValues: () => {
        'permissions': List<String>.from(selectedPermissions),
        'canAssignWork': canAssignWork,
      },
      restoreExtra: (data) {
        if (data['permissions'] is List) {
          selectedPermissions = (data['permissions'] as List).map((e) => e.toString()).toList();
        }
        if (data['canAssignWork'] is bool) {
          canAssignWork = data['canAssignWork'] as bool;
        }
      },
      hasExtraChanges: () =>
          canAssignWork != initialCanAssign ||
          selectedPermissions.length != initialPerms.length ||
          !selectedPermissions.toSet().containsAll(initialPerms),
      resetExtra: () {
        selectedPermissions = List<String>.from(initialPerms);
        canAssignWork = initialCanAssign;
      },
    );
    draft.attachAndRestore();
    var modalAlive = true;

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Consumer(
        builder: (ctx, dialogRef, _) {
          final lang = dialogRef.watch(desktopLanguageProvider);
          final tenantState = dialogRef.watch(tenantProvider);
          final availablePermissions = getAvailableStaffPermissions(lang, tenantState);
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              draft.onChanged = () {
                if (modalAlive && ctx.mounted) setModalState(() {});
              };
              final availableIdSet = availablePermissions.map((e) => e.id).toSet();
              final normalizedSelected = selectedPermissions.where(availableIdSet.contains).toList();
              final allSelected = availablePermissions.isNotEmpty &&
                  availablePermissions.every((p) => normalizedSelected.contains(p.id));
              final filteredPermissions = permSearch.trim().isEmpty
                  ? availablePermissions
                  : availablePermissions.where((p) {
                      final q = permSearch.trim().toLowerCase();
                      return p.label.toLowerCase().contains(q) || p.id.toLowerCase().contains(q);
                    }).toList();

              return DesktopModalDialog(
                title: AppTranslations.pick(
                  lang,
                  en: 'Manage Access Control',
                  mr: 'अधिकार व प्रवेश नियंत्रण',
                  hi: 'एक्सेस कंट्रोल प्रबंधित करें',
                ),
                subtitle: '${item.displayNameFor(lang)} • ${item.roleLabel(lang)}',
                icon: Icons.admin_panel_settings_outlined,
                width: 600,
                onClose: isSaving ? null : () => Navigator.pop(ctx),
                actions: [
                  DesktopModalDialog.cancelButton(
                    ctx,
                    text: AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
                    onPressed: isSaving ? () {} : null,
                  ),
                  const SizedBox(width: 12),
                  DesktopModalDialog.primaryButton(
                    isLoading: isSaving,
                    text: AppTranslations.pick(
                      lang,
                      en: 'Save Access',
                      mr: 'अधिकार जतन करा',
                      hi: 'एक्सेस सहेजें',
                    ),
                    onPressed: () async {
                      final validPermissions = sanitizeSelectedStaffPermissions(
                        selectedPermissions,
                        tenantState,
                      );
                      setModalState(() {
                        isSaving = true;
                        formError = null;
                      });
                      try {
                        final messenger = ScaffoldMessenger.of(context);
                        final repo = ref.read(teamRepoProvider);
                        final updated = await repo.updateMemberAccess(
                          memberId: item.id,
                          permissions: validPermissions,
                          canAssignWork: canAssignWork,
                          tenantId: item.tenantId ?? tenantState.tenant?.id,
                        );
                        ref.read(authStateProvider.notifier).syncMemberPermissionsIfSelf(
                              updated.id,
                              updated.permissions ?? validPermissions,
                            );
                        await draft.markSubmitted();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        _fetchTeam();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Feature access updated successfully!',
                                mr: 'वैशिष्ट्य अधिकार यशस्वीरित्या अद्यतनित केले!',
                                hi: 'फीचर एक्सेस सफलतापूर्वक अपडेट किया गया!',
                              ),
                            ),
                            backgroundColor: const Color(0xFF0284C7),
                          ),
                        );
                      } catch (e) {
                        setModalState(() {
                          isSaving = false;
                          formError = TeamRepository.formatCreateStaffError(e);
                        });
                      }
                    },
                  ),
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DraftStatusBanner(
                      visible: draft.hasDraft,
                      lang: lang,
                      onClear: () => draft.clearDraft(),
                    ),
                    if (draft.hasDraft) const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Assigned Features (Grant or Remove)',
                              mr: 'दिलेली वैशिष्ट्ये (जोडा किंवा काढा)',
                              hi: 'दिए गए फ़ीचर (जोड़ें या हटाएं)',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          children: [
                            Text(
                              '${normalizedSelected.length}/${availablePermissions.length}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0369A1)),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                setModalState(() {
                                  if (allSelected) {
                                    selectedPermissions.clear();
                                  } else {
                                    selectedPermissions = availablePermissions.map((p) => p.id).toList();
                                  }
                                });
                                draft.notifyChanged();
                              },
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                allSelected
                                    ? AppTranslations.pick(lang, en: 'Clear All', mr: 'सर्व काढा', hi: 'सभी हटाएं')
                                    : AppTranslations.pick(lang, en: 'Select All', mr: 'सर्व निवडा', hi: 'सभी चुनें'),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (val) => setModalState(() => permSearch = val),
                      decoration: desktopInputDecoration(
                        hintText: AppTranslations.pick(
                          lang,
                          en: 'Search modules to add or remove...',
                          mr: 'मॉड्यूल शोधा...',
                          hi: 'मॉड्यूल खोजें...',
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 17, color: Color(0xFF94A3B8)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      constraints: const BoxConstraints(maxHeight: 260),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: filteredPermissions.map((perm) {
                            final permId = perm.id;
                            final isChecked = normalizedSelected.contains(permId);
                            return InkWell(
                              onTap: () {
                                setModalState(() {
                                  if (isChecked) {
                                    selectedPermissions.remove(permId);
                                  } else {
                                    selectedPermissions.add(permId);
                                  }
                                });
                                draft.notifyChanged();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 252,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: isChecked ? const Color(0xFFF0F9FF) : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isChecked ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isChecked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                      size: 18,
                                      color: isChecked ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        perm.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: isChecked ? FontWeight.w600 : FontWeight.w500,
                                          color: isChecked ? const Color(0xFF0369A1) : const Color(0xFF334155),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: InkWell(
                        onTap: () {
                          setModalState(() => canAssignWork = !canAssignWork);
                          draft.notifyChanged();
                        },
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: canAssignWork,
                              activeColor: const Color(0xFF0284C7),
                              onChanged: (val) {
                                setModalState(() => canAssignWork = val ?? false);
                                draft.notifyChanged();
                              },
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Assign Work to Other Staff',
                                      mr: 'इतर कर्मचाऱ्यांना काम सोपवण्याची परवानगी द्या',
                                      hi: 'अन्य कर्मचारियों को कार्य सौंपने की अनुमति दें',
                                    ),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Allow this user to delegate tasks and citizen complaints to other staff members.',
                                      mr: 'या युझरला इतर कर्मचाऱ्यांना तक्रारी व कार्ये वाटप करण्याचे अधिकार मिळतील.',
                                      hi: 'इस उपयोगकर्ता को अन्य कर्मचारियों को शिकायतें और कार्य आवंटित करने की अनुमति मिलेगी।',
                                    ),
                                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        formError!,
                        style: const TextStyle(color: Color(0xFF0284C7), fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    ).whenComplete(() {
      modalAlive = false;
      draft.dispose();
    });
  }

  Widget _buildLoadingGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = DesktopResponsive.adaptiveGridColumns(
          constraints.maxWidth,
          targetCardWidth: 285,
          spacing: 20,
          minColumns: 2,
          maxColumns: 7,
        );
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 220,
          ),
          itemBuilder: (_, _) => Container(
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
          ),
        );
      },
    );
  }
}
