import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_translations.dart';
import '../../../core/services/psd_export_service.dart';
import '../../../core/services/psd_parser_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/psd_layer_model.dart';
import '../../providers/language_provider.dart';
import '../../providers/psd_editor_provider.dart';
import 'psd_canvas_stage.dart';
import 'psd_editor_panels.dart';

/// Shared responsive PSD & Banner Editor workspace used identically by Mobile
/// ([PsdEditorScreen]) and Desktop ([DesktopPsdEditorView]).
class PsdEditorWorkspace extends ConsumerStatefulWidget {
  const PsdEditorWorkspace({super.key});

  @override
  ConsumerState<PsdEditorWorkspace> createState() => _PsdEditorWorkspaceState();
}

class _PsdEditorWorkspaceState extends ConsumerState<PsdEditorWorkspace> {
  final GlobalKey _canvasBoundaryKey = GlobalKey();
  bool _exportingFrame = false;
  double _leftPanelWidth = 265;
  double _rightPanelWidth = 265;

  Future<Uint8List?> _pickFileBytes({
    required List<String> allowedExtensions,
  }) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (picked == null) return null;
    return picked.xFile.readAsBytes();
  }

  Future<({Uint8List bytes, String name})?> _pickNamedFile({
    required List<String> allowedExtensions,
  }) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (picked == null) return null;
    final bytes = await picked.xFile.readAsBytes();
    return (bytes: bytes, name: picked.name);
  }

  Future<void> _handleUploadPsdOrImage() async {
    final picked = await _pickNamedFile(
      allowedExtensions: const ['psd', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (picked == null) return;
    final ok = await ref.read(psdEditorProvider.notifier).loadFromBytes(
          picked.bytes,
          fileName: picked.name,
        );
    if (!mounted) return;
    if (!ok) {
      final lang = ref.read(appLanguageProvider);
      final err = ref.read(psdEditorProvider).errorMessage;
      showPsdExportToast(
        context,
        AppTranslations.pick(
          lang,
          en: 'Failed to open ${picked.name}: ${err ?? 'Invalid file'}',
          mr: '${picked.name} उघडता आले नाही: ${err ?? 'अवैध फाइल'}',
          hi: '${picked.name} खोलने में विफल: ${err ?? 'अमान्य फ़ाइल'}',
        ),
        isError: true,
      );
    }
  }

  Future<void> _handleAddImageLayer() async {
    final picked = await _pickNamedFile(
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (picked == null) return;
    final decoded = PsdParserService.decodeStandaloneImage(picked.bytes);
    if (decoded == null) {
      if (!mounted) return;
      final lang = ref.read(appLanguageProvider);
      showPsdExportToast(
        context,
        AppTranslations.pick(
          lang,
          en: 'Unsupported image format',
          mr: 'असमर्थित इमेज स्वरूप',
          hi: 'असमर्थित छवि प्रारूप',
        ),
        isError: true,
      );
      return;
    }
    ref.read(psdEditorProvider.notifier).addImageLayer(
          pngBytes: decoded.pngBytes,
          width: decoded.width,
          height: decoded.height,
          name: picked.name,
        );
  }

  Future<void> _handleReplaceLayerImage() async {
    final selectedId = ref.read(psdEditorProvider).selectedLayerId;
    if (selectedId == null) return;
    final bytes = await _pickFileBytes(
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (bytes == null) return;
    final decoded = PsdParserService.decodeStandaloneImage(bytes);
    if (decoded == null) return;
    ref.read(psdEditorProvider.notifier).replaceLayerImage(
          selectedId,
          pngBytes: decoded.pngBytes,
          width: decoded.width,
          height: decoded.height,
        );
  }

  Future<void> _handleExportPng() async {
    final doc = ref.read(psdEditorProvider).document;
    if (doc == null) return;

    setState(() => _exportingFrame = true);
    await Future.delayed(const Duration(milliseconds: 60));
    try {
      final pngBytes = await PsdExportService.captureBoundaryPng(
        _canvasBoundaryKey,
        pixelRatio: 2.0,
      );
      if (pngBytes == null) return;
      final state = ref.read(psdEditorProvider);
      final saved = await PsdExportService.saveBinaryFile(
        bytes: pngBytes,
        suggestedName: PsdExportService.buildScopedExportName(
          base: 'banner',
          extension: 'png',
          tenantId: state.tenantId,
          docName: doc.fileName,
        ),
        allowedExtensions: const ['png'],
      );
      if (!mounted) return;
      final lang = ref.read(appLanguageProvider);
      showPsdExportToast(
        context,
        saved != null
            ? AppTranslations.pick(
                lang,
                en: 'PNG saved: $saved',
                mr: 'PNG जतन केले: $saved',
                hi: 'PNG सहेजा गया: $saved',
              )
            : AppTranslations.pick(
                lang,
                en: 'PNG export cancelled',
                mr: 'PNG एक्सपोर्ट रद्द केले',
                hi: 'PNG एक्सपोर्ट रद्द किया गया',
              ),
      );
    } finally {
      if (mounted) setState(() => _exportingFrame = false);
    }
  }

  Future<void> _handleExportPdf() async {
    final doc = ref.read(psdEditorProvider).document;
    if (doc == null) return;

    setState(() => _exportingFrame = true);
    await Future.delayed(const Duration(milliseconds: 60));
    try {
      final pngBytes = await PsdExportService.captureBoundaryPng(
        _canvasBoundaryKey,
        pixelRatio: 2.0,
      );
      if (pngBytes == null) return;
      final pdfBytes = await PsdExportService.buildPdfFromPng(
        pngBytes,
        width: doc.width,
        height: doc.height,
      );
      final state = ref.read(psdEditorProvider);
      final saved = await PsdExportService.saveBinaryFile(
        bytes: pdfBytes,
        suggestedName: PsdExportService.buildScopedExportName(
          base: 'banner',
          extension: 'pdf',
          tenantId: state.tenantId,
          docName: doc.fileName,
        ),
        allowedExtensions: const ['pdf'],
        allowPrintingFallbackOnPdf: true,
      );
      if (!mounted) return;
      final lang = ref.read(appLanguageProvider);
      showPsdExportToast(
        context,
        saved != null
            ? AppTranslations.pick(
                lang,
                en: 'PDF saved: $saved',
                mr: 'PDF जतन केले: $saved',
                hi: 'PDF सहेजा गया: $saved',
              )
            : AppTranslations.pick(
                lang,
                en: 'PDF export completed',
                mr: 'PDF एक्सपोर्ट पूर्ण झाले',
                hi: 'PDF एक्सपोर्ट पूर्ण हुआ',
              ),
      );
    } finally {
      if (mounted) setState(() => _exportingFrame = false);
    }
  }

  Future<void> _handleBulkGenerate() async {
    final doc = ref.read(psdEditorProvider).document;
    if (doc == null) return;

    await PsdBulkGenerateDialog.show(
      context,
      onGenerate: (jobs, onProgress) async {
        final notifier = ref.read(psdEditorProvider.notifier);
        setState(() => _exportingFrame = true);
        final zipEntries = <({String fileName, Uint8List bytes})>[];
        try {
          for (int i = 0; i < jobs.length; i++) {
            notifier.setBulkPreviewOverrides(jobs[i].overrides);
            await Future.delayed(const Duration(milliseconds: 120));
            final png = await PsdExportService.captureBoundaryPng(
              _canvasBoundaryKey,
              pixelRatio: 2.0,
            );
            if (png != null) {
              final pdf = await PsdExportService.buildPdfFromPng(
                png,
                width: doc.width,
                height: doc.height,
              );
              zipEntries.add((fileName: 'banner_${i + 1}.pdf', bytes: pdf));
            }
            onProgress((i + 1) / jobs.length);
          }
          notifier.setBulkPreviewOverrides(null);
          final zipBytes = PsdExportService.buildZipArchive(zipEntries);
          final zipName = PsdExportService.buildScopedExportName(
            base: 'banners',
            extension: 'zip',
            tenantId: ref.read(psdEditorProvider).tenantId,
            docName: doc.fileName,
          );
          final savedZipPath = await PsdExportService.saveBinaryFile(
            bytes: zipBytes,
            suggestedName: zipName,
            allowedExtensions: const ['zip'],
          );
          if (!mounted) return;
          final lang = ref.read(appLanguageProvider);
          final countStr = AppTranslations.formatDigits(zipEntries.length, lang);
          showPsdExportToast(
            context,
            savedZipPath != null
                ? AppTranslations.pick(
                    lang,
                    en: 'Generated $countStr banners: $savedZipPath',
                    mr: '$countStr बॅनर तयार केले: $savedZipPath',
                    hi: '$countStr बैनर तैयार किए गए: $savedZipPath',
                  )
                : AppTranslations.pick(
                    lang,
                    en: 'ZIP export cancelled',
                    mr: 'ZIP एक्सपोर्ट रद्द केले',
                    hi: 'ZIP एक्सपोर्ट रद्द किया गया',
                  ),
          );
        } finally {
          notifier.setBulkPreviewOverrides(null);
          if (mounted) setState(() => _exportingFrame = false);
        }
      },
    );
  }

  Future<void> _confirmClearDraft() async {
    final lang = ref.read(appLanguageProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppTranslations.pick(
            lang,
            en: 'Clear Saved PSD?',
            mr: 'जतन केलेला PSD साफ करायचा का?',
            hi: 'सहेजा गया PSD साफ़ करें?',
          ),
        ),
        content: Text(
          AppTranslations.pick(
            lang,
            en: 'This removes the active canvas and local draft so you can start over.',
            mr: 'यामुळे सक्रिय कॅनव्हास आणि स्थानिक मसुदा काढला जाईल व आपण नव्याने सुरू करू शकता.',
            hi: 'इससे सक्रिय कैनवास और स्थानीय ड्राफ्ट हट जाएगा ताकि आप फिर से शुरू कर सकें।',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              AppTranslations.pick(lang, en: 'Cancel', mr: 'रद्द करा', hi: 'रद्द करें'),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: Text(
              AppTranslations.pick(lang, en: 'Clear', mr: 'साफ करा', hi: 'साफ़ करें'),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(psdEditorProvider.notifier).clearSavedDocument();
    }
  }

  void _openMobileSheet(Widget child, String title) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.65,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 6),
              child: Row(
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final state = ref.watch(psdEditorProvider);
    final notifier = ref.read(psdEditorProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopLayout = constraints.maxWidth >= 960;

        return Column(
          children: [
            _EditorActionTopBar(
              lang: lang,
              hasDocument: state.document != null,
              isCompact: !isDesktopLayout,
              onUpload: _handleUploadPsdOrImage,
              onNewBlank: () => notifier.createBlankCanvas(),
              onExportPng: _handleExportPng,
              onExportPdf: _handleExportPdf,
              onBulkGenerate: _handleBulkGenerate,
            ),
            if (!isDesktopLayout)
              PsdToolStrip(
                activeTool: state.activeTool,
                canUndo: state.canUndo,
                canRedo: state.canRedo,
                axis: Axis.horizontal,
                onSelectTool: notifier.setActiveTool,
                onAddImage: _handleAddImageLayer,
                onAddText: () => notifier.addTextLayer(),
                onUndo: notifier.undo,
                onRedo: notifier.redo,
              ),
            Expanded(
              child: Stack(
                children: [
                  Row(
                    children: [
                      if (isDesktopLayout) ...[
                        PsdToolStrip(
                          activeTool: state.activeTool,
                          canUndo: state.canUndo,
                          canRedo: state.canRedo,
                          axis: Axis.vertical,
                          onSelectTool: notifier.setActiveTool,
                          onAddImage: _handleAddImageLayer,
                          onAddText: () => notifier.addTextLayer(),
                          onUndo: notifier.undo,
                          onRedo: notifier.redo,
                        ),
                        SizedBox(
                          width: _leftPanelWidth,
                          child: Container(
                            color: Colors.white,
                            child: PsdPropertiesPanel(
                              onReplaceImage: _handleReplaceLayerImage,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onHorizontalDragUpdate: (d) {
                            setState(() {
                              _leftPanelWidth =
                                  (_leftPanelWidth + d.delta.dx).clamp(210, 380);
                            });
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: Container(
                              width: 5,
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ],
                      Expanded(
                        child: state.document == null
                            ? _EmptyUploadCanvas(
                                lang: lang,
                                onUpload: _handleUploadPsdOrImage,
                                onCreateBlank: () =>
                                    notifier.createBlankCanvas(),
                              )
                            : PsdCanvasStage(
                                captureBoundaryKey: _canvasBoundaryKey,
                                document: state.document!,
                                layers: state.layers,
                                selectedLayerId: state.selectedLayerId,
                                hoveredLayerId: state.hoveredLayerId,
                                activeTool: state.activeTool,
                                scale: state.scale,
                                bulkPreviewOverrides:
                                    state.bulkPreviewOverrides,
                                exportingFrame: _exportingFrame,
                                onSelectLayer: notifier.selectLayer,
                                onMoveStart: (_) =>
                                    notifier.recordHistorySnapshot(),
                                onMoveDelta: (id, dx, dy) =>
                                    notifier.updateLayer(
                                  id,
                                  (l) => l.copyWith(
                                    left: l.left + dx,
                                    top: l.top + dy,
                                  ),
                                  recordHistory: false,
                                ),
                                onResize: (id, sx, sy) => notifier.updateLayer(
                                  id,
                                  (l) => l.copyWith(scaleX: sx, scaleY: sy),
                                  recordHistory: false,
                                ),
                                onRotate: (id, rad) => notifier.updateLayer(
                                  id,
                                  (l) => l.copyWith(rotation: rad),
                                  recordHistory: false,
                                ),
                                onStrokeStart: notifier.startStroke,
                                onStrokeUpdate: notifier.appendStrokePoint,
                                onZoomIn: notifier.zoomIn,
                                onZoomOut: notifier.zoomOut,
                                onZoomReset: () => notifier.setScale(1.0),
                                onClearDraft: _confirmClearDraft,
                              ),
                      ),
                      if (isDesktopLayout) ...[
                        GestureDetector(
                          onHorizontalDragUpdate: (d) {
                            setState(() {
                              _rightPanelWidth = (_rightPanelWidth - d.delta.dx)
                                  .clamp(220, 400);
                            });
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: Container(
                              width: 5,
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: _rightPanelWidth,
                          child: Container(
                            color: Colors.white,
                            child: PsdLayersPanel(
                              onAddImageLayer: _handleAddImageLayer,
                              onAddTextLayer: () => notifier.addTextLayer(),
                              onUploadFile: _handleUploadPsdOrImage,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Mobile floating bottom bar to open Properties & Layers sheets
                  if (!isDesktopLayout)
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: Row(
                        children: [
                          _MobileSheetPill(
                            icon: Icons.tune_rounded,
                            label: AppTranslations.pick(
                              lang,
                              en: 'Properties',
                              mr: 'गुणधर्म',
                              hi: 'गुण (Properties)',
                            ),
                            onTap: () => _openMobileSheet(
                              PsdPropertiesPanel(
                                onReplaceImage: _handleReplaceLayerImage,
                              ),
                              AppTranslations.pick(
                                lang,
                                en: 'Properties',
                                mr: 'गुणधर्म',
                                hi: 'गुण (Properties)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _MobileSheetPill(
                            icon: Icons.layers_rounded,
                            label: AppTranslations.pick(
                              lang,
                              en: 'Layers (${state.layers.length})',
                              mr: 'लेअर्स (${AppTranslations.formatDigits(state.layers.length, lang)})',
                              hi: 'लेयर्स (${AppTranslations.formatDigits(state.layers.length, lang)})',
                            ),
                            onTap: () => _openMobileSheet(
                              PsdLayersPanel(
                                onAddImageLayer: _handleAddImageLayer,
                                onAddTextLayer: () => notifier.addTextLayer(),
                                onUploadFile: _handleUploadPsdOrImage,
                              ),
                              AppTranslations.pick(
                                lang,
                                en: 'Layers',
                                mr: 'लेअर्स',
                                hi: 'लेयर्स',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (state.isParsing)
                    Container(
                      color: Colors.black.withValues(alpha: 0.35),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 18,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.5),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                AppTranslations.pick(
                                  lang,
                                  en: 'Extracting PSD Layers...',
                                  mr: 'PSD लेअर्स उघडत आहे...',
                                  hi: 'PSD लेयर्स निकाले जा रहे हैं...',
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EditorActionTopBar extends StatelessWidget {
  final String lang;
  final bool hasDocument;
  final bool isCompact;
  final VoidCallback onUpload;
  final VoidCallback onNewBlank;
  final VoidCallback onExportPng;
  final VoidCallback onExportPdf;
  final VoidCallback onBulkGenerate;

  const _EditorActionTopBar({
    required this.lang,
    required this.hasDocument,
    required this.isCompact,
    required this.onUpload,
    required this.onNewBlank,
    required this.onExportPng,
    required this.onExportPdf,
    required this.onBulkGenerate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            OutlinedButton.icon(
              onPressed: onUpload,
              icon: const Icon(Icons.upload_file_rounded, size: 16),
              label: Text(
                isCompact
                    ? AppTranslations.pick(
                        lang,
                        en: 'Open PSD',
                        mr: 'PSD उघडा',
                        hi: 'PSD खोलें',
                      )
                    : AppTranslations.pick(
                        lang,
                        en: 'Open PSD / Image',
                        mr: 'PSD / इमेज उघडा',
                        hi: 'PSD / इमेज खोलें',
                      ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: onNewBlank,
              icon: const Icon(Icons.add_box_outlined, size: 16),
              label: Text(
                isCompact
                    ? AppTranslations.pick(
                        lang,
                        en: 'Blank',
                        mr: 'रिकामे',
                        hi: 'रिक्त',
                      )
                    : AppTranslations.pick(
                        lang,
                        en: 'Blank Canvas',
                        mr: 'नवीन कॅनव्हास',
                        hi: 'नया कैनवास',
                      ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: hasDocument ? onExportPng : null,
              icon: const Icon(Icons.download_rounded, size: 16),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Export PNG',
                  mr: 'PNG सेव्ह करा',
                  hi: 'PNG एक्सपोर्ट करें',
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: hasDocument ? onExportPdf : null,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Export PDF',
                  mr: 'PDF सेव्ह करा',
                  hi: 'PDF एक्सपोर्ट करें',
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: hasDocument ? onBulkGenerate : null,
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: Text(
                AppTranslations.pick(
                  lang,
                  en: 'Bulk Generate',
                  mr: 'बल्क निर्मिती',
                  hi: 'बल्क जनरेट',
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyUploadCanvas extends StatelessWidget {
  final String lang;
  final VoidCallback onUpload;
  final VoidCallback onCreateBlank;

  const _EmptyUploadCanvas({
    required this.lang,
    required this.onUpload,
    required this.onCreateBlank,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF1F5F9),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.brandPrimary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cloud_upload_outlined,
                    size: 48,
                    color: AppColors.brandPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Upload a PSD or Image',
                    mr: 'PSD किंवा इमेज अपलोड करा',
                    hi: 'PSD या इमेज अपलोड करें',
                  ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppTranslations.pick(
                    lang,
                    en: 'Supports multi-layer .psd files as well as .png, .jpg, and .webp posters. Edit text, swap images, adjust filters, or bulk-generate PDF banners in ZIP.',
                    mr: 'मल्टी-लेअर .psd तसेच .png, .jpg आणि .webp पोस्टर्सना सपोर्ट करते. मजकूर बदला, फोटो जोडा, फिल्टर्स लावा किंवा एकाच वेळी ZIP मध्ये PDF बॅनर तयार करा.',
                    hi: 'मल्टी-लेयर .psd और .png, .jpg, .webp पोस्टर का समर्थन करता है। टेक्स्ट संपादित करें, फ़ोटो बदलें, फ़िल्टर लगाएं या ZIP में बल्क PDF बैनर बनाएं।',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: onUpload,
                      icon: const Icon(Icons.folder_open_rounded, size: 17),
                      label: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Select File',
                          mr: 'फाइल निवडा',
                          hi: 'फ़ाइल चुनें',
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brandPrimary,
                      ),
                    ),
                    OutlinedButton(
                      onPressed: onCreateBlank,
                      child: Text(
                        AppTranslations.pick(
                          lang,
                          en: 'Start Blank',
                          mr: 'रिकामे सुरू करा',
                          hi: 'खाली कैनवास शुरू करें',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileSheetPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MobileSheetPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppColors.brandPrimary),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
