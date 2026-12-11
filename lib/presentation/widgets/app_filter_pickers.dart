import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/localization/app_translations.dart';
import '../../core/services/translation_service.dart';

/// Top segmented toggle matching the Letters screen tab bar.
class AppSegmentedTabToggle extends StatelessWidget {
  final String leftLabel;
  final IconData leftIcon;
  final String rightLabel;
  final IconData rightIcon;
  final bool isLeftSelected;
  final ValueChanged<bool> onChanged;

  const AppSegmentedTabToggle({
    super.key,
    required this.leftLabel,
    required this.leftIcon,
    required this.rightLabel,
    required this.rightIcon,
    required this.isLeftSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            _SegmentButton(
              label: leftLabel,
              icon: leftIcon,
              selected: isLeftSelected,
              onTap: () => onChanged(true),
            ),
            _SegmentButton(
              label: rightLabel,
              icon: rightIcon,
              selected: !isLeftSelected,
              onTap: () => onChanged(false),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? const Color(0xFF0284C7) : const Color(0xFF64748B);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: fg,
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

/// Filter picker pill button matching Row 2 on the Letters screen.
class AppFilterPickerButton extends StatelessWidget {
  final IconData icon;
  final String placeholder;
  final String? value;
  final String lang;
  final bool translateDynamic;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const AppFilterPickerButton({
    super.key,
    required this.icon,
    required this.placeholder,
    this.value,
    required this.lang,
    this.translateDynamic = false,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.trim().isNotEmpty;
    final cleanVal = value?.trim() ?? '';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: hasValue ? const Color(0xFFE0F2FE) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasValue ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF0284C7), size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: hasValue
                  ? (translateDynamic
                      ? AppTranslatedText(
                          AppTranslations.getAreaName(cleanVal, lang),
                          targetLanguage: lang,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        )
                      : Text(
                          AppTranslations.formatDigits(cleanVal, lang),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ))
                  : Text(
                      placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
            ),
            if (hasValue && onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: Color(0xFF0284C7),
            ),
          ],
        ),
      ),
    );
  }
}

/// Active filter chip matching the Letters screen active filters bar.
class AppActiveFilterChip extends StatelessWidget {
  final String label;
  final String prefix;
  final bool translateDynamic;
  final String lang;
  final VoidCallback onDelete;

  const AppActiveFilterChip({
    super.key,
    required this.label,
    this.prefix = '',
    this.translateDynamic = false,
    required this.lang,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    const chipStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: Color(0xFF334155),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (translateDynamic)
            AppTranslatedText(
              label,
              prefix: prefix,
              targetLanguage: lang,
              style: chipStyle,
            )
          else
            Text(
              '$prefix${AppTranslations.formatDigits(label, lang)}',
              style: chipStyle,
            ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: const Icon(
              Icons.cancel_rounded,
              size: 14,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

/// Themed bottom sheet modal picker for areas.
class AppAreaPickerSheet extends StatefulWidget {
  final String initialArea;
  final List<MapEntry<String, int>> areas;
  final String lang;
  final ValueChanged<String?> onSelect;

  const AppAreaPickerSheet({
    super.key,
    required this.initialArea,
    required this.areas,
    required this.lang,
    required this.onSelect,
  });

  static Future<void> show({
    required BuildContext context,
    required String initialArea,
    required List<MapEntry<String, int>> areas,
    required String lang,
    required ValueChanged<String?> onSelect,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => AppAreaPickerSheet(
        initialArea: initialArea,
        areas: areas,
        lang: lang,
        onSelect: (selected) {
          Navigator.pop(ctx);
          onSelect(selected);
        },
      ),
    );
  }

  @override
  State<AppAreaPickerSheet> createState() => _AppAreaPickerSheetState();
}

class _AppAreaPickerSheetState extends State<AppAreaPickerSheet> {
  final _searchCtrl = TextEditingController();
  late List<MapEntry<String, int>> _filteredAreas;

  @override
  void initState() {
    super.initState();
    _filteredAreas = widget.areas;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _filter(String query) {
    final q = AppTranslations.normalizeAsciiDigits(query.trim()).toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredAreas = widget.areas;
      } else {
        _filteredAreas = widget.areas.where((a) {
          final rawLower = a.key.toLowerCase();
          final normKey =
              AppTranslations.normalizeAsciiDigits(rawLower).toLowerCase();
          final locLower = AppTranslations.normalizeAsciiDigits(
            AppTranslations.getAreaName(a.key, widget.lang),
          ).toLowerCase();
          return rawLower.contains(q) ||
              normKey.contains(q) ||
              locLower.contains(q);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final maxSheetHeight = mediaQuery.size.height * 0.75;
    final lang = widget.lang;

    return Container(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: Color(0xFF0284C7),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Filter by Area',
                            mr: 'क्षेत्र निवडा',
                            hi: 'क्षेत्र के अनुसार फ़िल्टर करें',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Select or search an area',
                            mr: 'भाग निवडा किंवा शोधा',
                            hi: 'क्षेत्र चुनें या खोजें',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                    tooltip: AppTranslations.pick(
                      lang,
                      en: 'Close',
                      mr: 'बंद करा',
                      hi: 'बंद करें',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _filter,
                onSubmitted: (val) {
                  final clean = val.trim();
                  widget.onSelect(clean.isEmpty ? null : clean);
                },
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: AppTranslations.pick(
                    lang,
                    en: 'Search area...',
                    mr: 'क्षेत्र शोधा...',
                    hi: 'क्षेत्र खोजें...',
                  ),
                  hintStyle: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            size: 16,
                            color: Color(0xFF94A3B8),
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            _filter('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: Color(0xFF0284C7),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  mediaQuery.viewInsets.bottom + 16,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: InkWell(
                      onTap: () => widget.onSelect(null),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: widget.initialArea.isEmpty
                              ? const Color(0xFF0284C7).withValues(alpha: 0.08)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.all_inclusive_rounded,
                              size: 18,
                              color: widget.initialArea.isEmpty
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'All Areas (Clear Filter)',
                                  mr: 'सर्व क्षेत्रे (फिल्टर काढा)',
                                  hi: 'सभी क्षेत्र (फ़िल्टर हटाएं)',
                                ),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: widget.initialArea.isEmpty
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: widget.initialArea.isEmpty
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            if (widget.initialArea.isEmpty)
                              const Icon(
                                Icons.check_rounded,
                                color: Color(0xFF0284C7),
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(
                    height: 8,
                    thickness: 0.5,
                    color: Color(0xFFE2E8F0),
                  ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: InkWell(
                        onTap: () => widget.onSelect(_searchCtrl.text.trim()),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: Color(0xFF0284C7),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${AppTranslations.pick(lang, en: 'Filter by:', mr: 'नुसार गाळा:', hi: 'फ़िल्टर करें:')} "${_searchCtrl.text.trim()}"',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_filteredAreas.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No areas found',
                            mr: 'कोणतेही क्षेत्र सापडले नाही',
                            hi: 'कोई क्षेत्र नहीं मिला',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    )
                  else
                    ..._filteredAreas.map((item) {
                      final isSelected = widget.initialArea == item.key;
                      final locArea = AppTranslations.getAreaName(item.key, lang);
                      final itemStyle = TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? const Color(0xFF0284C7)
                            : const Color(0xFF1E293B),
                      );
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: InkWell(
                          onTap: () => widget.onSelect(item.key),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF0284C7)
                                      .withValues(alpha: 0.08)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 18,
                                  color: isSelected
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF64748B),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: locArea != item.key.trim()
                                      ? Text(locArea, style: itemStyle)
                                      : AppTranslatedText(
                                          item.key,
                                          targetLanguage: lang,
                                          style: itemStyle,
                                        ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    AppTranslations.formatDigits(
                                      '${item.value}',
                                      lang,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.check_rounded,
                                    color: Color(0xFF0284C7),
                                    size: 18,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Themed bottom sheet modal picker for dates with calendar quick action.
class AppDateFilterSheet extends StatefulWidget {
  final String initialDate;
  final List<MapEntry<String, int>> dates;
  final String lang;
  final VoidCallback onPickCalendar;
  final ValueChanged<String?> onSelect;

  const AppDateFilterSheet({
    super.key,
    required this.initialDate,
    required this.dates,
    required this.lang,
    required this.onPickCalendar,
    required this.onSelect,
  });

  static Future<void> show({
    required BuildContext context,
    required String initialDate,
    required List<MapEntry<String, int>> dates,
    required String lang,
    required VoidCallback onPickCalendar,
    required ValueChanged<String?> onSelect,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (ctx) => AppDateFilterSheet(
        initialDate: initialDate,
        dates: dates,
        lang: lang,
        onPickCalendar: () {
          Navigator.pop(ctx);
          onPickCalendar();
        },
        onSelect: (selected) {
          Navigator.pop(ctx);
          onSelect(selected);
        },
      ),
    );
  }

  @override
  State<AppDateFilterSheet> createState() => _AppDateFilterSheetState();
}

class _AppDateFilterSheetState extends State<AppDateFilterSheet> {
  final _searchCtrl = TextEditingController();
  late List<MapEntry<String, int>> _filteredDates;

  @override
  void initState() {
    super.initState();
    _filteredDates = widget.dates;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatEntryDate(String key) {
    final parsed = DateFormat('MMM d, yyyy').tryParse(key);
    if (parsed != null) {
      return AppTranslations.formatDate(
        parsed,
        widget.lang,
        pattern: 'MMM d, yyyy',
      );
    }
    return AppTranslations.formatDigits(key, widget.lang);
  }

  void _filter(String query) {
    final q = AppTranslations.normalizeAsciiDigits(query.trim()).toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredDates = widget.dates;
      } else {
        _filteredDates = widget.dates.where((d) {
          if (AppTranslations.normalizeAsciiDigits(d.key)
              .toLowerCase()
              .contains(q)) {
            return true;
          }
          final parsed = DateFormat('MMM d, yyyy').tryParse(d.key);
          if (parsed != null) {
            final loc1 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(
                parsed,
                widget.lang,
                pattern: 'MMM d, yyyy',
              ),
            ).toLowerCase();
            final loc2 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(
                parsed,
                widget.lang,
                pattern: 'dd MMM yyyy',
              ),
            ).toLowerCase();
            final loc3 = AppTranslations.normalizeAsciiDigits(
              AppTranslations.formatDate(
                parsed,
                widget.lang,
                pattern: 'dd/MM/yyyy',
              ),
            ).toLowerCase();
            return loc1.contains(q) || loc2.contains(q) || loc3.contains(q);
          }
          return false;
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final maxSheetHeight = mediaQuery.size.height * 0.75;
    final lang = widget.lang;

    return Container(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.calendar_today_rounded,
                      color: Color(0xFF0284C7),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Filter by Date',
                            mr: 'तारीख निवडा',
                            hi: 'तिथि के अनुसार फ़िल्टर करें',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Select a date or pick from calendar',
                            mr: 'तारीख निवडा किंवा कॅलेंडर वापरा',
                            hi: 'तिथि चुनें या कैलेंडर का उपयोग करें',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                    tooltip: AppTranslations.pick(
                      lang,
                      en: 'Close',
                      mr: 'बंद करा',
                      hi: 'बंद करें',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: InkWell(
                onTap: widget.onPickCalendar,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBAE6FD)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_month_rounded,
                        size: 18,
                        color: Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'Pick any date from calendar',
                            mr: 'कॅलेंडरमधून तारीख निवडा',
                            hi: 'कैलेंडर से कोई भी तिथि चुनें',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: Color(0xFF0284C7),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _filter,
                onSubmitted: (val) {
                  final clean = val.trim();
                  widget.onSelect(clean.isEmpty ? null : clean);
                },
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: AppTranslations.pick(
                    lang,
                    en: 'Search date (e.g. Oct 2026)...',
                    mr: 'तारीख शोधा (उदा. ऑक्टो २०२६)...',
                    hi: 'तिथि खोजें (उदा. अक्टू २०२६)...',
                  ),
                  hintStyle: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            size: 16,
                            color: Color(0xFF94A3B8),
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            _filter('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: Color(0xFF0284C7),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  mediaQuery.viewInsets.bottom + 16,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: InkWell(
                      onTap: () => widget.onSelect(null),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: widget.initialDate.isEmpty
                              ? const Color(0xFF0284C7).withValues(alpha: 0.08)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.all_inclusive_rounded,
                              size: 18,
                              color: widget.initialDate.isEmpty
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'All Dates (Clear Date Filter)',
                                  mr: 'सर्व तारखा (फिल्टर काढा)',
                                  hi: 'सभी तिथियां (फ़िल्टर हटाएं)',
                                ),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: widget.initialDate.isEmpty
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: widget.initialDate.isEmpty
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            if (widget.initialDate.isEmpty)
                              const Icon(
                                Icons.check_rounded,
                                color: Color(0xFF0284C7),
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Divider(
                    height: 8,
                    thickness: 0.5,
                    color: Color(0xFFE2E8F0),
                  ),
                  if (_searchCtrl.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: InkWell(
                        onTap: () => widget.onSelect(_searchCtrl.text.trim()),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: Color(0xFF0284C7),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${AppTranslations.pick(lang, en: 'Filter by:', mr: 'नुसार गाळा:', hi: 'फ़िल्टर करें:')} "${_searchCtrl.text.trim()}"',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_filteredDates.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No dates found',
                            mr: 'कोणतीही तारीख सापडली नाही',
                            hi: 'कोई तिथि नहीं मिली',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    )
                  else
                    ..._filteredDates.map((item) {
                      final isSelected = widget.initialDate == item.key;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: InkWell(
                          onTap: () => widget.onSelect(item.key),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF0284C7)
                                      .withValues(alpha: 0.08)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 17,
                                  color: isSelected
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF64748B),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _formatEntryDate(item.key),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? const Color(0xFF0284C7)
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    AppTranslations.formatDigits(
                                      '${item.value}',
                                      lang,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.check_rounded,
                                    color: Color(0xFF0284C7),
                                    size: 18,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

