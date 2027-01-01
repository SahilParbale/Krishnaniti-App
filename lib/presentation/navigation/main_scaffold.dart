import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'lazy_screen_slider.dart';
import 'curved_bottom_bar.dart';
import 'radial_quick_access_menu.dart';
import 'app_drawer.dart';
import '../providers/auth_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/custom_navigation_provider.dart';
import '../providers/language_provider.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/realtime_sync_service.dart';

// All 39 Screens
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/complaints/complaints_screen.dart';
import '../screens/letters/letters_screen.dart';
import '../screens/settings/profile_settings_screen.dart';
import '../screens/diary/diary_screen.dart';
import '../screens/visitors/visitors_screen.dart';
import '../screens/schemes/government_schemes_screen.dart';
import '../screens/ward_problems/ward_problems_screen.dart';
import '../screens/ward_map/ward_map_screen.dart';
import '../screens/works/work_history_screen.dart';
import '../screens/ward_improvements/possible_improvements_screen.dart';
import '../screens/ward_provisions/ward_provisions_screen.dart';
import '../screens/gb_register/gb_register_screen.dart';
import '../screens/ward_budget/ward_budget_screen.dart';
import '../screens/government_office/government_office_screen.dart';
// Hidden globally across all IDs:
// import '../screens/social/social_analytics_screen.dart';
import '../screens/newspaper/newspaper_clippings_screen.dart';
import '../screens/media_tracking/media_tracking_screen.dart';
import '../screens/content_studio/ai_content_studio_screen.dart';
import '../screens/psd_editor/psd_editor_screen.dart';
import '../screens/events/events_screen.dart';
import '../screens/gallery/gallery_screen.dart';
import '../screens/results/result_analysis_screen.dart';
import '../screens/sadasya/sadasya_screen.dart';
import '../screens/surveys/surveys_screen.dart';
import '../screens/voters/voters_screen.dart';
import '../screens/team/team_screen.dart';
import '../screens/opposition/opposition_screen.dart';
import '../screens/social_organizations/social_organizations_screen.dart';
import '../screens/housing_societies/housing_societies_screen.dart';
import '../screens/duplicate_voters/duplicate_voters_screen.dart';
import '../screens/voter_forms/voter_forms_screen.dart';
import '../screens/karyakarta_work/karyakarta_work_management_screen.dart';
import '../screens/sms/sms_communication_screen.dart';
import '../screens/whatsapp/whatsapp_communication_screen.dart';
import '../screens/whatsapp/whatsapp_calling_screen.dart';
import '../screens/voice/voice_call_screen.dart';
import '../screens/voice/ai_voice_call_screen.dart';
import '../screens/voice/conference_room_screen.dart';
import '../screens/analysis_strategy/analysis_strategy_screen.dart';
import '../screens/settings/bar_customization_screen.dart';

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  static const List<String> registeredScreenKeys = _MainScaffoldState.screenKeys;

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  final GlobalKey<ScaffoldState> _mainScaffoldKey = GlobalKey<ScaffoldState>();

  static const List<String> screenKeys = [
    'dashboard',           // 0
    'complaints',          // 1
    'letters',             // 2
    'profile_settings',    // 3
    'diary',               // 4
    'visitors',            // 5
    'schemes',             // 6
    'ward_problems',       // 7
    'ward_map',            // 8
    'work_history',        // 9
    'improvements',        // 10
    'provisions',          // 11
    'gb_register',         // 12
    'ward_budget',         // 13
    'gov_office',          // 14
    // Hidden globally across all IDs: 'social_analytics',
    'newspaper',           // 15
    'media_tracking',      // 16
    'ai_content',          // 17
    'psd_editor',          // 18
    'events',              // 19
    'gallery',             // 20
    'result_analysis',     // 21
    'sadasya',             // 22
    'surveys',             // 23
    'voters',              // 24
    'team',                // 25
    'opposition',          // 26
    'ngo_mandals',         // 27
    'housing_societies',   // 28
    'duplicate_voters',    // 29
    'voter_forms',         // 30
    'karyakarta_work',     // 31
    'sms',                 // 32
    'whatsapp_message',    // 33
    'whatsapp_call',       // 34
    'voice_call',          // 35
    'ai_voice_call',       // 36
    'conference_room',     // 37
    'analysis_strategy',   // 38
    'bar_customization',   // 39
  ];

  late final List<WidgetBuilder> _builders;

  @override
  void initState() {
    super.initState();
    _builders = [
      (BuildContext ctx) => DashboardScreen(onTabChange: _onTabChange),
      (BuildContext ctx) => ComplaintsScreen(
            onBackToHome: () => _onTabChange(0),
            onTabChange: _onTabChange,
          ),
      (BuildContext ctx) => LettersScreen(onTabChange: _onTabChange),
      (BuildContext ctx) => ProfileSettingsScreen(
            onBackToHome: () => _onTabChange(0),
            onTabChange: _onTabChange,
          ),
      (BuildContext ctx) => const DiaryScreen(),
      (BuildContext ctx) => const VisitorsScreen(),
      (BuildContext ctx) => GovernmentSchemesScreen(onTabChange: _onTabChange),
      (BuildContext ctx) => const WardProblemsScreen(),
      (BuildContext ctx) => const WardMapScreen(),
      (BuildContext ctx) => const WorkHistoryScreen(),
      (BuildContext ctx) => const PossibleImprovementsScreen(),
      (BuildContext ctx) => const WardProvisionsScreen(),
      (BuildContext ctx) => const GbRegisterScreen(),
      (BuildContext ctx) => const WardBudgetScreen(),
      (BuildContext ctx) => const GovernmentOfficeScreen(),
      // Hidden globally across all IDs:
      // (BuildContext ctx) => const SocialAnalyticsScreen(),
      (BuildContext ctx) => const NewspaperClippingsScreen(),
      (BuildContext ctx) => const MediaTrackingScreen(),
      (BuildContext ctx) => const AiContentStudioScreen(),
      (BuildContext ctx) => const PsdEditorScreen(),
      (BuildContext ctx) => const EventsScreen(),
      (BuildContext ctx) => const GalleryScreen(),
      (BuildContext ctx) => const ResultAnalysisScreen(),
      (BuildContext ctx) => const SadasyaScreen(),
      (BuildContext ctx) => const SurveysScreen(),
      (BuildContext ctx) => const VotersScreen(),
      (BuildContext ctx) => const TeamScreen(),
      (BuildContext ctx) => const OppositionScreen(),
      (BuildContext ctx) => const SocialOrganizationsScreen(),
      (BuildContext ctx) => const HousingSocietiesScreen(),
      (BuildContext ctx) => const DuplicateVotersScreen(),
      (BuildContext ctx) => const VoterFormsScreen(),
      (BuildContext ctx) => const KaryakartaWorkManagementScreen(),
      (BuildContext ctx) => const SmsCommunicationScreen(),
      (BuildContext ctx) => const WhatsAppCommunicationScreen(),
      (BuildContext ctx) => const WhatsAppCallingScreen(),
      (BuildContext ctx) => const VoiceCallScreen(),
      (BuildContext ctx) => const AiVoiceCallScreen(),
      (BuildContext ctx) => const ConferenceRoomScreen(),
      (BuildContext ctx) => const AnalysisStrategyScreen(),
      (BuildContext ctx) => BarCustomizationScreen(onTabChange: _onTabChange),
    ];
  }

  bool _isRadialOpen = false;
  Offset? _currentDragPosition;
  Offset _fabCenterOffset = Offset.zero;
  Timer? _fabHoldTimer;
  Offset? _fabDownPosition;
  DateTime? _lastBackPressTime;

  @override
  void dispose() {
    _fabHoldTimer?.cancel();
    super.dispose();
  }

  void _onTabChange(int index) {
    HapticFeedback.selectionClick();
    final customBottom = ref.read(customBottomBarProvider);
    if (index == customBottom.length) {
      ref.read(activeScreenProvider.notifier).setScreen('profile_settings');
      return;
    }
    if (index >= 0 && index < customBottom.length) {
      final targetKey = customBottom[index];
      ref.read(activeScreenProvider.notifier).setScreen(targetKey);
      if (targetKey == 'dashboard') {
        ref.read(mainTabIndexProvider.notifier).setTab(0);
      }
    }
  }

  void _navigateToDashboard() {
    HapticFeedback.selectionClick();
    ref.read(activeScreenProvider.notifier).setScreen('dashboard');
    ref.read(mainTabIndexProvider.notifier).setTab(0);
  }

  void _onFabPointerDown(PointerDownEvent event) {
    _fabHoldTimer?.cancel();
    final media = MediaQuery.of(context);
    final cx = media.size.width / 2;
    final bottomMargin = media.padding.bottom > 0 ? media.padding.bottom : 12.0;
    final cy = media.size.height - bottomMargin - 42.0;
    _fabCenterOffset = Offset(cx, cy);
    _fabDownPosition = event.position;

    // Start 180ms hold timer to open the radial quick access menu
    _fabHoldTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && _fabDownPosition != null && !_isRadialOpen) {
        HapticFeedback.heavyImpact();
        setState(() {
          _isRadialOpen = true;
          _currentDragPosition = _fabDownPosition;
        });
      }
    });
  }

  void _onFabPointerMove(PointerMoveEvent event) {
    if (!_isRadialOpen) {
      if (_fabDownPosition != null) {
        final dist = (event.position - _fabDownPosition!).distance;
        // If finger moves more than 14px outward, immediately bloom the radial menu open
        if (dist > 14.0) {
          _fabHoldTimer?.cancel();
          HapticFeedback.heavyImpact();
          setState(() {
            _isRadialOpen = true;
            _currentDragPosition = event.position;
          });
        }
      }
    } else {
      // Forward drag movements through to the radial overlay!
      setState(() {
        _currentDragPosition = event.position;
      });
    }
  }

  int _findClosestItemIndex(Offset pos, List<RadialMenuItem> radialItems) {
    final centerDist = (pos - _fabCenterOffset).distance;
    if (centerDist < 38.0) return -1;

    int closestIdx = -1;
    double minDist = 999999.0;
    for (int i = 0; i < radialItems.length; i++) {
      final itemPos = radialItems[i].getPosition(
        _fabCenterOffset,
        RadialQuickAccessMenu.kArcRadius,
      );
      final dist = (pos - itemPos).distance;
      if (dist < minDist) {
        minDist = dist;
        closestIdx = i;
      }
    }

    if (minDist <= 50.0) {
      return closestIdx;
    }
    return -1;
  }

  void _onFabPointerUp(PointerUpEvent event) {
    _fabHoldTimer?.cancel();

    if (_isRadialOpen) {
      final customRadialKeys = ref.read(customQuickActionsProvider);
      final radialConfigs = customRadialKeys.map((k) => getModuleConfig(k)).toList();
      final radialItems = RadialQuickAccessMenu.buildItemsFromConfigs(radialConfigs);

      final idx = _findClosestItemIndex(event.position, radialItems);
      if (idx != -1) {
        final selectedItem = radialItems[idx];
        HapticFeedback.mediumImpact();
        _handleRadialSelect(selectedItem.id);
        _fabDownPosition = null;
        return;
      }

      // User removed their finger without selecting an item: close immediately
      setState(() {
        _isRadialOpen = false;
        _currentDragPosition = null;
      });
      _fabDownPosition = null;
      return;
    }

    // Finger lifted quickly without hold or drag (<200ms) -> Click/Tap action: Go to Dashboard!
    _fabDownPosition = null;
    _navigateToDashboard();
  }

  void _onFabPointerCancel() {
    _fabHoldTimer?.cancel();
    _fabDownPosition = null;
    if (_isRadialOpen) {
      setState(() {
        _isRadialOpen = false;
        _currentDragPosition = null;
      });
    }
  }

  void _openRadialMenu() {
    HapticFeedback.heavyImpact();
    final media = MediaQuery.of(context);
    final cx = media.size.width / 2;
    final bottomMargin = media.padding.bottom > 0 ? media.padding.bottom : 12.0;
    final cy = media.size.height - bottomMargin - 42.0;
    setState(() {
      _fabCenterOffset = Offset(cx, cy);
      _currentDragPosition = null;
      _isRadialOpen = true;
    });
  }

  void _handleRadialSelect(String id) {
    setState(() {
      _isRadialOpen = false;
      _currentDragPosition = null;
    });

    final screenKey = id == 'works' ? 'work_history' : (id == 'request' ? 'complaints' : id);
    final user = ref.read(currentUserProvider);
    if (!userHasModulePermission(user, screenKey)) return;
    ref.read(activeScreenProvider.notifier).setScreen(screenKey);
    if (screenKey == 'dashboard') {
      ref.read(mainTabIndexProvider.notifier).setTab(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final rawActiveScreen = ref.watch(activeScreenProvider);
    final activeScreen = userHasModulePermission(user, rawActiveScreen) ? rawActiveScreen : 'dashboard';
    RealtimeSyncService.instance.setActiveScreen(activeScreen);
    if (activeScreen != rawActiveScreen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(activeScreenProvider.notifier).resetToDashboard();
          ref.read(mainTabIndexProvider.notifier).setTab(0);
        }
      });
    }
    var index = screenKeys.indexOf(activeScreen);
    if (index == -1) index = 0;

    final lang = ref.watch(appLanguageProvider);
    final customBottomKeys = ref.watch(customBottomBarProvider);
    final customRadialKeys = ref.watch(customQuickActionsProvider);

    // Build dynamic bottom bar items: permitted customizable tabs + 1 fixed Profile
    final bottomItems = [
      for (final key in customBottomKeys)
        BottomBarItemData(
          icon: getModuleConfig(key).icon,
          label: AppTranslations.getNavTitle(key, lang),
        ),
      BottomBarItemData(
        icon: Icons.person_rounded,
        label: lang == 'mr' ? 'प्रोफाईल' : (lang == 'hi' ? 'प्रोफाइल' : 'Profile'),
      ),
    ];

    // Compute active tab index in bottom bar
    int bottomBarIndex = customBottomKeys.indexOf(activeScreen);
    if (bottomBarIndex == -1 &&
        (activeScreen == 'profile_settings' || activeScreen == 'bar_customization')) {
      bottomBarIndex = customBottomKeys.length;
    }

    // Build dynamic radial items (1..5 permitted modules)
    final radialConfigs = customRadialKeys.map((k) => getModuleConfig(k)).toList();
    final radialItems = RadialQuickAccessMenu.buildItemsFromConfigs(radialConfigs);

    final isGoingBack = ref.watch(isGoingBackProvider);
    final main4Screens = [
      ...customBottomKeys,
      'profile_settings',
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        // 1. If radial quick menu is open, dismantle/close it first
        if (_isRadialOpen) {
          setState(() {
            _isRadialOpen = false;
            _currentDragPosition = null;
          });
          return;
        }

        // 1.5. If main sidebar drawer is open, close it first!
        if (_mainScaffoldKey.currentState?.isDrawerOpen ?? false) {
          _mainScaffoldKey.currentState?.closeDrawer();
          return;
        }

        // 2. If an input popup / modal bottom sheet / dialog is open in Navigator, dismantle it first!
        final nav = Navigator.of(context, rootNavigator: false);
        if (nav.canPop()) {
          nav.pop();
          return;
        }
        final rootNav = Navigator.of(context, rootNavigator: true);
        if (rootNav.canPop()) {
          rootNav.pop();
          return;
        }

        // 3. Pop back through screen history (instead of abruptly exiting)
        final currentScreen = ref.read(activeScreenProvider);
        if (currentScreen != 'dashboard') {
          HapticFeedback.lightImpact();
          final popped = ref.read(activeScreenProvider.notifier).popScreen();
          if (popped) {
            final newScreen = ref.read(activeScreenProvider);
            final newTabIdx = customBottomKeys.indexOf(newScreen);
            if (newTabIdx != -1) {
              ref.read(mainTabIndexProvider.notifier).setTab(newTabIdx);
            } else if (newScreen == 'profile_settings' || newScreen == 'bar_customization') {
              ref.read(mainTabIndexProvider.notifier).setTab(customBottomKeys.length);
            }
          }
          return;
        }

        // 4. On dashboard: require double-tap within 2s before exiting the app
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          HapticFeedback.lightImpact();
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Press back again to exit',
                    mr: 'बाहेर पडण्यासाठी पुन्हा मागे दाबा',
                    hi: 'बाहर निकलने के लिए फिर से बैक दबाएं',
                  ),
                ),
                duration: const Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
          return;
        }
        SystemNavigator.pop();
      },
      child: Stack(
        children: [
          Scaffold(
            key: _mainScaffoldKey,
            resizeToAvoidBottomInset: false,
            backgroundColor: const Color(0xFFF8FAFC),
            extendBody: true,
            drawer: NagarsevakAppDrawer(
              onTabChange: _onTabChange,
            ),
            drawerEdgeDragWidth: 50.0,
            drawerEnableOpenDragGesture: true,
            body: Builder(
              builder: (bodyCtx) {
                final mq = MediaQuery.of(bodyCtx);
                final sysBottom = mq.viewPadding.bottom > 0
                    ? mq.viewPadding.bottom
                    : 12.0;
                // Keep nested Scaffold FABs & sticky bottom bars comfortably above
                // the full CurvedBottomBar height (including top center notch overhang)
                // while scrolling lists extend smoothly behind it.
                final barClearance = 22.0 + 64.0 + sysBottom;
                return MediaQuery(
                  data: mq.copyWith(
                    padding: mq.padding.copyWith(
                      bottom: mq.padding.bottom > barClearance
                          ? mq.padding.bottom
                          : barClearance,
                    ),
                    viewPadding: mq.viewPadding.copyWith(
                      bottom: mq.viewPadding.bottom > barClearance
                          ? mq.viewPadding.bottom
                          : barClearance,
                    ),
                  ),
                  child: LazyScreenSlider(
                    index: index,
                    builders: _builders,
                    isGoingBack: isGoingBack,
                    onOpenDrawer: () {
                      if (!(_mainScaffoldKey.currentState?.isDrawerOpen ?? false)) {
                        _mainScaffoldKey.currentState?.openDrawer();
                      }
                    },
                    onSwipeRight: main4Screens.contains(activeScreen)
                        ? () {
                            // Linear navigation backward across bottom-bar screens only.
                            final idxIn4 = main4Screens.indexOf(activeScreen);
                            if (idxIn4 > 0) {
                              final prevScreen = main4Screens[idxIn4 - 1];
                              HapticFeedback.lightImpact();
                              ref.read(activeScreenProvider.notifier).setScreen(prevScreen, isBack: true);
                              if (prevScreen == 'dashboard') {
                                ref.read(mainTabIndexProvider.notifier).setTab(0);
                              }
                            }
                          }
                        : null,
                    onSwipeLeft: main4Screens.contains(activeScreen)
                        ? () {
                            // Linear navigation forward across bottom-bar screens only.
                            final idxIn4 = main4Screens.indexOf(activeScreen);
                            if (idxIn4 != -1 && idxIn4 < main4Screens.length - 1) {
                              final nextScreen = main4Screens[idxIn4 + 1];
                              HapticFeedback.lightImpact();
                              ref.read(activeScreenProvider.notifier).setScreen(nextScreen, isBack: false);
                              if (nextScreen == 'dashboard') {
                                ref.read(mainTabIndexProvider.notifier).setTab(0);
                              }
                            }
                          }
                        : null,
                  ),
                );
              },
            ),
            bottomNavigationBar: CurvedBottomBar(
              currentIndex: bottomBarIndex,
              onTap: _onTabChange,
              onFabTap: _openRadialMenu,
              onFabPointerDown: _onFabPointerDown,
              onFabPointerMove: _onFabPointerMove,
              onFabPointerUp: _onFabPointerUp,
              onFabPointerCancel: _onFabPointerCancel,
              customItems: bottomItems,
            ),
          ),

          // Semicircular Gesture-Driven Radial Quick Access Overlay
          if (_isRadialOpen)
            RadialQuickAccessMenu(
              centerOffset: _fabCenterOffset,
              dragPosition: _currentDragPosition,
              onSelect: _handleRadialSelect,
              customItems: radialItems,
              onClose: () {
                setState(() {
                  _isRadialOpen = false;
                  _currentDragPosition = null;
                });
              },
            ),
        ],
      ),
    );
  }
}
