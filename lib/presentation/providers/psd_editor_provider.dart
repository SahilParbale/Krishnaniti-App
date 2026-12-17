import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/psd_parser_service.dart';
import '../../core/services/supabase_service.dart';
import '../../data/models/psd_layer_model.dart';
import 'auth_provider.dart';
import 'tenant_provider.dart';

/// Immutable UI & document state for the PSD & Banner Editor, isolated per [tenantId].
class PsdEditorState {
  final String tenantId;
  final PsdDocumentMetadata? document;
  final List<PsdLayerModel> layers;
  final String? selectedLayerId;
  final String? hoveredLayerId;
  final PsdToolType activeTool;
  final double scale;
  final Color brushColor;
  final double brushSize;
  final bool isParsing;
  final List<List<PsdLayerModel>> undoStack;
  final List<List<PsdLayerModel>> redoStack;
  final Map<String, String>? bulkPreviewOverrides;
  final String? errorMessage;

  const PsdEditorState({
    this.tenantId = 'default',
    this.document,
    this.layers = const [],
    this.selectedLayerId,
    this.hoveredLayerId,
    this.activeTool = PsdToolType.select,
    this.scale = 1.0,
    this.brushColor = const Color(0xFF0284C7),
    this.brushSize = 10.0,
    this.isParsing = false,
    this.undoStack = const [],
    this.redoStack = const [],
    this.bulkPreviewOverrides,
    this.errorMessage,
  });

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  PsdLayerModel? get selectedLayer {
    if (selectedLayerId == null) return null;
    for (final l in layers) {
      if (l.uniqueId == selectedLayerId) return l;
    }
    return null;
  }

  PsdEditorState copyWith({
    String? tenantId,
    PsdDocumentMetadata? document,
    bool clearDocument = false,
    List<PsdLayerModel>? layers,
    String? selectedLayerId,
    bool clearSelectedLayer = false,
    String? hoveredLayerId,
    bool clearHoveredLayer = false,
    PsdToolType? activeTool,
    double? scale,
    Color? brushColor,
    double? brushSize,
    bool? isParsing,
    List<List<PsdLayerModel>>? undoStack,
    List<List<PsdLayerModel>>? redoStack,
    Map<String, String>? bulkPreviewOverrides,
    bool clearBulkPreview = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PsdEditorState(
      tenantId: tenantId ?? this.tenantId,
      document: clearDocument ? null : (document ?? this.document),
      layers: layers ?? this.layers,
      selectedLayerId: clearSelectedLayer
          ? null
          : (selectedLayerId ?? this.selectedLayerId),
      hoveredLayerId: clearHoveredLayer
          ? null
          : (hoveredLayerId ?? this.hoveredLayerId),
      activeTool: activeTool ?? this.activeTool,
      scale: scale ?? this.scale,
      brushColor: brushColor ?? this.brushColor,
      brushSize: brushSize ?? this.brushSize,
      isParsing: isParsing ?? this.isParsing,
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
      bulkPreviewOverrides: clearBulkPreview
          ? null
          : (bulkPreviewOverrides ?? this.bulkPreviewOverrides),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages document loading, tenant-isolated layer stack mutations,
/// 50-step Undo/Redo history, freehand drawing strokes, and per-tenant persistence.
class PsdEditorNotifier extends Notifier<PsdEditorState> {
  static const int _maxHistory = 50;
  Timer? _persistTimer;

  @override
  PsdEditorState build() {
    ref.onDispose(() => _persistTimer?.cancel());

    final tenantModel = ref.watch(tenantProvider).tenant;
    final userTenant = ref.watch(currentUserProvider)?.tenantId;
    final rawTenant = tenantModel?.id ??
        userTenant ??
        SupabaseService.instance.activeTenantId ??
        'default';
    final scopedTenant = PsdParserService.sanitizeTenantKey(rawTenant);

    Future.microtask(() => restoreSavedWorkspace(scopedTenant));
    return PsdEditorState(tenantId: scopedTenant);
  }

  Future<void> restoreSavedWorkspace(String expectedTenant) async {
    final activeTenantRaw = ref.read(tenantProvider).tenant?.id ??
        ref.read(currentUserProvider)?.tenantId ??
        SupabaseService.instance.activeTenantId ??
        expectedTenant;
    final restored =
        await PsdParserService.loadTenantWorkspace(activeTenantRaw);
    if (!ref.mounted) return;
    if (restored == null) return;
    if (state.tenantId != expectedTenant) return;
    if (state.document != null) return;

    state = PsdEditorState(
      tenantId: expectedTenant,
      document: restored.document,
      layers: restored.layers,
      selectedLayerId:
          restored.layers.isNotEmpty ? restored.layers.first.uniqueId : null,
      activeTool: restored.activeTool,
      scale: restored.scale,
    );
  }

  void _scheduleWorkspaceSave() {
    final doc = state.document;
    if (doc == null) return;
    final snapshotTenant = state.tenantId;
    final rawTenant = ref.read(tenantProvider).tenant?.id ??
        ref.read(currentUserProvider)?.tenantId ??
        SupabaseService.instance.activeTenantId ??
        snapshotTenant;
    final snapshotLayers = state.layers;
    final snapshotTool = state.activeTool;
    final snapshotScale = state.scale;

    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 350), () async {
      await PsdParserService.saveTenantWorkspace(
        rawTenant,
        document: doc,
        layers: snapshotLayers,
        activeTool: snapshotTool,
        scale: snapshotScale,
      );
    });
  }

  Future<bool> loadFromBytes(
    Uint8List bytes, {
    required String fileName,
    bool persistDraft = true,
  }) async {
    final activeTenant = state.tenantId;
    state = state.copyWith(isParsing: true, clearError: true);
    try {
      final parsed = await PsdParserService.parseBytes(
        bytes,
        fileName: fileName,
        tenantId: activeTenant,
      );
      if (!ref.mounted || state.tenantId != activeTenant) return false;

      if (persistDraft) {
        await PsdParserService.saveTenantWorkspace(
          activeTenant,
          document: parsed.metadata,
          layers: parsed.layers,
        );
      }
      if (!ref.mounted) return false;
      state = PsdEditorState(
        tenantId: activeTenant,
        document: parsed.metadata,
        layers: parsed.layers,
        selectedLayerId:
            parsed.layers.isNotEmpty ? parsed.layers.first.uniqueId : null,
        activeTool: PsdToolType.select,
        scale: 1.0,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isParsing: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  /// Creates an empty blank banner canvas scoped to the current tenant.
  void createBlankCanvas({int width = 1080, int height = 1080}) {
    final safeW = width.clamp(1, PsdParserService.maxCanvasDimension);
    final safeH = height.clamp(1, PsdParserService.maxCanvasDimension);
    final id = 'layer-${state.tenantId}-title-${DateTime.now().microsecondsSinceEpoch}';
    state = PsdEditorState(
      tenantId: state.tenantId,
      document: PsdDocumentMetadata(
        tenantId: state.tenantId,
        width: safeW,
        height: safeH,
        colorMode: 'RGB',
        fileName: 'new_banner.psd',
      ),
      layers: [
        PsdLayerModel(
          uniqueId: id,
          name: 'Headline Text',
          left: (safeW * 0.11).clamp(0.0, safeW.toDouble()),
          top: (safeH * 0.13).clamp(0.0, safeH.toDouble()),
          width: (safeW * 0.78).clamp(120.0, safeW.toDouble()),
          height: 120,
          textData: const PsdTextData(
            originalText: 'Ward 12 Development Update',
            fontSize: 56,
            colorValue: 0xFF0F172A,
            isBold: true,
          ),
          editableText: 'Ward 12 Development Update',
          editableFontSize: 56,
          editableColorValue: 0xFF0F172A,
          editableBold: true,
        ),
      ],
      selectedLayerId: id,
      activeTool: PsdToolType.select,
      scale: 1.0,
    );
    _scheduleWorkspaceSave();
  }

  Future<void> clearSavedDocument() async {
    _persistTimer?.cancel();
    final activeTenant = state.tenantId;
    await PsdParserService.clearTenantWorkspace(activeTenant);
    state = PsdEditorState(tenantId: activeTenant);
  }

  void _commitLayers(
    List<PsdLayerModel> nextLayers, {
    String? selectedLayerId,
    bool clearSelected = false,
  }) {
    final nextUndo = [...state.undoStack, state.layers];
    if (nextUndo.length > _maxHistory) {
      nextUndo.removeAt(0);
    }
    state = state.copyWith(
      layers: nextLayers,
      undoStack: nextUndo,
      redoStack: const [],
      selectedLayerId: selectedLayerId,
      clearSelectedLayer: clearSelected,
    );
    _scheduleWorkspaceSave();
  }

  void undo() {
    if (!state.canUndo) return;
    final nextUndo = [...state.undoStack];
    final previous = nextUndo.removeLast();
    final nextRedo = [...state.redoStack, state.layers];
    if (nextRedo.length > _maxHistory) {
      nextRedo.removeAt(0);
    }
    state = state.copyWith(
      layers: previous,
      undoStack: nextUndo,
      redoStack: nextRedo,
    );
  }

  void redo() {
    if (!state.canRedo) return;
    final nextRedo = [...state.redoStack];
    final next = nextRedo.removeLast();
    final nextUndo = [...state.undoStack, state.layers];
    if (nextUndo.length > _maxHistory) {
      nextUndo.removeAt(0);
    }
    state = state.copyWith(
      layers: next,
      undoStack: nextUndo,
      redoStack: nextRedo,
    );
  }

  void setActiveTool(PsdToolType tool) {
    state = state.copyWith(activeTool: tool);
  }

  void setScale(double scale) {
    state = state.copyWith(scale: scale.clamp(0.15, 4.0));
  }

  void zoomIn() => setScale(state.scale * 1.2);
  void zoomOut() => setScale(state.scale / 1.2);

  void selectLayer(String? uniqueId) {
    state = state.copyWith(
      selectedLayerId: uniqueId,
      clearSelectedLayer: uniqueId == null,
    );
  }

  void setHoveredLayer(String? uniqueId) {
    if (state.hoveredLayerId == uniqueId) return;
    state = state.copyWith(
      hoveredLayerId: uniqueId,
      clearHoveredLayer: uniqueId == null,
    );
  }

  void setBrushColor(Color color) {
    state = state.copyWith(brushColor: color);
  }

  void setBrushSize(double size) {
    state = state.copyWith(brushSize: size.clamp(1.0, 100.0));
  }

  void setBulkPreviewOverrides(Map<String, String>? overrides) {
    state = state.copyWith(
      bulkPreviewOverrides: overrides,
      clearBulkPreview: overrides == null,
    );
  }

  void toggleLayerVisibility(int index) {
    if (index < 0 || index >= state.layers.length) return;
    final updated = [...state.layers];
    updated[index] = updated[index].copyWith(hidden: !updated[index].hidden);
    _commitLayers(updated);
  }

  void reorderLayer(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.layers.length) return;
    final updated = [...state.layers];
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (newIndex < 0 || newIndex >= updated.length || newIndex == oldIndex) {
      return;
    }
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    _commitLayers(updated);
  }

  void duplicateLayer(String uniqueId) {
    final idx = state.layers.indexWhere((l) => l.uniqueId == uniqueId);
    if (idx == -1) return;
    final source = state.layers[idx];
    final copyId = 'layer-copy-${DateTime.now().microsecondsSinceEpoch}';
    final copy = source.copyWith(
      uniqueId: copyId,
      name: '${source.name} Copy',
      left: source.left + 24,
      top: source.top + 24,
    );
    final updated = [...state.layers]..insert(idx, copy);
    _commitLayers(updated, selectedLayerId: copyId);
  }

  void deleteLayer(String uniqueId) {
    final updated = state.layers.where((l) => l.uniqueId != uniqueId).toList();
    final clearSel = state.selectedLayerId == uniqueId;
    _commitLayers(
      updated,
      clearSelected: clearSel,
    );
  }

  void addTextLayer({String initialText = 'New Text Layer'}) {
    final doc = state.document;
    if (doc == null) {
      createBlankCanvas();
    }
    final currentDoc = state.document!;
    final id = 'layer-text-${DateTime.now().microsecondsSinceEpoch}';
    final w = (currentDoc.width * 0.65).clamp(220.0, 900.0);
    const h = 110.0;
    final layer = PsdLayerModel(
      uniqueId: id,
      name: initialText,
      left: (currentDoc.width - w) / 2,
      top: (currentDoc.height - h) / 2,
      width: w,
      height: h,
      textData: PsdTextData(
        originalText: initialText,
        fontSize: 48,
        colorValue: 0xFF0F172A,
        isBold: true,
      ),
      editableText: initialText,
      editableFontSize: 48,
      editableColorValue: 0xFF0F172A,
      editableBold: true,
    );
    _commitLayers(
      [layer, ...state.layers],
      selectedLayerId: id,
    );
  }

  void addImageLayer({
    required Uint8List pngBytes,
    required int width,
    required int height,
    required String name,
  }) {
    if (state.layers.length >= PsdParserService.maxLayerCount) {
      state = state.copyWith(
        errorMessage: 'Layer limit (${PsdParserService.maxLayerCount}) reached.',
      );
      return;
    }
    final activeTenant = state.tenantId;
    final currentDoc = state.document;
    if (currentDoc == null) {
      state = state.copyWith(
        document: PsdDocumentMetadata(
          tenantId: activeTenant,
          width: width,
          height: height,
          fileName: name,
        ),
      );
    }
    final docW = (state.document?.width ?? width).toDouble();
    final docH = (state.document?.height ?? height).toDouble();
    final id = 'layer-$activeTenant-img-${DateTime.now().microsecondsSinceEpoch}';
    final assetId =
        PsdParserService.generateImmutableAssetId(name, tenantId: activeTenant);
    final layer = PsdLayerModel(
      uniqueId: id,
      name: name,
      imageBytes: pngBytes,
      assetId: assetId,
      left: (docW - width) / 2,
      top: (docH - height) / 2,
      width: width.toDouble(),
      height: height.toDouble(),
    );
    _commitLayers(
      [layer, ...state.layers],
      selectedLayerId: id,
    );
    unawaited(
      PsdParserService.uploadLayerAssetToCloud(
        tenantId: activeTenant,
        pngBytes: pngBytes,
        assetId: assetId,
      ).then((cloudPath) {
        if (cloudPath == null || state.tenantId != activeTenant) return;
        updateLayer(
          id,
          (l) => l.copyWith(storagePath: cloudPath),
          recordHistory: false,
        );
      }),
    );
  }

  void replaceLayerImage(
    String uniqueId, {
    required Uint8List pngBytes,
    required int width,
    required int height,
  }) {
    final activeTenant = state.tenantId;
    final nextAssetId = PsdParserService.generateImmutableAssetId(
      'replaced_$uniqueId.png',
      tenantId: activeTenant,
    );
    final updated = state.layers
        .map((l) => l.uniqueId == uniqueId
            ? l.copyWith(
                imageBytes: pngBytes,
                assetId: nextAssetId,
                width: width.toDouble(),
                height: height.toDouble(),
              )
            : l)
        .toList();
    _commitLayers(updated);
    unawaited(
      PsdParserService.uploadLayerAssetToCloud(
        tenantId: activeTenant,
        pngBytes: pngBytes,
        assetId: nextAssetId,
      ).then((cloudPath) {
        if (cloudPath == null || state.tenantId != activeTenant) return;
        updateLayer(
          uniqueId,
          (l) => l.copyWith(storagePath: cloudPath),
          recordHistory: false,
        );
      }),
    );
  }

  void updateLayer(
    String uniqueId,
    PsdLayerModel Function(PsdLayerModel current) transform, {
    bool recordHistory = true,
  }) {
    final updated = state.layers
        .map((l) => l.uniqueId == uniqueId ? transform(l) : l)
        .toList();
    if (recordHistory) {
      _commitLayers(updated);
    } else {
      state = state.copyWith(layers: updated);
      _scheduleWorkspaceSave();
    }
  }

  void recordHistorySnapshot() {
    final nextUndo = [...state.undoStack, state.layers];
    if (nextUndo.length > _maxHistory) {
      nextUndo.removeAt(0);
    }
    state = state.copyWith(undoStack: nextUndo, redoStack: const []);
    _scheduleWorkspaceSave();
  }

  void startStroke(String layerId, ui.Offset localPoint) {
    final isEraser = state.activeTool == PsdToolType.eraser;
    recordHistorySnapshot();
    final stroke = PsdStroke(
      isEraser: isEraser,
      colorValue: state.brushColor.toARGB32(),
      size: state.brushSize,
      points: [localPoint],
    );
    updateLayer(
      layerId,
      (l) => l.copyWith(strokes: [...l.strokes, stroke]),
      recordHistory: false,
    );
  }

  void appendStrokePoint(String layerId, ui.Offset localPoint) {
    updateLayer(
      layerId,
      (l) {
        if (l.strokes.isEmpty) return l;
        final list = [...l.strokes];
        final last = list.removeLast();
        list.add(last.copyWith(points: [...last.points, localPoint]));
        return l.copyWith(strokes: list);
      },
      recordHistory: false,
    );
  }
}

final psdEditorProvider =
    NotifierProvider<PsdEditorNotifier, PsdEditorState>(PsdEditorNotifier.new);
