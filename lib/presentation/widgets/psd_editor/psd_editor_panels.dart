import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_translations.dart';
import '../../../core/services/psd_export_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/psd_layer_model.dart';
import '../../providers/language_provider.dart';
import '../../providers/psd_editor_provider.dart';

/// Vertical or horizontal toolbar containing all editing tools and actions.
class PsdToolStrip extends ConsumerWidget {
  final PsdToolType activeTool;
  final bool canUndo;
  final bool canRedo;
  final Axis axis;
  final ValueChanged<PsdToolType> onSelectTool;
  final VoidCallback onAddImage;
  final VoidCallback onAddText;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  const PsdToolStrip({
    super.key,
    required this.activeTool,
    required this.canUndo,
    required this.canRedo,
    this.axis = Axis.vertical,
    required this.onSelectTool,
    required this.onAddImage,
    required this.onAddText,
    required this.onUndo,
    required this.onRedo,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    final items = <Widget>[
      _ToolBtn(
        icon: Icons.near_me_outlined,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Select & Transform',
          mr: 'निवडा आणि बदला',
          hi: 'चुनें और बदलें',
        ),
        selected: activeTool == PsdToolType.select,
        onTap: () => onSelectTool(PsdToolType.select),
      ),
      _ToolBtn(
        icon: Icons.open_with_rounded,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Move Layer',
          mr: 'लेअर हलवा',
          hi: 'लेयर खिसकाएं',
        ),
        selected: activeTool == PsdToolType.move,
        onTap: () => onSelectTool(PsdToolType.move),
      ),
      _ToolBtn(
        icon: Icons.text_fields_rounded,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Text Tool',
          mr: 'मजकूर साधन',
          hi: 'टेक्स्ट टूल',
        ),
        selected: activeTool == PsdToolType.text,
        onTap: () {
          onSelectTool(PsdToolType.text);
          onAddText();
        },
      ),
      _ToolBtn(
        icon: Icons.brush_rounded,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Brush',
          mr: 'ब्रश',
          hi: 'ब्रश',
        ),
        selected: activeTool == PsdToolType.brush,
        onTap: () => onSelectTool(PsdToolType.brush),
      ),
      _ToolBtn(
        icon: Icons.cleaning_services_outlined,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Eraser',
          mr: 'खोडरबर (Eraser)',
          hi: 'इरेज़र',
        ),
        selected: activeTool == PsdToolType.eraser,
        onTap: () => onSelectTool(PsdToolType.eraser),
      ),
      _ToolBtn(
        icon: Icons.add_photo_alternate_outlined,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Add Image Layer',
          mr: 'इमेज लेअर जोडा',
          hi: 'इमेज लेयर जोड़ें',
        ),
        selected: false,
        onTap: onAddImage,
      ),
      if (axis == Axis.vertical)
        const Divider(height: 16, color: Color(0xFFE2E8F0))
      else
        const VerticalDivider(width: 14, color: Color(0xFFE2E8F0)),
      _ToolBtn(
        icon: Icons.undo_rounded,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Undo',
          mr: 'मागे जा (Undo)',
          hi: 'पूर्ववत करें (Undo)',
        ),
        selected: false,
        enabled: canUndo,
        onTap: onUndo,
      ),
      _ToolBtn(
        icon: Icons.redo_rounded,
        tooltip: AppTranslations.pick(
          lang,
          en: 'Redo',
          mr: 'पुन्हा करा (Redo)',
          hi: 'फिर से करें (Redo)',
        ),
        selected: false,
        enabled: canRedo,
        onTap: onRedo,
      ),
    ];

    if (axis == Axis.horizontal) {
      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: items
              .map((w) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    child: w,
                  ))
              .toList(),
        ),
      );
    }

    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(right: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        children: items
            .map((w) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: w,
                ))
            .toList(),
      ),
    );
  }
}

class _ToolBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ToolBtn({
    required this.icon,
    required this.tooltip,
    required this.selected,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.brandPrimary
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 19,
            color: !enabled
                ? const Color(0xFFCBD5E1)
                : (selected ? Colors.white : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }
}

/// Shared Properties Panel inspecting Document Metadata, Brush/Eraser settings,
/// Layer Opacity & Blend Mode, Image Adjustments, and Text Properties.
class PsdPropertiesPanel extends ConsumerWidget {
  final VoidCallback onReplaceImage;

  const PsdPropertiesPanel({
    super.key,
    required this.onReplaceImage,
  });

  static const List<Color> _presetColors = [
    Color(0xFF0F172A),
    Color(0xFFFFFFFF),
    Color(0xFF0284C7),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
    Color(0xFFF59E0B),
    Color(0xFF7C3AED),
    Color(0xFFEC4899),
  ];

  static const List<String> _fontFamilies = [
    'Sans Serif',
    'NotoSansDevanagari',
    'NotoSans',
    'Serif',
    'Monospace',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    final state = ref.watch(psdEditorProvider);
    final notifier = ref.read(psdEditorProvider.notifier);
    final layer = state.selectedLayer;
    final doc = state.document;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (doc != null) ...[
          Text(
            AppTranslations.pick(
              lang,
              en: 'DOCUMENT INFO',
              mr: 'दस्तऐवज माहिती',
              hi: 'दस्तावेज़ जानकारी',
            ),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doc.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Size: ${doc.width} × ${doc.height} px • ${doc.colorMode}',
                    mr: 'आकार: ${AppTranslations.formatDigits(doc.width, lang)} × ${AppTranslations.formatDigits(doc.height, lang)} px • ${doc.colorMode}',
                    hi: 'आकार: ${AppTranslations.formatDigits(doc.width, lang)} × ${AppTranslations.formatDigits(doc.height, lang)} px • ${doc.colorMode}',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF475569),
                  ),
                ),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Layers: ${state.layers.length} • ${doc.bitsPerChannel}-bit',
                    mr: 'लेअर्स: ${AppTranslations.formatDigits(state.layers.length, lang)} • ${AppTranslations.formatDigits(doc.bitsPerChannel, lang)}-bit',
                    hi: 'लेयर्स: ${AppTranslations.formatDigits(state.layers.length, lang)} • ${AppTranslations.formatDigits(doc.bitsPerChannel, lang)}-bit',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (state.activeTool == PsdToolType.brush ||
            state.activeTool == PsdToolType.eraser) ...[
          Text(
            state.activeTool == PsdToolType.brush
                ? AppTranslations.pick(
                    lang,
                    en: 'BRUSH SETTINGS',
                    mr: 'ब्रश सेटिंग्ज',
                    hi: 'ब्रश सेटिंग्स',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'ERASER SETTINGS',
                    mr: 'खोडरबर सेटिंग्ज',
                    hi: 'इरेज़र सेटिंग्स',
                  ),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                AppTranslations.pick(lang, en: 'Size', mr: 'आकार', hi: 'आकार'),
                style: const TextStyle(fontSize: 12),
              ),
              const Spacer(),
              Text(
                '${AppTranslations.formatDigits(state.brushSize.round(), lang)} px',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: state.brushSize,
            min: 2,
            max: 72,
            onChanged: notifier.setBrushSize,
          ),
          if (state.activeTool == PsdToolType.brush) ...[
            Text(
              AppTranslations.pick(
                lang,
                en: 'Brush Color',
                mr: 'ब्रश रंग',
                hi: 'ब्रश रंग',
              ),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presetColors
                  .map(
                    (c) => _ColorSwatchBtn(
                      color: c,
                      selected: state.brushColor.toARGB32() == c.toARGB32(),
                      onTap: () => notifier.setBrushColor(c),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 16),
        ],

        Text(
          AppTranslations.pick(
            lang,
            en: 'LAYER PROPERTIES',
            mr: 'लेअर गुणधर्म',
            hi: 'लेयर गुण',
          ),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 8),

        if (layer == null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              AppTranslations.pick(
                lang,
                en: 'Select any layer on the canvas or Layers Panel to inspect opacity, blend mode, image adjustments, or text formatting.',
                mr: 'अपारदर्शकता, ब्लेंड मोड, इमेज फिल्टर किंवा मजकूर बदलण्यासाठी कॅनव्हास किंवा लेअर्स पॅनेलमधून लेअर निवडा.',
                hi: 'अपारदर्शिता, ब्लेंड मोड, इमेज फ़िल्टर या टेक्स्ट बदलने के लिए कैनवास या लेयर्स पैनल से कोई लेयर चुनें।',
              ),
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  layer.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              if (!layer.isTextLayer)
                TextButton.icon(
                  onPressed: onReplaceImage,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(
                    AppTranslations.pick(
                      lang,
                      en: 'Replace',
                      mr: 'बदला',
                      hi: 'बदलें',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Opacity Slider
          Row(
            children: [
              Text(
                AppTranslations.pick(
                  lang,
                  en: 'Opacity',
                  mr: 'अपारदर्शकता (Opacity)',
                  hi: 'अपारदर्शिता (Opacity)',
                ),
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
              const Spacer(),
              Text(
                '${AppTranslations.formatDigits((layer.opacity * 100).round(), lang)}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: layer.opacity.clamp(0.0, 1.0),
            min: 0.0,
            max: 1.0,
            onChanged: (val) => notifier.updateLayer(
              layer.uniqueId,
              (l) => l.copyWith(opacity: val),
              recordHistory: false,
            ),
            onChangeEnd: (_) => notifier.recordHistorySnapshot(),
          ),

          // Blend Mode Dropdown
          const SizedBox(height: 6),
          Text(
            AppTranslations.pick(
              lang,
              en: 'Blend Mode',
              mr: 'ब्लेंड मोड',
              hi: 'ब्लेंड मोड',
            ),
            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<PsdCanvasBlendMode>(
            initialValue: layer.blendMode,
            isDense: true,
            isExpanded: true,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
            items: PsdCanvasBlendMode.values
                .map(
                  (m) => DropdownMenuItem(
                    value: m,
                    child: Text(
                      m.localizedLabel(lang),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                )
                .toList(),
            onChanged: (mode) {
              if (mode == null) return;
              notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(blendMode: mode),
              );
            },
          ),

          if (!layer.isTextLayer) ...[
            const SizedBox(height: 16),
            const Divider(color: Color(0xFFE2E8F0)),
            const SizedBox(height: 8),
            Text(
              AppTranslations.pick(
                lang,
                en: 'IMAGE ADJUSTMENTS',
                mr: 'इमेज समायोजन',
                hi: 'इमेज समायोजन',
              ),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 10),
            _AdjustmentSlider(
              label: AppTranslations.pick(
                lang,
                en: 'Brightness',
                mr: 'तेज (Brightness)',
                hi: 'चमक (Brightness)',
              ),
              valueLabel: layer.brightness.toStringAsFixed(2),
              value: layer.brightness,
              min: -1.0,
              max: 1.0,
              onChanged: (v) => notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(brightness: v),
                recordHistory: false,
              ),
              onChangeEnd: (_) => notifier.recordHistorySnapshot(),
            ),
            _AdjustmentSlider(
              label: AppTranslations.pick(
                lang,
                en: 'Contrast',
                mr: 'कॉन्ट्रास्ट',
                hi: 'कंट्रास्ट',
              ),
              valueLabel: AppTranslations.formatDigits(layer.contrast.round(), lang),
              value: layer.contrast,
              min: -100.0,
              max: 100.0,
              onChanged: (v) => notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(contrast: v),
                recordHistory: false,
              ),
              onChangeEnd: (_) => notifier.recordHistorySnapshot(),
            ),
            _AdjustmentSlider(
              label: AppTranslations.pick(
                lang,
                en: 'Blur',
                mr: 'ब्लर (Blur)',
                hi: 'ब्लर (Blur)',
              ),
              valueLabel: '${AppTranslations.formatDigits(layer.blur.round(), lang)} px',
              value: layer.blur,
              min: 0.0,
              max: 40.0,
              onChanged: (v) => notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(blur: v),
                recordHistory: false,
              ),
              onChangeEnd: (_) => notifier.recordHistorySnapshot(),
            ),
          ] else ...[
            const SizedBox(height: 16),
            const Divider(color: Color(0xFFE2E8F0)),
            const SizedBox(height: 8),
            Text(
              AppTranslations.pick(
                lang,
                en: 'TEXT PROPERTIES',
                mr: 'मजकूर गुणधर्म',
                hi: 'टेक्स्ट गुण',
              ),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('psd-txt-${layer.uniqueId}'),
              initialValue: layer.effectiveText,
              maxLines: 3,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                labelText: AppTranslations.pick(
                  lang,
                  en: 'Content',
                  mr: 'मजकूर',
                  hi: 'सामग्री (Content)',
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.all(10),
              ),
              onChanged: (val) => notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(editableText: val),
                recordHistory: false,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Font Size',
                    mr: 'फॉन्ट आकार',
                    hi: 'फ़ॉन्ट आकार',
                  ),
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
                const Spacer(),
                Text(
                  '${AppTranslations.formatDigits(layer.effectiveFontSize.round(), lang)} px',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Slider(
              value: layer.effectiveFontSize.clamp(12.0, 220.0),
              min: 12.0,
              max: 220.0,
              onChanged: (val) => notifier.updateLayer(
                layer.uniqueId,
                (l) => l.copyWith(
                  editableFontSize: val,
                  editableText: l.editableText ?? l.effectiveText,
                ),
                recordHistory: false,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Font Family',
                mr: 'फॉन्ट प्रकार',
                hi: 'फ़ॉन्ट शैली',
              ),
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _fontFamilies.contains(layer.effectiveFontFamily)
                  ? layer.effectiveFontFamily
                  : _fontFamilies.first,
              isDense: true,
              isExpanded: true,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              items: _fontFamilies
                  .map(
                    (f) => DropdownMenuItem(
                      value: f,
                      child: Text(f, style: const TextStyle(fontSize: 12.5)),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                notifier.updateLayer(
                  layer.uniqueId,
                  (l) => l.copyWith(
                    editableFontFamily: val,
                    editableText: l.editableText ?? l.effectiveText,
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilterChip(
                  label: Text(
                    AppTranslations.pick(lang, en: 'Bold', mr: 'ठळक', hi: 'बोल्ड'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: layer.effectiveBold,
                  onSelected: (v) => notifier.updateLayer(
                    layer.uniqueId,
                    (l) => l.copyWith(
                      editableBold: v,
                      editableText: l.editableText ?? l.effectiveText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(
                    AppTranslations.pick(lang, en: 'Italic', mr: 'तिरके', hi: 'इटैलिक'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: layer.effectiveItalic,
                  onSelected: (v) => notifier.updateLayer(
                    layer.uniqueId,
                    (l) => l.copyWith(
                      editableItalic: v,
                      editableText: l.editableText ?? l.effectiveText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              AppTranslations.pick(
                lang,
                en: 'Text Color',
                mr: 'मजकूर रंग',
                hi: 'टेक्स्ट रंग',
              ),
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presetColors
                  .map(
                    (c) => _ColorSwatchBtn(
                      color: c,
                      selected: layer.effectiveColor.toARGB32() == c.toARGB32(),
                      onTap: () => notifier.updateLayer(
                        layer.uniqueId,
                        (l) => l.copyWith(
                          editableColorValue: c.toARGB32(),
                          editableText: l.editableText ?? l.effectiveText,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ],
    );
  }
}

class _AdjustmentSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  const _AdjustmentSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
            const Spacer(),
            Text(
              valueLabel,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    );
  }
}

class _ColorSwatchBtn extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorSwatchBtn({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? AppColors.brandPrimary
                : const Color(0xFFCBD5E1),
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

/// Shared Layers Panel featuring drag-and-drop layer reordering, visibility
/// eye toggles, thumbnails, duplicate, delete, and quick Add Image / Add Text.
class PsdLayersPanel extends ConsumerWidget {
  final VoidCallback onAddImageLayer;
  final VoidCallback onAddTextLayer;
  final VoidCallback onUploadFile;

  const PsdLayersPanel({
    super.key,
    required this.onAddImageLayer,
    required this.onAddTextLayer,
    required this.onUploadFile,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    final state = ref.watch(psdEditorProvider);
    final notifier = ref.read(psdEditorProvider.notifier);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
          child: Row(
            children: [
              const Icon(
                Icons.layers_rounded,
                size: 16,
                color: Color(0xFF475569),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppTranslations.pick(
                    lang,
                    en: 'LAYERS',
                    mr: 'लेअर्स (LAYERS)',
                    hi: 'लेयर्स (LAYERS)',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              IconButton(
                tooltip: AppTranslations.pick(
                  lang,
                  en: 'Add Text Layer',
                  mr: 'मजकूर लेअर जोडा',
                  hi: 'टेक्स्ट लेयर जोड़ें',
                ),
                onPressed: onAddTextLayer,
                icon: const Icon(Icons.text_fields_rounded, size: 17),
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              ),
              IconButton(
                tooltip: AppTranslations.pick(
                  lang,
                  en: 'Add Image Layer',
                  mr: 'इमेज लेअर जोडा',
                  hi: 'इमेज लेयर जोड़ें',
                ),
                onPressed: onAddImageLayer,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        Expanded(
          child: state.layers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.layers_clear_outlined,
                          size: 36,
                          color: Color(0xFF94A3B8),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: 'No layers loaded yet',
                            mr: 'अद्याप कोणतेही लेअर्स लोड नाहीत',
                            hi: 'अभी तक कोई लेयर लोड नहीं है',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: onUploadFile,
                          icon: const Icon(Icons.upload_file_rounded, size: 16),
                          label: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Upload PSD / Image',
                              mr: 'PSD / इमेज अपलोड करा',
                              hi: 'PSD / इमेज अपलोड करें',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: state.layers.length,
                  onReorder: notifier.reorderLayer,
                  itemBuilder: (context, index) {
                    final layer = state.layers[index];
                    final isSelected = state.selectedLayerId == layer.uniqueId;

                    return MouseRegion(
                      key: ValueKey(layer.uniqueId),
                      onEnter: (_) => notifier.setHoveredLayer(layer.uniqueId),
                      onExit: (_) => notifier.setHoveredLayer(null),
                      child: InkWell(
                        onTap: () => notifier.selectLayer(layer.uniqueId),
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.brandPrimary.withValues(alpha: 0.1)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.brandPrimary
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            children: [
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(
                                    Icons.drag_indicator_rounded,
                                    size: 16,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () =>
                                    notifier.toggleLayerVisibility(index),
                                child: Icon(
                                  layer.hidden
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 16,
                                  color: layer.hidden
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                alignment: Alignment.center,
                                child: layer.isTextLayer
                                    ? Text(
                                        'T',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: layer.effectiveColor,
                                        ),
                                      )
                                    : (layer.imageBytes != null
                                        ? ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            child: Image.memory(
                                              layer.imageBytes!,
                                              width: 24,
                                              height: 24,
                                              fit: BoxFit.cover,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.image_outlined,
                                            size: 14,
                                          )),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  layer.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: layer.hidden
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () =>
                                    notifier.duplicateLayer(layer.uniqueId),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () =>
                                    notifier.deleteLayer(layer.uniqueId),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 15,
                                    color: Color(0xFFEF4444),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Modal dialog enabling Bulk Banner Generation across N jobs, rendering each
/// job's text overrides onto the canvas and exporting `generated_banners.zip`.
class PsdBulkGenerateDialog extends ConsumerStatefulWidget {
  final Future<void> Function(
    List<PsdBulkJob> jobs,
    ValueChanged<double> onProgress,
  ) onGenerate;

  const PsdBulkGenerateDialog({
    super.key,
    required this.onGenerate,
  });

  static Future<void> show(
    BuildContext context, {
    required Future<void> Function(
      List<PsdBulkJob> jobs,
      ValueChanged<double> onProgress,
    ) onGenerate,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PsdBulkGenerateDialog(onGenerate: onGenerate),
    );
  }

  @override
  ConsumerState<PsdBulkGenerateDialog> createState() =>
      _PsdBulkGenerateDialogState();
}

class _PsdBulkGenerateDialogState extends ConsumerState<PsdBulkGenerateDialog> {
  final Set<String> _selectedLayerIds = {};
  List<PsdBulkJob> _jobs = [
    PsdBulkJob(id: 'job-${DateTime.now().microsecondsSinceEpoch}'),
  ];
  bool _isGenerating = false;
  double _progress = 0.0;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final state = ref.watch(psdEditorProvider);
    final eligibleLayers =
        state.layers.where((l) => l.isBulkTargetEligible).toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.brandPrimary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: AppColors.brandPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppTranslations.pick(
                        lang,
                        en: 'Bulk Banner Generation',
                        mr: 'बल्क बॅनर निर्मिती',
                        hi: 'बल्क बैनर निर्माण',
                      ),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed:
                        _isGenerating ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppTranslations.pick(
                          lang,
                          en: '1. Select Target Layers:',
                          mr: '१. लक्ष्य लेअर्स निवडा:',
                          hi: '१. लक्ष्य लेयर्स चुनें:',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 150),
                        child: Material(
                          color: const Color(0xFFF8FAFC),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: eligibleLayers.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    AppTranslations.pick(
                                      lang,
                                      en: 'No editable text or image layers available in canvas.',
                                      mr: 'कॅनव्हासमध्ये कोणतेही संपादन करण्यायोग्य मजकूर किंवा इमेज लेअर नाहीत.',
                                      hi: 'कैनवास में कोई संपादन योग्य टेक्स्ट या इमेज लेयर उपलब्ध नहीं है।',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                )
                              : ListView(
                                  shrinkWrap: true,
                                  children: eligibleLayers
                                      .map(
                                        (l) => CheckboxListTile(
                                          dense: true,
                                          value: _selectedLayerIds
                                              .contains(l.uniqueId),
                                          title: Text(
                                            l.name,
                                            style: const TextStyle(fontSize: 13),
                                          ),
                                          onChanged: _isGenerating
                                              ? null
                                              : (checked) {
                                                  setState(() {
                                                    if (checked == true) {
                                                      _selectedLayerIds
                                                          .add(l.uniqueId);
                                                    } else {
                                                      _selectedLayerIds
                                                          .remove(l.uniqueId);
                                                    }
                                                  });
                                                },
                                        ),
                                      )
                                      .toList(),
                                ),
                        ),
                      ),
                      if (_selectedLayerIds.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          AppTranslations.pick(
                            lang,
                            en: '2. Configure Banner Jobs:',
                            mr: '२. बॅनर कामे निश्चित करा:',
                            hi: '२. बैनर कार्य कॉन्फ़िगर करें:',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (int j = 0; j < _jobs.length; j++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      AppTranslations.pick(
                                        lang,
                                        en: 'Banner ${j + 1}',
                                        mr: 'बॅनर ${AppTranslations.formatDigits(j + 1, lang)}',
                                        hi: 'बैनर ${AppTranslations.formatDigits(j + 1, lang)}',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (_jobs.length > 1)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 17,
                                          color: Color(0xFFEF4444),
                                        ),
                                        onPressed: _isGenerating
                                            ? null
                                            : () {
                                                setState(() {
                                                  _jobs = [..._jobs]
                                                    ..removeAt(j);
                                                });
                                              },
                                      ),
                                  ],
                                ),
                                for (final layerId in _selectedLayerIds) ...[
                                  const SizedBox(height: 8),
                                  Builder(
                                    builder: (_) {
                                      final target = eligibleLayers.firstWhere(
                                        (l) => l.uniqueId == layerId,
                                      );
                                      return TextFormField(
                                        initialValue:
                                            _jobs[j].overrides[layerId] ?? '',
                                        enabled: !_isGenerating,
                                        decoration: InputDecoration(
                                          labelText: target.name,
                                          hintText: AppTranslations.pick(
                                            lang,
                                            en: 'Enter text for ${target.name}',
                                            mr: '${target.name} साठी मजकूर लिहा',
                                            hi: '${target.name} के लिए टेक्स्ट लिखें',
                                          ),
                                          isDense: true,
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                        ),
                                        onChanged: (val) {
                                          final updatedMap =
                                              Map<String, String>.from(
                                                  _jobs[j].overrides)
                                                ..[layerId] = val;
                                          _jobs[j] = _jobs[j]
                                              .copyWith(overrides: updatedMap);
                                        },
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _isGenerating
                              ? null
                              : () {
                                  setState(() {
                                    _jobs = [
                                      ..._jobs,
                                      PsdBulkJob(
                                        id: 'job-${DateTime.now().microsecondsSinceEpoch}',
                                      ),
                                    ];
                                  });
                                },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(
                            AppTranslations.pick(
                              lang,
                              en: 'Add Another Job',
                              mr: 'आणखी बॅनर जोडा',
                              hi: 'एक और बैनर जोड़ें',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_isGenerating) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 6),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Generating ZIP... ${(_progress * 100).round()}%',
                    mr: 'ZIP तयार होत आहे... ${AppTranslations.formatDigits((_progress * 100).round(), lang)}%',
                    hi: 'ZIP तैयार हो रहा है... ${AppTranslations.formatDigits((_progress * 100).round(), lang)}%',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_isGenerating ||
                          _selectedLayerIds.isEmpty ||
                          _jobs.isEmpty)
                      ? null
                      : () async {
                          setState(() {
                            _isGenerating = true;
                            _progress = 0.0;
                          });
                          try {
                            await widget.onGenerate(
                              _jobs,
                              (p) {
                                if (mounted) {
                                  setState(() => _progress = p);
                                }
                              },
                            );
                            if (context.mounted) Navigator.pop(context);
                          } finally {
                            if (mounted) {
                              setState(() => _isGenerating = false);
                            }
                          }
                        },
                  icon: const Icon(Icons.folder_zip_outlined, size: 18),
                  label: Text(
                    _isGenerating
                        ? AppTranslations.pick(
                            lang,
                            en: 'Generating (${(_progress * 100).round()}%)',
                            mr: 'तयार होत आहे (${AppTranslations.formatDigits((_progress * 100).round(), lang)}%)',
                            hi: 'तैयार हो रहा है (${AppTranslations.formatDigits((_progress * 100).round(), lang)}%)',
                          )
                        : AppTranslations.pick(
                            lang,
                            en: 'Generate & Download ZIP',
                            mr: 'ZIP तयार करून डाउनलोड करा',
                            hi: 'ZIP बनाकर डाउनलोड करें',
                          ),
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

/// Utility helper summarizing export notifications across Desktop & Mobile.
void showPsdExportToast(BuildContext context, String message, {bool isError = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor:
          isError ? const Color(0xFFDC2626) : const Color(0xFF0F172A),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      content: Text(message, style: const TextStyle(color: Colors.white)),
    ),
  );
}

/// Helper wrapper to keep `PsdExportService` import used for future convenience.
typedef PsdExportResult = ({String? savedPath, bool success});

Future<PsdExportResult> saveExportedZip(dynamic bytes) async {
  final path = await PsdExportService.saveBinaryFile(
    bytes: bytes,
    suggestedName: 'generated_banners.zip',
    allowedExtensions: const ['zip'],
  );
  return (savedPath: path, success: path != null);
}
