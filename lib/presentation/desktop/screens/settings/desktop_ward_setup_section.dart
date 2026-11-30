import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_translations.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/services/translation_service.dart';
import '../../../../core/services/ward_setup_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../providers/language_provider.dart';

/// Desktop-only Ward, Complaint Type & Society setup widget.
/// Styled to match the Desktop Profile & Settings cards.
class DesktopWardSetupSection extends ConsumerStatefulWidget {
  final VoidCallback? onSaved;
  const DesktopWardSetupSection({super.key, this.onSaved});

  @override
  ConsumerState<DesktopWardSetupSection> createState() => _DesktopWardSetupSectionState();
}

class _DesktopWardSetupSectionState extends ConsumerState<DesktopWardSetupSection> {
  WardSetupConfig _config = const WardSetupConfig();
  bool _loading = true;
  String? _selectedWard;

  final _typeCtrl = TextEditingController();
  final _wardCtrl = TextEditingController();
  final _societyCtrl = TextEditingController();
  final Map<String, TextEditingController> _moduleCtrls = {};

  TextEditingController _ctrlFor(String key) =>
      _moduleCtrls.putIfAbsent(key, () => TextEditingController());

  String get _tenantId => SupabaseService.instance.activeTenantId ?? 'default';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typeCtrl.dispose();
    _wardCtrl.dispose();
    _societyCtrl.dispose();
    for (final c in _moduleCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final cfg = await WardSetupService.load(_tenantId);
    if (!mounted) return;
    setState(() {
      _config = cfg;
      _selectedWard = cfg.wardNumbers.isNotEmpty ? cfg.wardNumbers.first : null;
      _loading = false;
    });
  }

  Future<void> _saveConfig(WardSetupConfig next) async {
    setState(() => _config = next);
    await ref.read(wardSetupProvider.notifier).updateConfig(next);
    widget.onSaved?.call();
  }

  void _addType() {
    final val = _typeCtrl.text.trim();
    if (val.isEmpty || _config.complaintTypes.contains(val)) return;
    _typeCtrl.clear();
    _saveConfig(_config.copyWith(complaintTypes: [..._config.complaintTypes, val]));
  }

  void _addWard() {
    final val = _wardCtrl.text.trim();
    if (val.isEmpty || _config.wardNumbers.contains(val)) return;
    _wardCtrl.clear();
    final nextWards = [..._config.wardNumbers, val];
    _selectedWard ??= val;
    _saveConfig(_config.copyWith(wardNumbers: nextWards));
  }

  void _addSocietyManual() {
    final ward = _selectedWard;
    final val = _societyCtrl.text.trim();
    if (ward == null || val.isEmpty) return;
    _societyCtrl.clear();
    final current = List<String>.from(_config.wardSocieties[ward] ?? []);
    if (!current.contains(val)) current.add(val);
    final nextMap = Map<String, List<String>>.from(_config.wardSocieties)..[ward] = current;
    _saveConfig(_config.copyWith(wardSocieties: nextMap));
  }

  Future<void> _uploadSocietyExcel() async {
    final ward = _selectedWard;
    if (ward == null) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt', 'xlsx'],
    );
    if (files.isEmpty || files.first.path == null) return;
    final bytes = await File(files.first.path!).readAsBytes();

    final parsed = WardSetupService.parseSocietyNamesFromBytes(bytes);
    if (parsed.isEmpty) return;

    final current = Set<String>.from(_config.wardSocieties[ward] ?? [])..addAll(parsed);
    final nextMap = Map<String, List<String>>.from(_config.wardSocieties)
      ..[ward] = current.toList();
    await _saveConfig(_config.copyWith(wardSocieties: nextMap));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported ${parsed.length} societies into $ward')),
      );
    }
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
      isDense: true,
      filled: true,
      fillColor: AppColors.slate50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.slate200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.slate200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.brand600, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final societiesForWard =
        _selectedWard != null ? (_config.wardSocieties[_selectedWard!] ?? []) : <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Complaint Types
        _buildCard(
          icon: Icons.category_rounded,
          title: 'Requests & Complaints — Complaint Types',
          subtitle: 'Define the issue categories available when logging new complaints.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _typeCtrl,
                      decoration: _inputDeco('Add complaint type (e.g. Water Supply)'),
                      onSubmitted: (_) => _addType(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _addType,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand600,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Type', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _config.complaintTypes.map((t) {
                  return Chip(
                    label: AppTranslatedText(
                      t,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brand700,
                      ),
                    ),
                    backgroundColor: AppColors.brand50,
                    side: const BorderSide(color: AppColors.brand200),
                    deleteIconColor: AppColors.brand600,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    onDeleted: () {
                      final next = List<String>.from(_config.complaintTypes)..remove(t);
                      _saveConfig(_config.copyWith(complaintTypes: next));
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 2. Ward Numbers
        _buildCard(
          icon: Icons.map_rounded,
          title: 'Ward Numbers',
          subtitle: 'Add your ward numbers, then select a ward below to manage its societies.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wardCtrl,
                      decoration: _inputDeco('Add ward number (e.g. Ward 12)'),
                      onSubmitted: (_) => _addWard(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _addWard,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand600,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Ward', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _config.wardNumbers.map((w) {
                  final selected = _selectedWard == w;
                  return ChoiceChip(
                    label: AppTranslatedText(
                      w,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: selected ? Colors.white : AppColors.slate700,
                      ),
                    ),
                    selected: selected,
                    selectedColor: AppColors.brand600,
                    backgroundColor: AppColors.slate50,
                    side: BorderSide(color: selected ? AppColors.brand600 : AppColors.slate200),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    onSelected: (_) => setState(() => _selectedWard = w),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 3. Society Names (Manual or Excel/CSV Upload)
        _buildCard(
          icon: Icons.apartment_rounded,
          title: 'Societies for ${_selectedWard ?? "Selected Ward"}',
          subtitle: 'Type society names manually or bulk-import from an Excel / CSV file.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _societyCtrl,
                      decoration: _inputDeco('Enter society name manually'),
                      onSubmitted: (_) => _addSocietyManual(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _addSocietyManual,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand600,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _uploadSocietyExcel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.brand700,
                      side: const BorderSide(color: AppColors.brand200),
                      backgroundColor: AppColors.brand50,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Upload Excel / CSV', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (societiesForWard.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.slate50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: const Text(
                    'No societies added for this ward yet. Add one manually or upload a CSV/Excel file.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.slate500),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: societiesForWard.map((s) {
                    return Chip(
                      label: AppTranslatedText(
                        s,
                        isName: true,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate700,
                        ),
                      ),
                      backgroundColor: AppColors.slate50,
                      side: const BorderSide(color: AppColors.slate200),
                      deleteIconColor: AppColors.slate500,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      onDeleted: () {
                        final nextList = List<String>.from(societiesForWard)..remove(s);
                        final nextMap = Map<String, List<String>>.from(_config.wardSocieties)
                          ..[_selectedWard!] = nextList;
                        _saveConfig(_config.copyWith(wardSocieties: nextMap));
                      },
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'letterTypes',
          icon: Icons.description_outlined,
          title: 'Letters — Letter Types',
          subtitle: 'Manage letter categories for Inward & Outward registers.',
          hint: 'Add letter type (e.g. Residence Certificate)',
          items: _config.letterTypes,
          onUpdate: (next) => _saveConfig(_config.copyWith(letterTypes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'visitPurposes',
          icon: Icons.people_outline_rounded,
          title: 'Visitor Log — Purpose of Visit',
          subtitle: 'Define standard visit purposes for the office visitor log.',
          hint: 'Add visit purpose (e.g. Scheme Inquiry)',
          items: _config.visitPurposes,
          onUpdate: (next) => _saveConfig(_config.copyWith(visitPurposes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'schemeCategories',
          icon: Icons.assignment_turned_in_outlined,
          title: 'Government Schemes — Categories',
          subtitle: 'Define scheme categories for filtering and reporting.',
          hint: 'Add scheme category (e.g. Housing)',
          items: _config.schemeCategories,
          onUpdate: (next) => _saveConfig(_config.copyWith(schemeCategories: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'meetingTypes',
          icon: Icons.menu_book_rounded,
          title: 'GB Register — Meeting Types',
          subtitle: 'Uses your Ward Numbers above. Define meeting types here.',
          hint: 'Add meeting type (e.g. General Body)',
          items: _config.meetingTypes,
          onUpdate: (next) => _saveConfig(_config.copyWith(meetingTypes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'officeDepartments',
          icon: Icons.account_balance_rounded,
          title: 'Government Office — Departments',
          subtitle: 'Define municipal and government office departments.',
          hint: 'Add department (e.g. Water)',
          items: _config.officeDepartments,
          onUpdate: (next) => _saveConfig(_config.copyWith(officeDepartments: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'eventTypes',
          icon: Icons.calendar_today_rounded,
          title: 'Events & Invites — Event Types',
          subtitle: 'Define event categories for ward programs and invitations.',
          hint: 'Add event type (e.g. Health)',
          items: _config.eventTypes,
          onUpdate: (next) => _saveConfig(_config.copyWith(eventTypes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'galleryCategories',
          icon: Icons.collections_outlined,
          title: 'Gallery & Media — Image Categories',
          subtitle: 'Define photo and media categories for the gallery.',
          hint: 'Add image category (e.g. Development)',
          items: _config.galleryCategories,
          onUpdate: (next) => _saveConfig(_config.copyWith(galleryCategories: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'ngoTypes',
          icon: Icons.corporate_fare_rounded,
          title: 'NGO & Mandals — Organization Types',
          subtitle: 'Define types of NGOs, Mandals, and Trusts.',
          hint: 'Add NGO type (e.g. Trust)',
          items: _config.ngoTypes,
          onUpdate: (next) => _saveConfig(_config.copyWith(ngoTypes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'voterFormTypes',
          icon: Icons.how_to_vote_outlined,
          title: 'Voter Forms — Form Types',
          subtitle: 'Define election/voter form types.',
          hint: 'Add form type (e.g. Form 6)',
          items: _config.voterFormTypes,
          onUpdate: (next) => _saveConfig(_config.copyWith(voterFormTypes: next)),
        ),
        const SizedBox(height: 18),
        _buildListSetupCard(
          keyName: 'wardAreas',
          icon: Icons.query_stats_rounded,
          title: 'Analysis & Strategy — Ward Areas',
          subtitle: 'Define ward areas/localities for strategic analysis.',
          hint: 'Add ward area (e.g. Dhankawadi)',
          items: _config.wardAreas,
          onUpdate: (next) => _saveConfig(_config.copyWith(wardAreas: next)),
        ),
      ],
    );
  }

  Widget _buildListSetupCard({
    required String keyName,
    required IconData icon,
    required String title,
    required String subtitle,
    required String hint,
    required List<String> items,
    required ValueChanged<List<String>> onUpdate,
  }) {
    final ctrl = _ctrlFor(keyName);
    void addItem() {
      final val = ctrl.text.trim();
      if (val.isEmpty || items.contains(val)) return;
      ctrl.clear();
      onUpdate([...items, val]);
    }

    return _buildCard(
      icon: icon,
      title: title,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  decoration: _inputDeco(hint),
                  onSubmitted: (_) => addItem(),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: addItem,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brand600,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((item) {
              return Chip(
                label: AppTranslatedText(
                  item,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brand700,
                  ),
                ),
                backgroundColor: AppColors.brand50,
                side: const BorderSide(color: AppColors.brand200),
                deleteIconColor: AppColors.brand600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                onDeleted: () => onUpdate(List<String>.from(items)..remove(item)),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.brand50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.brand100),
                ),
                child: Icon(icon, size: 19, color: AppColors.brand600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppTranslations.translateDirect(title, lang: ref.watch(appLanguageProvider)),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AppTranslatedText(
                      subtitle,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.slate500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.slate100),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}
