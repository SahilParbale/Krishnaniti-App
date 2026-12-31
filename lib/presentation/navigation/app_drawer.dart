import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/user_model.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/translation_service.dart';
import '../providers/navigation_provider.dart';
import '../providers/custom_navigation_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../providers/tenant_provider.dart';
import '../widgets/app_storage_image.dart';
import 'adaptive_scaffold.dart';

bool _groupHasPermittedItem(UserModel? user, List<String> moduleKeys) {
  if (user == null || user.isAdmin) return true;
  return moduleKeys.any((k) => userHasModulePermission(user, k));
}

String? _drawerGroupForScreen(String screenKey) {
  switch (screenKey) {
    case 'complaints':
    case 'letters':
    case 'diary':
    case 'visitors':
    case 'schemes':
      return 'daily_work';
    case 'ward_problems':
    case 'ward_map':
    case 'work_history':
    case 'improvements':
    case 'provisions':
      return 'ward_info';
    case 'gb_register':
    case 'ward_budget':
      return 'municipal';
    case 'social_analytics':
    case 'newspaper':
    case 'media_tracking':
    case 'ai_content':
    case 'psd_editor':
      return 'media';
    case 'events':
    case 'gallery':
      return 'programs';
    case 'result_analysis':
    case 'sadasya':
    case 'surveys':
    case 'voters':
    case 'team':
    case 'opposition':
    case 'ngo_mandals':
    case 'housing_societies':
    case 'duplicate_voters':
    case 'voter_forms':
    case 'karyakarta_work':
      return 'political';
    case 'sms':
    case 'whatsapp_message':
    case 'whatsapp_call':
    case 'voice_call':
    case 'ai_voice_call':
    case 'conference_room':
      return 'public_comm';
    default:
      return null;
  }
}

class _DrawerActiveAnchorScope extends InheritedWidget {
  final String activeKey;
  final GlobalKey activeItemKey;

  const _DrawerActiveAnchorScope({
    required this.activeKey,
    required this.activeItemKey,
    required super.child,
  });

  static _DrawerActiveAnchorScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_DrawerActiveAnchorScope>();
  }

  @override
  bool updateShouldNotify(_DrawerActiveAnchorScope oldWidget) =>
      activeKey != oldWidget.activeKey || activeItemKey != oldWidget.activeItemKey;
}

class NagarsevakAppDrawer extends ConsumerStatefulWidget {
  final int currentTabIndex;
  final ValueChanged<int>? onTabChange;

  const NagarsevakAppDrawer({
    super.key,
    this.currentTabIndex = 0,
    this.onTabChange,
  });

  @override
  ConsumerState<NagarsevakAppDrawer> createState() => _NagarsevakAppDrawerState();
}

class _NagarsevakAppDrawerState extends ConsumerState<NagarsevakAppDrawer> {
  // Accordion state matching React AppLayout.tsx
  late Map<String, bool> _openGroups;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _activeItemKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // All groups and subpages open by default as requested
    _openGroups = {
      'daily_work': true,
      'ward_info': true,
      'municipal': true,
      'media': true,
      'programs': true,
      'political': true,
      'public_comm': true,
    };
    final activeGroup = _drawerGroupForScreen(ref.read(activeScreenProvider));
    if (activeGroup != null) {
      _openGroups[activeGroup] = true;
    }
    _scheduleScrollToActiveItem(animate: false);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleScrollToActiveItem({bool animate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeCtx = _activeItemKey.currentContext;
      if (activeCtx == null) return;
      Scrollable.ensureVisible(
        activeCtx,
        alignment: 0.28,
        duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _toggleGroup(String groupId) {
    HapticFeedback.selectionClick();
    setState(() {
      _openGroups[groupId] = !(_openGroups[groupId] ?? true);
    });
  }

  void _navigateToModule({
    required String title,
    required String subtitle,
    required String category,
    required IconData icon,
    required String description,
    required List<String> highlights,
  }) {
    HapticFeedback.lightImpact();
    // Automatically collapse/close the sidebar drawer immediately so the target page is visible
    Navigator.of(context).pop();

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    final key = resolveScreenKey(title) ?? resolveScreenKey(category) ?? resolveScreenKey(subtitle);
    if (key != null) {
      ref.read(activeScreenProvider.notifier).pushScreen(key);
      if (key == 'dashboard') ref.read(mainTabIndexProvider.notifier).setTab(0);
      if (key == 'complaints') ref.read(mainTabIndexProvider.notifier).setTab(1);
      if (key == 'letters') ref.read(mainTabIndexProvider.notifier).setTab(2);
      if (key == 'profile_settings' || key == 'bar_customization') ref.read(mainTabIndexProvider.notifier).setTab(3);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final drawerWidth = screenWidth > 380 ? 285.0 : screenWidth * 0.78;
    final user = ref.watch(currentUserProvider);
    final isStaff = user?.isStaff ?? false;
    final tenant = ref.watch(tenantProvider).tenant;
    final activeTier = ref.watch(activeTierProvider);
    final isAmdar = ref.watch(isAmdarProvider);
    final activeKey = ref.watch(activeScreenProvider);

    ref.listen<String>(activeScreenProvider, (previous, next) {
      final group = _drawerGroupForScreen(next);
      if (group != null && _openGroups[group] != true) {
        setState(() {
          _openGroups[group] = true;
        });
      }
      _scheduleScrollToActiveItem(animate: true);
    });

    return Drawer(
      width: drawerWidth,
      backgroundColor: Colors.white,
      child: Column(
        children: [
          // Clean Compact Header with Nagarsevak Profile (no numbers)
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 10,
              left: 14,
              right: 14,
              bottom: 12,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Stack(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Color(0x29000000), blurRadius: 4, offset: Offset(0, 2)),
                        ],
                      ),
                      child: AppStorageImage(
                        pathOrUrl: tenant?.profileImageUrl,
                        bucket: 'app-assets',
                        width: 44,
                        height: 44,
                        isCircle: true,
                        fit: BoxFit.cover,
                        backgroundColor: const Color(0xFFE2E8F0),
                        fallback: Container(
                          color: const Color(0xFFE2E8F0),
                          child: const Icon(Icons.person, color: Color(0xFF0284C7), size: 22),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.verified_rounded, color: Color(0xFF0284C7), size: 13),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder: (context) {
                          final lang = ref.watch(appLanguageProvider);
                          final roleFallbackName = switch (activeTier) {
                            'amdar' => AppTranslations.pick(lang, en: 'Hon. Amdar', mr: 'मा. आमदार', hi: 'मान. विधायक'),
                            'khasdar' => AppTranslations.pick(lang, en: 'Hon. Khasdar', mr: 'मा. खासदार', hi: 'मान. सांसद'),
                            'minister' => AppTranslations.pick(lang, en: 'Hon. Minister', mr: 'मा. मंत्री', hi: 'मान. मंत्री'),
                            _ => AppTranslations.pick(lang, en: 'Hon. Nagarsevak', mr: 'मा. नगरसेवक', hi: 'मान. नगरसेवक'),
                          };
                          final displayUserName = isStaff
                              ? (user?.name ??
                                  AppTranslations.pick(lang, en: 'Team Member', mr: 'टीम सदस्य', hi: 'टीम सदस्य'))
                              : (tenant?.resolvedRepresentativeName(lang, activeTier: activeTier) ?? roleFallbackName);
                          final badgeLabel = isStaff
                              ? AppTranslations.pick(lang, en: 'Staff', mr: 'कर्मचारी', hi: 'स्टाफ')
                              : (tenant?.resolvedWardBadge(lang, activeTier: activeTier) ??
                                  (isAmdar
                                      ? AppTranslations.pick(lang, en: 'Vidhan Sabha', mr: 'विधानसभा', hi: 'विधानसभा')
                                      : AppTranslations.formatDigits(
                                          AppTranslations.pick(lang, en: 'Ward 12', mr: 'प्रभाग 12', hi: 'वार्ड 12'),
                                          lang,
                                        )));
                          final constituencyLabel = tenant?.resolvedConstituencyLabel(lang, activeTier: activeTier) ??
                              (isAmdar
                                  ? AppTranslations.pick(
                                      lang,
                                      en: 'Vidhan Sabha Office',
                                      mr: 'विधानसभा कार्यालय',
                                      hi: 'विधानसभा कार्यालय',
                                    )
                                  : AppTranslations.formatDigits(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Prabhag 12 • Municipal Corp.',
                                        mr: 'प्रभाग 12 • महानगरपालिका',
                                        hi: 'वार्ड 12 • नगर निगम',
                                      ),
                                      lang,
                                    ));
                          final partyLabel = (tenant?.partyName ?? '').trim();
                          final subTitleLabel = isStaff
                              ? (user?.email ?? constituencyLabel)
                              : (partyLabel.isNotEmpty ? '$partyLabel • $constituencyLabel' : constituencyLabel);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: AppTranslatedText(
                                      displayUserName,
                                      isName: true,
                                      targetLanguage: lang,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        letterSpacing: -0.2,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 0.8),
                                    ),
                                    child: Text(
                                      badgeLabel,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                                    tooltip: AppTranslations.pick(
                                      lang,
                                      en: 'Close Drawer',
                                      mr: 'मेनू बंद करा',
                                      hi: 'मेनू बंद करें',
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.of(context).pop();
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              AppTranslatedText(
                                subTitleLabel,
                                targetLanguage: lang,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFFE0F2FE),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3-Language Selector Bar (EN | MR | HI)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                const Icon(Icons.translate_rounded, size: 16, color: Color(0xFF64748B)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    ref.watch(appLanguageProvider) == 'mr'
                        ? 'भाषा'
                        : (ref.watch(appLanguageProvider) == 'hi' ? 'भाषा' : 'Language'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Flexible(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AppLanguageSegmentedSelector(isCompact: true),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Menu List exactly matching AppLayout.tsx sequence (Names only, no numbers/indexes)
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: EdgeInsets.only(
                top: 4,
                bottom: MediaQuery.of(context).padding.bottom + 16,
              ),
              child: _DrawerActiveAnchorScope(
                activeKey: activeKey,
                activeItemKey: _activeItemKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                // Top Dashboard / Home Item
                _DrawerSingleItem(
                  icon: Icons.dashboard_rounded,
                  title: 'Dashboard',
                  onTap: () => _navigateToModule(
                    title: 'Dashboard',
                    subtitle: 'Overview, analytics & ward summary',
                    category: 'Overview',
                    icon: Icons.dashboard_rounded,
                    description: 'Prabhag 12 general summary and civic metrics.',
                    highlights: const [],
                  ),
                ),

                const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),

                // ==========================================
                // 1) DAILY WORK (nav.daily_work)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['complaints', 'letters', 'diary', 'visitors', 'schemes'])) ...[
                  _DrawerGroupHeader(
                    title: 'Daily work',
                    icon: Icons.business_center_outlined,
                    isOpen: _openGroups['daily_work'] ?? true,
                    onToggle: () => _toggleGroup('daily_work'),
                  ),
                  if (_openGroups['daily_work'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.assignment_outlined,
                      title: 'Requests & Complaints',
                      onTap: () => _navigateToModule(
                        title: 'Requests & Complaints',
                        subtitle: 'Civic grievances, issue tracking and status updates',
                        category: 'Daily work',
                        icon: Icons.assignment_outlined,
                        description: 'Register and monitor citizen civic complaints and ward maintenance work.',
                        highlights: ['128 Total requests', '32 Pending', '20 Resolved'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.description_outlined,
                      title: 'Letters',
                      onTap: () => _navigateToModule(
                        title: 'Letters',
                        subtitle: 'Inward and outward official municipal correspondence',
                        category: 'Daily work',
                        icon: Icons.description_outlined,
                        description: 'Scan and track inward citizen petitions and departmental dispatch letters.',
                        highlights: ['14 Inward letters', '8 Outward follow-ups', 'PDF inward seal'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.check_box_outlined,
                      title: 'Diary',
                      onTap: () => _navigateToModule(
                        title: 'Diary',
                        subtitle: 'Daily visits, meetings and diary itinerary',
                        category: 'Daily work',
                        icon: Icons.check_box_outlined,
                        description: 'Daily ward itinerary, scheduled official meetings, and action items.',
                        highlights: ['4 appointments today', 'Inspection at 4:00 PM', 'GB agenda prep'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.people_outline_rounded,
                      title: 'Visitor Log',
                      onTap: () => _navigateToModule(
                        title: 'Visitor Log',
                        subtitle: 'Daily constituent office meeting register and time log',
                        category: 'Daily work',
                        icon: Icons.people_outline_rounded,
                        description: 'Log and track constituent visits, appointments, and office delegations.',
                        highlights: ['26 Constituent visits', '6 Follow-ups pending', 'Monthly report'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.assured_workload_outlined,
                      title: 'Govt Schemes',
                      onTap: () => _navigateToModule(
                        title: 'Govt Schemes',
                        subtitle: 'Central and state welfare schemes database',
                        category: 'Daily work',
                        icon: Icons.assured_workload_outlined,
                        description: 'Official welfare schemes database including Ladki Bahin, PM Awas, and Ayushman Bharat.',
                        highlights: ['24 Active Schemes', '1,420 Enrolled', 'Marathi Forms Available'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 2) WARD INFORMATION (nav.ward_info)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['ward_problems', 'ward_map', 'work_history', 'improvements', 'provisions'])) ...[
                  _DrawerGroupHeader(
                    title: 'Ward information',
                    icon: Icons.info_outline_rounded,
                    isOpen: _openGroups['ward_info'] ?? true,
                    onToggle: () => _toggleGroup('ward_info'),
                  ),
                  if (_openGroups['ward_info'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.warning_amber_rounded,
                      title: 'Ward Problems',
                      onTap: () => _navigateToModule(
                        title: 'Ward Problems',
                        subtitle: 'Chronic civic issues, garbage spots and bottlenecks',
                        category: 'Ward information',
                        icon: Icons.warning_amber_rounded,
                        description: 'Geo-tagged tracking of chronic garbage spots, water drops, and infrastructure pain points.',
                        highlights: ['8 Chronic garbage spots', '3 Low pressure zones', 'Streetlights drive'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.map_outlined,
                      title: 'Ward Map',
                      onTap: () => _navigateToModule(
                        title: 'Ward Map',
                        subtitle: 'Interactive Prabhag boundary, developmental works and GIS layers',
                        category: 'Ward information',
                        icon: Icons.map_outlined,
                        description: 'Interactive digital Prabhag 12 boundary demarcation and project sites.',
                        highlights: ['Prabhag 12 Boundary', '28 Polling booths', 'Civil development project map'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.history_rounded,
                      title: 'Work History',
                      onTap: () => _navigateToModule(
                        title: 'Work History',
                        subtitle: 'Historical archive of completed municipal projects and tenders',
                        category: 'Ward information',
                        icon: Icons.history_rounded,
                        description: 'Archive of all completed development works over the tenure with verified certificates.',
                        highlights: ['142 Completed projects', 'Audited work orders', 'Public reports'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.trending_up_rounded,
                      title: 'Possible Improvements',
                      onTap: () => _navigateToModule(
                        title: 'Possible Improvements',
                        subtitle: 'Citizen proposals, infrastructure ideas and future project plans',
                        category: 'Ward information',
                        icon: Icons.trending_up_rounded,
                        description: 'Crowdsourced citizen suggestions and urban planning proposals.',
                        highlights: ['Skywalk proposal', 'Underground electrical cable plan', 'Walking track'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.currency_rupee_rounded,
                      title: 'Ward Wise Provision',
                      onTap: () => _navigateToModule(
                        title: 'Ward Wise Provision',
                        subtitle: 'Yearly municipal provisions and capital development allocations',
                        category: 'Ward information',
                        icon: Icons.currency_rupee_rounded,
                        description: 'Municipal budget provisions earmarked for road, sanitation, and parks.',
                        highlights: ['Roads: ₹95 L', 'Drainage: ₹60 L', 'Gardens: ₹35 L'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 3) MUNICIPAL WORK (nav.municipal_work)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['gb_register', 'ward_budget'])) ...[
                  _DrawerGroupHeader(
                    title: 'Municipal work',
                    icon: Icons.account_balance_outlined,
                    isOpen: _openGroups['municipal'] ?? true,
                    onToggle: () => _toggleGroup('municipal'),
                  ),
                  if (_openGroups['municipal'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.menu_book_outlined,
                      title: 'GB Register',
                      onTap: () => _navigateToModule(
                        title: 'GB Register',
                        subtitle: 'General Body questions raised, resolutions and committee records',
                        category: 'Municipal work',
                        icon: Icons.menu_book_outlined,
                        description: 'Municipal Corporation General Body (GB) Register and resolutions tracker.',
                        highlights: ['18 Questions raised', '12 Resolutions approved', 'Next GB: 15 Feb'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.currency_rupee_rounded,
                      title: 'Ward Budget',
                      onTap: () => _navigateToModule(
                        title: 'Ward Budget',
                        subtitle: 'Municipal corporation fund allocation, spending and balances',
                        category: 'Municipal work',
                        icon: Icons.currency_rupee_rounded,
                        description: 'Annual municipal development budget tracker for Prabhag 12.',
                        highlights: ['₹2.50 Cr Sanctioned', '₹1.82 Cr Utilized', '₹68 Lakhs Balance'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 4) GOVERNMENT OFFICE (nav.gov_office) - Standalone Item
                // ==========================================
                _DrawerSingleItem(
                  icon: Icons.location_city_outlined,
                  title: 'Government office',
                  onTap: () => _navigateToModule(
                    title: 'Government office',
                    subtitle: 'Ward municipal offices, police stations, MSEDCL & helpline directory',
                    category: 'Civic & Administration',
                    icon: Icons.location_city_outlined,
                    description: 'Comprehensive directory of civic authorities and emergency helplines.',
                    highlights: ['Prabhag Ward Office', 'MSEDCL Division Office', 'City Water Supply Dept'],
                  ),
                ),

                const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),

                // ==========================================
                // 5) MEDIA & PROMOTION (nav.media_promotion)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['newspaper', 'media_tracking', 'ai_content', 'psd_editor'])) ...[
                  _DrawerGroupHeader(
                    title: 'Media & Promotion',
                    icon: Icons.campaign_outlined,
                    isOpen: _openGroups['media'] ?? true,
                    onToggle: () => _toggleGroup('media'),
                  ),
                  if (_openGroups['media'] ?? true) ...[
                    // Hidden globally across all IDs:
                    // _DrawerSubItem(
                    //   icon: Icons.trending_up_rounded,
                    //   title: 'Social Analytics',
                    //   onTap: () => _navigateToModule(
                    //     title: 'Social Analytics',
                    //     subtitle: 'Social media reach, engagement, and constituent sentiment',
                    //     category: 'Media & Promotion',
                    //     icon: Icons.trending_up_rounded,
                    //     description: 'Track Facebook, Instagram, and Twitter reach for Prabhag 12 public updates.',
                    //     highlights: ['48K Monthly Impressions', '+24% Engagement', '85% Positive Sentiment'],
                    //   ),
                    // ),
                    _DrawerSubItem(
                      icon: Icons.newspaper_outlined,
                      title: 'Newspaper Clipping',
                      onTap: () => _navigateToModule(
                        title: 'Newspaper Clipping',
                        subtitle: 'Print news media coverage archive and press releases',
                        category: 'Media & Promotion',
                        icon: Icons.newspaper_outlined,
                        description: 'Archive of local Marathi and English daily press mentions and developmental coverage.',
                        highlights: ['32 Press Clippings', 'Sakal & Lokmat Features', 'Press Releases Archive'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.language_rounded,
                      title: 'Media Tracking',
                      onTap: () => _navigateToModule(
                        title: 'Media Tracking',
                        subtitle: 'Digital news portals and TV news monitoring',
                        category: 'Media & Promotion',
                        icon: Icons.language_rounded,
                        description: 'Live alerts for municipal council news and Prabhag 12 development mentions.',
                        highlights: ['Daily News Alerts', '18 Digital Mentions', 'TV Byte Logs'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.auto_awesome_rounded,
                      title: 'AI Content Studio',
                      onTap: () => _navigateToModule(
                        title: 'AI Content Studio',
                        subtitle: 'AI Marathi speechwriter, press releases and festive banners',
                        category: 'Media & Promotion',
                        icon: Icons.auto_awesome_rounded,
                        description: 'AI-assisted speech generator, social media captions, and press release drafts.',
                        highlights: ['Marathi Speechwriter', 'Festival Greetings', 'Press Release Drafts'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.design_services_rounded,
                      title: 'PSD & Banner Editor',
                      onTap: () => _navigateToModule(
                        title: 'PSD & Banner Editor',
                        subtitle: 'Layered PSD, image & bulk banner studio',
                        category: 'Media & Promotion',
                        icon: Icons.design_services_rounded,
                        description: 'Edit Photoshop .psd layers, adjust filters, and export PNG, PDF, or Bulk Banner ZIP.',
                        highlights: ['Multi-Layer PSD', 'Text & Filters', 'Bulk PDF ZIP Export'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 6) PROGRAMS & ACTIVITIES (nav.programs_activities)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['events', 'gallery'])) ...[
                  _DrawerGroupHeader(
                    title: 'Programs and activities',
                    icon: Icons.event_available_outlined,
                    isOpen: _openGroups['programs'] ?? true,
                    onToggle: () => _toggleGroup('programs'),
                  ),
                  if (_openGroups['programs'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.event_outlined,
                      title: 'Events & Invites',
                      onTap: () => _navigateToModule(
                        title: 'Events & Invites',
                        subtitle: 'Public programs, festival pandal visits and invitations',
                        category: 'Programs and activities',
                        icon: Icons.event_outlined,
                        description: 'Calendar of ward events, guest invitations, and inauguration ceremonies.',
                        highlights: ['Ward Programs', 'Guest Invites', 'Protocol Directory'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.photo_library_outlined,
                      title: 'Gallery & Media',
                      onTap: () => _navigateToModule(
                        title: 'Gallery & Media',
                        subtitle: 'Official photo archive, development work images and press albums',
                        category: 'Programs and activities',
                        icon: Icons.photo_library_outlined,
                        description: 'Visual evidence repository of development works and festival celebrations.',
                        highlights: ['Project Photos', 'Press Albums', 'High-Res Downloads'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 7) POLITICAL (nav.political)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['result_analysis', 'sadasya', 'surveys', 'voters', 'team', 'opposition', 'ngo_mandals', 'housing_societies', 'duplicate_voters', 'voter_forms', 'karyakarta_work'])) ...[
                  _DrawerGroupHeader(
                    title: 'Political',
                    icon: Icons.flag_outlined,
                    isOpen: _openGroups['political'] ?? true,
                    onToggle: () => _toggleGroup('political'),
                  ),
                  if (_openGroups['political'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.bar_chart_rounded,
                      title: 'Result Analysis',
                      onTap: () => _navigateToModule(
                        title: 'Result Analysis',
                        subtitle: 'Booth-wise past municipal and assembly election vote analysis',
                        category: 'Political',
                        icon: Icons.bar_chart_rounded,
                        description: 'Detailed polling booth trend analytics, margin comparisons, and vote share breakdown.',
                        highlights: ['28 Booths analyzed', 'Winning margin +4,200', 'Swing booth identification'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.group_add_outlined,
                      title: 'Sadasya (Members)',
                      onTap: () => _navigateToModule(
                        title: 'Sadasya (Members)',
                        subtitle: 'Party workers, active booth members and volunteer register',
                        category: 'Political',
                        icon: Icons.group_add_outlined,
                        description: 'Directory of ward booth in-charges, verified party karyakartas, and active volunteers.',
                        highlights: ['1,240 Registered Members', '28 Booth In-charges', 'Active Member Badges'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.fact_check_outlined,
                      title: 'Sample Surveys',
                      onTap: () => _navigateToModule(
                        title: 'Sample Surveys',
                        subtitle: 'Public opinion surveys, constituent feedback and pulse',
                        category: 'Political',
                        icon: Icons.fact_check_outlined,
                        description: 'Statistical sample surveys measuring public satisfaction with roads, water, and ward office service.',
                        highlights: ['Latest Survey: Oct 2024', '1,500 Sample Size', '78% Citizen Satisfaction'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.person_search_outlined,
                      title: 'Voter Search',
                      onTap: () => _navigateToModule(
                        title: 'Voter Search',
                        subtitle: 'Digital electoral roll lookup by name, EPIC and address',
                        category: 'Political',
                        icon: Icons.person_search_outlined,
                        description: 'Search voter list for Prabhag 12 by EPIC number, Marathi/English name, or building name.',
                        highlights: ['42,560 Registered Voters', '28 Booths Mapped', 'Instant Slip Print/Share'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.groups_outlined,
                      title: 'My Team',
                      onTap: () => _navigateToModule(
                        title: 'My Team',
                        subtitle: 'Nagarsevak office staff, field coordinators and roles',
                        category: 'Political',
                        icon: Icons.groups_outlined,
                        description: 'Staff directory with access permissions, task assignments, and duty rosters.',
                        highlights: ['8 Office Staff', '12 Field Coordinators', 'Permission Controls'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.groups_2_outlined,
                      title: 'Opposition Information',
                      onTap: () => _navigateToModule(
                        title: 'Opposition Information',
                        subtitle: 'Opposition candidate profiles, past records and public claims',
                        category: 'Political',
                        icon: Icons.groups_2_outlined,
                        description: 'Factual repository of statements, public meetings, and political movements in the ward.',
                        highlights: ['Prabhag Political Profile', 'Booth Strengths/Weaknesses', 'Counter Strategy'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.apartment_outlined,
                      title: 'NGO & Mandals Info',
                      onTap: () => _navigateToModule(
                        title: 'NGO & Mandals Info',
                        subtitle: 'Social organizations, youth mandals and trust directory',
                        category: 'Political',
                        icon: Icons.apartment_outlined,
                        description: 'Contact register of Ganesh mandals, Navratri groups, sports clubs, and social welfare trusts.',
                        highlights: ['42 Registered Mandals', 'Key Office Bearers', 'Festival Grant Log'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.home_work_outlined,
                      title: 'Housing Societies',
                      onTap: () => _navigateToModule(
                        title: 'Housing Societies',
                        subtitle: 'Co-op housing society chairmen, secretaries and voter counts',
                        category: 'Political',
                        icon: Icons.home_work_outlined,
                        description: 'Directory of housing societies across Prabhag 12 with committee contact numbers and issues.',
                        highlights: ['86 Housing Societies', 'Chairman & Secretary Contacts', 'Water/Drainage Tickets'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.warning_amber_rounded,
                      title: 'Duplicate Voters',
                      onTap: () => _navigateToModule(
                        title: 'Duplicate Voters',
                        subtitle: 'Electoral roll duplicate detection and verification audit',
                        category: 'Political',
                        icon: Icons.warning_amber_rounded,
                        description: 'Automated algorithmic scan identifying duplicate names, photos, and EPICs in the ward roll.',
                        highlights: ['142 Suspected Duplicates', 'ECI Form 7 Deletion Desk', 'Clean Roll Audit'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.description_outlined,
                      title: 'Voter Forms',
                      onTap: () => _navigateToModule(
                        title: 'Voter Forms',
                        subtitle: 'ECI Form 6, Form 7, Form 8 registration helpdesk',
                        category: 'Political',
                        icon: Icons.description_outlined,
                        description: 'Direct citizen assistance desk for new voter additions, address corrections, and roll transfers.',
                        highlights: ['Form 6 New Registration', 'Form 8 Correction', 'Ward Electoral Helpdesk'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.assignment_ind_outlined,
                      title: 'Karyakarta Work Management',
                      onTap: () => _navigateToModule(
                        title: 'Karyakarta Work Management',
                        subtitle: 'Assign booth duties, letter distribution and follow-ups',
                        category: 'Political',
                        icon: Icons.assignment_ind_outlined,
                        description: 'Work allocation tracker for party workers with completion verification and photo proof.',
                        highlights: ['24 Active Work Orders', 'Booth Distribution Status', 'Performance Tracker'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 8) PUBLIC COMMUNICATION (nav.public_communication)
                // ==========================================
                if (!isStaff || _groupHasPermittedItem(user, ['sms', 'whatsapp_message', 'voice_call', 'ai_voice_call', 'conference_room', 'whatsapp_call'])) ...[
                  _DrawerGroupHeader(
                    title: 'Public Communication',
                    icon: Icons.record_voice_over_outlined,
                    isOpen: _openGroups['public_comm'] ?? true,
                    onToggle: () => _toggleGroup('public_comm'),
                  ),
                  if (_openGroups['public_comm'] ?? true) ...[
                    _DrawerSubItem(
                      icon: Icons.sms_outlined,
                      title: 'Send SMS',
                      onTap: () => _navigateToModule(
                        title: 'Send SMS',
                        subtitle: 'Bulk SMS dispatch for ward updates and emergency alerts',
                        category: 'Public Communication',
                        icon: Icons.sms_outlined,
                        description: 'Send municipal water shutdown notices, vaccination camp alerts, and festive greetings.',
                        highlights: ['DLT Registered Templates', 'Ward-wise Mobile Numbers', 'Delivery Reports'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'WhatsApp Message',
                      onTap: () => _navigateToModule(
                        title: 'WhatsApp Message',
                        subtitle: 'Official WhatsApp broadcast messages and society updates',
                        category: 'Public Communication',
                        icon: Icons.chat_bubble_outline_rounded,
                        description: 'Direct WhatsApp communication with society chairmen and active constituents.',
                        highlights: ['Meta Cloud API Verified', 'Rich Media & PDF Attachments', 'Automated Replies'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.phone_forwarded_rounded,
                      title: 'WhatsApp Call',
                      onTap: () => _navigateToModule(
                        title: 'WhatsApp Call',
                        subtitle: 'Direct WhatsApp internet voice calls to ward constituents',
                        category: 'Public Communication',
                        icon: Icons.phone_forwarded_rounded,
                        description: 'Initiate 1-tap WhatsApp voice calls to verified voters across Prabhag 12.',
                        highlights: ['Instant WhatsApp Dialer', 'Direct 1-on-1 Internet Calls', 'Call Activity Logs & PDF'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.phone_in_talk_outlined,
                      title: 'Voice Call',
                      onTap: () => _navigateToModule(
                        title: 'Voice Call',
                        subtitle: 'Outbound recorded voice broadcasts in Nagarsevak own voice',
                        category: 'Public Communication',
                        icon: Icons.phone_in_talk_outlined,
                        description: 'Broadcast personalized Marathi audio messages for major festival greetings and developmental news.',
                        highlights: ['High Call Connect Rate', 'Personal Audio Voice Note', 'Call Completion Analytics'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.record_voice_over_rounded,
                      title: 'AI Voice Call',
                      onTap: () => _navigateToModule(
                        title: 'AI Voice Call',
                        subtitle: 'Interactive AI voice agent for citizen feedback collection',
                        category: 'Public Communication',
                        icon: Icons.record_voice_over_rounded,
                        description: 'Automated conversational calling system to ask citizens about water and garbage satisfaction.',
                        highlights: ['Real-time Marathi AI Voice', 'Automated Survey Collection', 'Immediate Escalation'],
                      ),
                    ),
                    _DrawerSubItem(
                      icon: Icons.groups_outlined,
                      title: 'Conference Room',
                      onTap: () => _navigateToModule(
                        title: 'Conference Room',
                        subtitle: 'Multi-party bridge telephone calls with ward engineers and chairmen',
                        category: 'Public Communication',
                        icon: Icons.groups_outlined,
                        description: 'Instantly connect 50+ housing society secretaries on a single joint phone bridge call.',
                        highlights: ['Instant 50+ Line Bridge', 'No Internet Required on Phone', 'Live Call Recording'],
                      ),
                    ),
                  ],
                  const Divider(height: 6, thickness: 0.8, color: Color(0xFFF1F5F9)),
                ],

                // ==========================================
                // 9) ANALYSIS STRATEGY (nav.analysis_strategy) - Standalone Item
                // ==========================================
                _DrawerSingleItem(
                  icon: Icons.timeline_rounded,
                  title: 'Analysis Strategy',
                  onTap: () => _navigateToModule(
                    title: 'Analysis Strategy',
                    subtitle: 'Electoral data intelligence, voter demographics and strategic insights',
                    category: 'Strategic Intelligence',
                    icon: Icons.timeline_rounded,
                    description: 'Predictive analytics, caste and demographic distribution, and developmental priority scoring.',
                    highlights: ['Demographic Breakdown', 'Priority Development Heatmap', 'Tenure Milestone Goals'],
                  ),
                ),

                const SizedBox(height: 8),
                const Divider(height: 16, thickness: 1, color: Color(0xFFF1F5F9)),

                // Sign Out / Logout
                _DrawerSingleItem(
                  icon: Icons.logout_rounded,
                  title: 'Sign Out',
                  onTap: () async {
                    Navigator.of(context).pop();
                    await ref.read(authStateProvider.notifier).signOut();
                    if (context.mounted) {
                      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const AdaptiveLandingScreen()),
                        (route) => false,
                      );
                    }
                  },
                ),

                const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Collapsible Group Header matching SidebarNavGroup in AppLayout.tsx
class _DrawerGroupHeader extends ConsumerWidget {
  final String title;
  final IconData icon;
  final bool isOpen;
  final VoidCallback onToggle;

  const _DrawerGroupHeader({
    required this.title,
    required this.icon,
    required this.isOpen,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    ref.watch(isAmdarProvider);
    final displayTitle = AppTranslations.getNavTitle(title, lang);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isOpen ? const Color(0xFF0284C7) : const Color(0xFF475569),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  displayTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isOpen ? FontWeight.w700 : FontWeight.w600,
                    color: isOpen ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                isOpen ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sub Item inside a Collapsible Group (clean title & icon, compact size)
class _DrawerSubItem extends ConsumerWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _DrawerSubItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final key = resolveScreenKey(title);
    if (key != null && !userHasModulePermission(user, key)) {
      return const SizedBox.shrink();
    }

    final lang = ref.watch(appLanguageProvider);
    ref.watch(isAmdarProvider);
    final displayTitle = key != null
        ? AppTranslations.getNavTitle(key, lang)
        : AppTranslations.translateDirect(title, lang: lang);

    final active = ref.watch(activeScreenProvider) == key;
    final anchorScope = active ? _DrawerActiveAnchorScope.maybeOf(context) : null;
    return KeyedSubtree(
      key: anchorScope?.activeItemKey,
      child: Container(
        margin: const EdgeInsets.only(left: 18, right: 8, top: 1, bottom: 1),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF0F9FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(
              color: active ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
              width: active ? 2.5 : 1.5,
            ),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: active ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      displayTitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? const Color(0xFF0284C7) : const Color(0xFF334155),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 9.5,
                    color: active ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standalone Item (clean title & icon, compact size)
class _DrawerSingleItem extends ConsumerWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _DrawerSingleItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final key = resolveScreenKey(title);
    if (key != null &&
        key != 'dashboard' &&
        key != 'bar_customization' &&
        key != 'profile_settings' &&
        !userHasModulePermission(user, key)) {
      return const SizedBox.shrink();
    }

    final lang = ref.watch(appLanguageProvider);
    ref.watch(isAmdarProvider);
    final displayTitle = key != null
        ? AppTranslations.getNavTitle(key, lang)
        : AppTranslations.translateDirect(title, lang: lang);

    final active = ref.watch(activeScreenProvider) == key;
    final anchorScope = active ? _DrawerActiveAnchorScope.maybeOf(context) : null;
    return KeyedSubtree(
      key: anchorScope?.activeItemKey,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF0F9FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? const Color(0xFF0284C7) : const Color(0xFF475569),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      displayTitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 10,
                    color: active ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
