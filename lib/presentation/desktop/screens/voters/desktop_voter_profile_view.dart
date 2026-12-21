import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/complaint_model.dart';
import '../../../../data/models/voter_model.dart';
import '../../../../data/repositories/voters_repository.dart';
import '../../../providers/language_provider.dart';
import '../../../providers/navigation_provider.dart';
import '../../../screens/complaints/complaint_detail_screen.dart';
import '../../../screens/complaints/new_complaint_bottom_sheet.dart';
import '../../../screens/letters/letter_detail_screen.dart';
import '../../../screens/visitors/visitor_detail_screen.dart';
import '../../../screens/voters/voter_slip_generator.dart';
import '../../common/desktop_overview_card.dart';

/// Native Desktop Voter Profile & Work Done view matching [DesktopOverviewCard]
/// and Web `VoterProfile.tsx`, rendered inline inside `DesktopVotersView`
/// so the desktop sidebar and chrome stay steady.
class DesktopVoterProfileView extends ConsumerStatefulWidget {
  final VoterModel voter;
  final ValueChanged<bool> onBack;

  const DesktopVoterProfileView({
    super.key,
    required this.voter,
    required this.onBack,
  });

  @override
  ConsumerState<DesktopVoterProfileView> createState() =>
      _DesktopVoterProfileViewState();
}

class _DesktopVoterProfileViewState
    extends ConsumerState<DesktopVoterProfileView> {
  late VoterModel _voter;
  bool _hasMutations = false;
  ComplaintModel? _selectedComplaint;

  List<VoterWorkItem> _workHistory = [];
  bool _isLoadingWork = true;

  List<VoterModel> _familyMembers = [];
  bool _isLoadingFamily = true;

  @override
  void initState() {
    super.initState();
    _voter = widget.voter;
    _loadDetails();
  }

  void _loadDetails() {
    _loadWorkHistory();
    _loadFamilyMembers();
  }

  Future<void> _loadWorkHistory({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() => _isLoadingWork = true);
    }
    try {
      final repo = ref.read(votersRepoProvider);
      final items = await repo.getVoterWorkHistory(_voter);
      if (mounted) {
        setState(() {
          _workHistory = items;
          _isLoadingWork = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingWork = false);
    }
  }

  Future<void> _loadFamilyMembers() async {
    if (_voter.houseNo == null || _voter.houseNo!.isEmpty) {
      if (mounted) {
        setState(() {
          _familyMembers = [];
          _isLoadingFamily = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _isLoadingFamily = true);
    try {
      final repo = ref.read(votersRepoProvider);
      final family = await repo.getFamilyMembers(_voter.houseNo!, _voter.booth);
      if (mounted) {
        setState(() {
          _familyMembers = family.where((m) => m.id != _voter.id).toList();
          _isLoadingFamily = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingFamily = false);
    }
  }

  Future<void> _updateFavour(String value) async {
    final repo = ref.read(votersRepoProvider);
    await repo.updateFavour(_voter.id, value);
    if (mounted) {
      setState(() {
        _voter = _voter.copyWith(favour: value);
        _hasMutations = true;
      });
    }
  }

  Future<void> _toggleFriendRelative(String lang) async {
    final repo = ref.read(votersRepoProvider);
    await repo.toggleFriendRelative(_voter.id, _voter.isFriendRelative);
    if (mounted) {
      setState(() {
        _voter = _voter.copyWith(isFriendRelative: !_voter.isFriendRelative);
        _hasMutations = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _voter.isFriendRelative
                ? AppTranslations.pick(
                    lang,
                    en: 'Marked as Friend / Relative',
                    mr: 'मित्र / नातेवाईक म्हणून नोंदवले',
                    hi: 'मित्र / रिश्तेदार के रूप में चिह्नित',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'Removed Friend / Relative tag',
                    mr: 'मित्र / नातेवाईक टॅग काढला',
                    hi: 'मित्र / रिश्तेदार टैग हटाया गया',
                  ),
          ),
        ),
      );
    }
  }

  Future<void> _openReportProblemModal(String lang) async {
    final created = await NewComplaintBottomSheet.show(
      context,
      prefillVoterId: _voter.id,
      prefillVoterName: _voter.displayNameFor(lang),
    );
    if (created == true && mounted) {
      _hasMutations = true;
      _loadWorkHistory(showLoading: false);
    }
  }

  void _switchToFamilyMember(VoterModel member) {
    setState(() {
      _voter = member;
    });
    _loadDetails();
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedComplaint != null) {
      return ComplaintDetailScreen(
        complaint: _selectedComplaint!,
        onBack: () {
          setState(() => _selectedComplaint = null);
          _loadWorkHistory(showLoading: false);
        },
      );
    }

    final lang = ref.watch(desktopLanguageProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Back to Search button matching Web VoterProfile.tsx
            TextButton.icon(
              onPressed: () => widget.onBack(_hasMutations),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF475569),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 17),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Back to Voter Search',
                  mr: 'मतदार शोधावर परत जा',
                  hi: 'मतदाता खोज पर वापस जाएं',
                ),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),

            // Profile Header + Contact & Service History Stats Card
            _buildProfileHeroCard(lang),
            const SizedBox(height: 20),

            // Family Members Section (matching DesktopOverviewCard)
            if (_isLoadingFamily || _familyMembers.isNotEmpty) ...[
              _buildFamilyOverviewCard(lang),
              const SizedBox(height: 20),
            ],

            // Service History / Work Done Overview Card
            _buildServiceHistoryOverviewCard(lang),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeroCard(String lang) {
    final displayName = _voter.displayNameFor(lang);
    final ageStr = AppTranslations.formatDigits(_voter.age, lang);
    final boothStr = AppTranslations.formatDigits(_voter.booth, lang);
    final serialStr = _voter.serialNo != null
        ? AppTranslations.formatDigits(_voter.serialNo, lang)
        : '-';
    final totalCount = _workHistory.length;
    final solvedCount = _workHistory.where((w) => w.isSolved).length;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top gradient band matching Web VoterProfile.tsx
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFF0F9FF), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        size: 28,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppTranslatedText(
                                displayName,
                                isName: true,
                                targetLanguage: lang,
                                style: const TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              if (_voter.isFriendRelative)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: const Color(0xFFBAE6FD)),
                                  ),
                                  child: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'Friend / Relative',
                                      mr: 'मित्र / नातेवाईक',
                                      hi: 'मित्र / रिश्तेदार',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0369A1),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFBAE6FD)),
                                ),
                                child: Text(
                                  'EPIC: ${AppTranslations.formatDigits(_voter.epicNo, lang)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: AppTheme.monoFontFamily,
                                    fontFamilyFallback: AppTheme.monoFontFallback,
                                    color: Color(0xFF0369A1),
                                  ),
                                ),
                              ),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Age $ageStr • ${_voter.genderLabel(lang)}',
                                  mr: 'वय $ageStr • ${_voter.genderLabel(lang)}',
                                  hi: 'आयु $ageStr • ${_voter.genderLabel(lang)}',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Booth $boothStr • Serial #$serialStr',
                                  mr: 'बूथ $boothStr • अनु. क्र. #$serialStr',
                                  hi: 'बूथ $boothStr • क्र. सं. #$serialStr',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Compact Desktop Action Buttons matching other Desktop pages
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      height: 36,
                      child: OutlinedButton.icon(
                        onPressed: () => _toggleFriendRelative(lang),
                        icon: Icon(
                          _voter.isFriendRelative
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 16,
                          color: _voter.isFriendRelative
                              ? const Color(0xFF475569)
                              : const Color(0xFF64748B),
                        ),
                        label: Text(
                          _voter.isFriendRelative
                              ? AppTranslations.pick(lang, en: 'Tagged', mr: 'टॅग केले', hi: 'टैग किया')
                              : AppTranslations.pick(lang, en: 'Tag', mr: 'टॅग', hi: 'टैग'),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF334155),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: OutlinedButton.icon(
                        onPressed: () => VoterSlipGenerator.printVoterSlip(_voter, lang: lang),
                        icon: const Icon(Icons.print_rounded, size: 15, color: Color(0xFF0284C7)),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Voter Slip',
                            mr: 'मतदान पावती',
                            hi: 'मतदाता पर्ची',
                          ),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0369A1),
                          side: const BorderSide(color: Color(0xFFBAE6FD)),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: ElevatedButton.icon(
                        onPressed: () => _openReportProblemModal(lang),
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                        label: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Report Problem',
                            mr: 'समस्या नोंदवा',
                            hi: 'समस्या दर्ज करें',
                          ),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Body: Left Contact/Address + Political Alignment | Right Service History Stats
          Padding(
            padding: const EdgeInsets.all(24),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final leftCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'CONTACT & ADDRESS',
                        mr: 'संपर्क आणि पत्ता',
                        hi: 'संपर्क और पता',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppTranslatedText(
                                _voter.address,
                                targetLanguage: lang,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF0F172A),
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Booth $boothStr${_voter.houseNo != null && _voter.houseNo!.isNotEmpty ? ' • House #${AppTranslations.formatDigits(_voter.houseNo, lang)}' : ''}',
                                  mr: 'बूथ $boothStr${_voter.houseNo != null && _voter.houseNo!.isNotEmpty ? ' • घर क्र. #${AppTranslations.formatDigits(_voter.houseNo, lang)}' : ''}',
                                  hi: 'बूथ $boothStr${_voter.houseNo != null && _voter.houseNo!.isNotEmpty ? ' • मकान क्र. #${AppTranslations.formatDigits(_voter.houseNo, lang)}' : ''}',
                                ),
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 10),
                        Text(
                          _voter.mobile != null && _voter.mobile!.trim().isNotEmpty
                              ? AppTranslations.formatDigits(_voter.mobile!, lang)
                              : AppTranslations.pick(
                                  lang,
                                  en: 'Mobile not recorded',
                                  mr: 'मोबाईल नंबर उपलब्ध नाही',
                                  hi: 'मोबाइल नंबर उपलब्ध नहीं',
                                ),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: _voter.mobile != null && _voter.mobile!.trim().isNotEmpty
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _voter.mobile != null && _voter.mobile!.trim().isNotEmpty
                                ? const Color(0xFF0F172A)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          AppTranslations.pick(lang, en: 'Stance:', mr: 'कल:', hi: 'रुझान:'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        _stanceChip('Favourable', AppTranslations.pick(lang, en: 'Favourable', mr: 'अनुकूल', hi: 'अनुकूल'), const Color(0xFF0284C7)),
                        _stanceChip('Neutral', AppTranslations.pick(lang, en: 'Neutral', mr: 'तटस्थ', hi: 'तटस्थ'), const Color(0xFF0284C7)),
                        _stanceChip('Against', AppTranslations.pick(lang, en: 'Against', mr: 'प्रतिकूल', hi: 'प्रतिकूल'), const Color(0xFF475569)),
                        _stanceChip('Swing', AppTranslations.pick(lang, en: 'Undecided', mr: 'अनिश्चित', hi: 'अनिश्चित'), const Color(0xFF475569)),
                      ],
                    ),
                  ],
                );

                final rightCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.pick(
                        lang,
                        en: 'SERVICE HISTORY STATS',
                        mr: 'सेवा अहवाल आकडेवारी',
                        hi: 'सेवा इतिहास आंकड़े',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  AppTranslations.formatDigits(totalCount, lang),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0369A1),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Total Requests',
                                    mr: 'एकूण विनंत्या',
                                    hi: 'कुल अनुरोध',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  AppTranslations.formatDigits(solvedCount, lang),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  AppTranslations.pick(
                                    lang,
                                    en: 'Solved',
                                    mr: 'सोडवलेले',
                                    hi: 'हल किया',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                if (constraints.maxWidth < 720) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      leftCol,
                      const SizedBox(height: 20),
                      rightCol,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: leftCol),
                    const SizedBox(width: 32),
                    Expanded(flex: 5, child: rightCol),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _stanceChip(String key, String label, Color color) {
    final isSelected = _voter.favour?.toLowerCase() == key.toLowerCase();
    return InkWell(
      onTap: () => _updateFavour(key),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.12) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE2E8F0),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildFamilyOverviewCard(String lang) {
    return DesktopOverviewCard(
      title: AppTranslations.pick(
        lang,
        en: 'Family Members',
        mr: 'कुटुंबातील सदस्य',
        hi: 'परिवार के सदस्य',
      ),
      count: _familyMembers.length,
      lang: lang,
      child: _isLoadingFamily
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _familyMembers.map((member) {
                return InkWell(
                  onTap: () => _switchToFamilyMember(member),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 240,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Icon(
                            Icons.person_outline_rounded,
                            size: 18,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppTranslatedText(
                                member.displayNameFor(lang),
                                isName: true,
                                targetLanguage: lang,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${AppTranslations.formatDigits(member.age, lang)} ${AppTranslations.pick(lang, en: 'yrs', mr: 'वर्षे', hi: 'वर्ष')} • ${member.genderLabel(lang)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildServiceHistoryOverviewCard(String lang) {
    return DesktopOverviewCard(
      title: AppTranslations.pick(
        lang,
        en: 'Service History / Work Done',
        mr: 'सेवा अहवाल / केलेली कामे',
        hi: 'सेवा इतिहास / किए गए कार्य',
      ),
      count: _workHistory.length,
      lang: lang,
      trailing: SizedBox(
        height: 34,
        child: OutlinedButton.icon(
          onPressed: () => _openReportProblemModal(lang),
          icon: const Icon(Icons.add_rounded, size: 15, color: Color(0xFF0284C7)),
          label: Text(
            AppTranslations.pick(
              lang,
              en: 'Add Work / Request',
              mr: 'नवीन काम / विनंती',
              hi: 'नया कार्य / अनुरोध',
            ),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0369A1),
            side: const BorderSide(color: Color(0xFFBAE6FD)),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ),
      child: _isLoadingWork
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : _workHistory.isEmpty
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.assignment_outlined,
                        size: 32,
                        color: Color(0xFF94A3B8),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: 'No service history recorded for this voter yet.',
                          mr: 'या मतदारासाठी अद्याप कोणताही सेवा अहवाल नोंदवलेला नाही.',
                          hi: 'इस मतदाता के लिए अभी तक कोई सेवा इतिहास दर्ज नहीं किया गया है।',
                        ),
                        style: const TextStyle(fontSize: 13.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                )
              : Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _workHistory.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFE2E8F0),
                    ),
                    itemBuilder: (_, idx) =>
                        _buildDesktopWorkRow(_workHistory[idx], lang),
                  ),
                ),
    );
  }

  Widget _buildDesktopWorkRow(VoterWorkItem item, String lang) {
    final statusColor = item.statusColor;
    final statusBg = item.statusBgColor;
    final typeLabel = item.sourceLabel(lang);
    final typeColor = item.typeColor;
    final typeBg = item.typeBgColor;

    final formattedDate = AppTranslations.formatDate(
      item.createdAt,
      lang,
      pattern: 'MMM d, yyyy',
    );

    return InkWell(
      onTap: () {
        if (item.complaint != null) {
          setState(() => _selectedComplaint = item.complaint);
        } else if (item.letter != null) {
          Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => LetterDetailScreen(letter: item.letter!),
            ),
          ).then((res) {
            if (res == true && mounted) _loadWorkHistory(showLoading: false);
          });
        } else if (item.visitor != null) {
          Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => VisitorDetailScreen(
                visitor: item.visitor!,
                onVisitorUpdated: () => _loadWorkHistory(showLoading: false),
              ),
            ),
          );
        } else if (item.sourceType == 'scheme' || item.sourceType == 'voter_form') {
          final targetKey = item.sourceType == 'scheme' ? 'schemes' : 'voter_forms';
          ref.read(activeScreenProvider.notifier).setScreen(targetKey);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppTranslatedText(
                        item.title,
                        targetLanguage: lang,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: typeBg,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          typeLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          AppTranslations.getStatus(item.status, lang),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (item.description.trim().isNotEmpty &&
                      item.description.trim() != item.title.trim()) ...[
                    const SizedBox(height: 4),
                    AppTranslatedText(
                      item.description,
                      targetLanguage: lang,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today_rounded, size: 12, color: Color(0xFF94A3B8)),
                    const SizedBox(width: 4),
                    Text(
                      formattedDate,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                if (item.location != null && item.location!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_outlined, size: 12, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 3),
                      AppTranslatedText(
                        item.location!,
                        targetLanguage: lang,
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
