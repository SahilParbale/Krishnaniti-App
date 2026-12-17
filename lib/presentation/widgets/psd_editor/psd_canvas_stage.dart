import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_translations.dart';
import '../../../data/models/psd_layer_model.dart';
import '../../providers/language_provider.dart';

/// Interactive canvas stage rendering all visible [PsdLayerModel] items with
/// blend modes, opacity, brightness/contrast/blur filters, freehand strokes,
/// interactive drag/resize/rotate selection handles, and zoom controls.
class PsdCanvasStage extends ConsumerStatefulWidget {
  final GlobalKey captureBoundaryKey;
  final PsdDocumentMetadata document;
  final List<PsdLayerModel> layers;
  final String? selectedLayerId;
  final String? hoveredLayerId;
  final PsdToolType activeTool;
  final double scale;
  final Map<String, String>? bulkPreviewOverrides;
  final bool exportingFrame;
  final ValueChanged<String?> onSelectLayer;
  final ValueChanged<String> onMoveStart;
  final void Function(String layerId, double dx, double dy) onMoveDelta;
  final void Function(String layerId, double scaleX, double scaleY) onResize;
  final void Function(String layerId, double rotation) onRotate;
  final void Function(String layerId, Offset localPoint) onStrokeStart;
  final void Function(String layerId, Offset localPoint) onStrokeUpdate;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomReset;
  final VoidCallback onClearDraft;

  const PsdCanvasStage({
    super.key,
    required this.captureBoundaryKey,
    required this.document,
    required this.layers,
    required this.selectedLayerId,
    required this.hoveredLayerId,
    required this.activeTool,
    required this.scale,
    required this.bulkPreviewOverrides,
    this.exportingFrame = false,
    required this.onSelectLayer,
    required this.onMoveStart,
    required this.onMoveDelta,
    required this.onResize,
    required this.onRotate,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onZoomReset,
    required this.onClearDraft,
  });

  @override
  ConsumerState<PsdCanvasStage> createState() => _PsdCanvasStageState();
}

class _PsdCanvasStageState extends ConsumerState<PsdCanvasStage> {
  final TransformationController _transformController =
      TransformationController();
  double _baseScaleX = 1.0;
  double _baseScaleY = 1.0;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Offset _toDocumentPoint(Offset localPos, double fitScale) {
    final s = fitScale * widget.scale;
    if (s <= 0) return localPos;
    return Offset(localPos.dx / s, localPos.dy / s);
  }

  PsdLayerModel? _selectedLayer() {
    if (widget.selectedLayerId == null) return null;
    for (final l in widget.layers) {
      if (l.uniqueId == widget.selectedLayerId) return l;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    return Container(
      color: const Color(0xFFE2E8F0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final docW = widget.document.width.toDouble().clamp(1.0, 20000.0);
          final docH = widget.document.height.toDouble().clamp(1.0, 20000.0);
          final availW = (constraints.maxWidth - 48).clamp(120.0, 5000.0);
          final availH = (constraints.maxHeight - 48).clamp(120.0, 5000.0);
          final fitScale = math.min(availW / docW, availH / docH).clamp(0.05, 1.5);
          final displayScale = fitScale * widget.scale;

          final canvasPixelW = docW * displayScale;
          final canvasPixelH = docH * displayScale;

          return Stack(
            children: [
              // Interactive pan/zoom canvas viewport
              InteractiveViewer(
                transformationController: _transformController,
                minScale: 0.4,
                maxScale: 5.0,
                boundaryMargin: const EdgeInsets.all(240),
                panEnabled: widget.activeTool != PsdToolType.brush &&
                    widget.activeTool != PsdToolType.eraser,
                child: Center(
                  child: Container(
                    width: canvasPixelW,
                    height: canvasPixelH,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Subtle transparency checkerboard behind artwork
                        Positioned.fill(
                          child: CustomPaint(painter: _CheckerboardPainter()),
                        ),

                        // Captured artwork subtree (clean, no chrome)
                        Positioned.fill(
                          child: FittedBox(
                            fit: BoxFit.fill,
                            child: RepaintBoundary(
                              key: widget.captureBoundaryKey,
                              child: SizedBox(
                                width: docW,
                                height: docH,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTapDown: (_) => widget.onSelectLayer(null),
                                  child: Stack(
                                    clipBehavior: Clip.hardEdge,
                                    children: [
                                      for (final layer
                                          in widget.layers.reversed)
                                        if (!layer.hidden)
                                          _LayerNode(
                                            layer: layer,
                                            isSelected:
                                                widget.selectedLayerId ==
                                                    layer.uniqueId,
                                            activeTool: widget.activeTool,
                                            bulkOverrideText: widget
                                                .bulkPreviewOverrides?[
                                                    layer.uniqueId],
                                            onTap: () {
                                              if (widget.activeTool !=
                                                      PsdToolType.brush &&
                                                  widget.activeTool !=
                                                      PsdToolType.eraser) {
                                                widget.onSelectLayer(
                                                    layer.uniqueId);
                                              }
                                            },
                                            onDragStart: () =>
                                                widget.onMoveStart(
                                                    layer.uniqueId),
                                            onDragDelta: (dx, dy) =>
                                                widget.onMoveDelta(
                                                    layer.uniqueId, dx, dy),
                                          ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Freehand Brush / Eraser pointer overlay over canvas
                        if (widget.activeTool == PsdToolType.brush ||
                            widget.activeTool == PsdToolType.eraser)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (details) {
                                final sel = _selectedLayer();
                                if (sel == null) return;
                                final docPt = _toDocumentPoint(
                                  details.localPosition,
                                  fitScale,
                                );
                                widget.onStrokeStart(
                                  sel.uniqueId,
                                  Offset(
                                    (docPt.dx - sel.left) /
                                        sel.scaleX.clamp(0.05, 20.0),
                                    (docPt.dy - sel.top) /
                                        sel.scaleY.clamp(0.05, 20.0),
                                  ),
                                );
                              },
                              onPanUpdate: (details) {
                                final sel = _selectedLayer();
                                if (sel == null) return;
                                final docPt = _toDocumentPoint(
                                  details.localPosition,
                                  fitScale,
                                );
                                widget.onStrokeUpdate(
                                  sel.uniqueId,
                                  Offset(
                                    (docPt.dx - sel.left) /
                                        sel.scaleX.clamp(0.05, 20.0),
                                    (docPt.dy - sel.top) /
                                        sel.scaleY.clamp(0.05, 20.0),
                                  ),
                                );
                              },
                            ),
                          ),

                        // Hovered Layer highlight outline
                        if (!widget.exportingFrame &&
                            widget.hoveredLayerId != null)
                          ..._buildHoverOverlay(displayScale),

                        // Selected Layer transform box + corner handles
                        if (!widget.exportingFrame &&
                            widget.selectedLayerId != null &&
                            widget.activeTool == PsdToolType.select)
                          ..._buildSelectionOverlay(displayScale),
                      ],
                    ),
                  ),
                ),
              ),

              // Floating Clear Saved PSD pill (top right)
              if (!widget.exportingFrame)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Material(
                    color: Colors.white,
                    elevation: 2,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: widget.onClearDraft,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: Color(0xFFDC2626),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppTranslations.pick(
                                lang,
                                en: 'Clear PSD',
                                mr: 'PSD साफ करा',
                                hi: 'PSD साफ़ करें',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating Zoom Controls (bottom right)
              if (!widget.exportingFrame)
                Positioned(
                  bottom: 14,
                  right: 14,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: AppTranslations.pick(
                            lang,
                            en: 'Zoom Out',
                            mr: 'लहान करा',
                            hi: 'ज़ूम आउट',
                          ),
                          onPressed: widget.onZoomOut,
                          icon: const Icon(Icons.zoom_out_rounded, size: 18),
                          color: const Color(0xFF334155),
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            _transformController.value = Matrix4.identity();
                            widget.onZoomReset();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '${AppTranslations.formatDigits((widget.scale * 100).round(), lang)}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: AppTranslations.pick(
                            lang,
                            en: 'Zoom In',
                            mr: 'मोठे करा',
                            hi: 'ज़ूम इन',
                          ),
                          onPressed: widget.onZoomIn,
                          icon: const Icon(Icons.zoom_in_rounded, size: 18),
                          color: const Color(0xFF334155),
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildHoverOverlay(double displayScale) {
    PsdLayerModel? hl;
    for (final l in widget.layers) {
      if (l.uniqueId == widget.hoveredLayerId && !l.hidden) {
        hl = l;
        break;
      }
    }
    if (hl == null) return const [];
    final x = hl.left * displayScale;
    final y = hl.top * displayScale;
    final w = (hl.width * hl.scaleX) * displayScale;
    final h = (hl.height * hl.scaleY) * displayScale;

    return [
      Positioned(
        left: x,
        top: y,
        width: w.clamp(12.0, 10000.0),
        height: h.clamp(12.0, 10000.0),
        child: IgnorePointer(
          child: Transform.rotate(
            angle: hl.rotation,
            alignment: Alignment.topLeft,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: const Color(0xFF0284C7),
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildSelectionOverlay(double displayScale) {
    final sel = _selectedLayer();
    if (sel == null || sel.hidden) return const [];
    final x = sel.left * displayScale;
    final y = sel.top * displayScale;
    final w = (sel.width * sel.scaleX * displayScale).clamp(24.0, 10000.0);
    final h = (sel.height * sel.scaleY * displayScale).clamp(24.0, 10000.0);

    return [
      Positioned(
        left: x,
        top: y,
        width: w,
        height: h,
        child: Transform.rotate(
          angle: sel.rotation,
          alignment: Alignment.topLeft,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: const Color(0xFF0284C7),
                        width: 1.8,
                      ),
                    ),
                  ),
                ),
              ),
              // Bottom-right scale handle
              Positioned(
                right: -6,
                bottom: -6,
                child: GestureDetector(
                  onPanStart: (_) {
                    _baseScaleX = sel.scaleX;
                    _baseScaleY = sel.scaleY;
                    widget.onMoveStart(sel.uniqueId);
                  },
                  onPanUpdate: (details) {
                    final dxDoc = details.delta.dx / displayScale;
                    final dyDoc = details.delta.dy / displayScale;
                    final nextW = (sel.width * _baseScaleX + dxDoc).clamp(
                      16.0,
                      12000.0,
                    );
                    final nextH = (sel.height * _baseScaleY + dyDoc).clamp(
                      16.0,
                      12000.0,
                    );
                    _baseScaleX = nextW / sel.width.clamp(1.0, 12000.0);
                    _baseScaleY = nextH / sel.height.clamp(1.0, 12000.0);
                    widget.onResize(sel.uniqueId, _baseScaleX, _baseScaleY);
                  },
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0284C7),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
              // Top-center rotation handle
              Positioned(
                top: -26,
                left: (w / 2) - 10,
                child: GestureDetector(
                  onPanStart: (_) => widget.onMoveStart(sel.uniqueId),
                  onPanUpdate: (details) {
                    widget.onRotate(
                      sel.uniqueId,
                      sel.rotation + (details.delta.dx * 0.015),
                    );
                  },
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0284C7),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.rotate_right_rounded,
                      size: 12,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}

class _LayerNode extends StatelessWidget {
  final PsdLayerModel layer;
  final bool isSelected;
  final PsdToolType activeTool;
  final String? bulkOverrideText;
  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final void Function(double dx, double dy) onDragDelta;

  const _LayerNode({
    required this.layer,
    required this.isSelected,
    required this.activeTool,
    required this.bulkOverrideText,
    required this.onTap,
    required this.onDragStart,
    required this.onDragDelta,
  });

  @override
  Widget build(BuildContext context) {
    final canDrag =
        activeTool == PsdToolType.move || activeTool == PsdToolType.select;

    final effectiveText = bulkOverrideText ??
        (layer.hasTextOverride ? layer.editableText! : null);
    final showTextWidget =
        effectiveText != null || (layer.imageBytes == null && layer.isTextLayer);

    Widget content;
    if (showTextWidget) {
      content = SizedBox(
        width: layer.width.clamp(16.0, 10000.0),
        child: Text(
          effectiveText ?? layer.effectiveText,
          style: TextStyle(
            fontSize: layer.effectiveFontSize,
            color: layer.effectiveColor,
            fontFamily: layer.effectiveFontFamily == 'Sans Serif'
                ? null
                : layer.effectiveFontFamily,
            fontWeight:
                layer.effectiveBold ? FontWeight.w700 : FontWeight.w500,
            fontStyle:
                layer.effectiveItalic ? FontStyle.italic : FontStyle.normal,
            height: 1.2,
          ),
        ),
      );
    } else if (layer.imageBytes != null) {
      Widget img = Image.memory(
        layer.imageBytes!,
        width: layer.width,
        height: layer.height,
        fit: BoxFit.fill,
        gaplessPlayback: true,
      );

      if (layer.brightness != 0 || layer.contrast != 0) {
        img = ColorFiltered(
          colorFilter: ColorFilter.matrix(
            _buildBrightnessContrastMatrix(layer.brightness, layer.contrast),
          ),
          child: img,
        );
      }
      if (layer.blur > 0.1) {
        img = ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: layer.blur,
            sigmaY: layer.blur,
          ),
          child: img,
        );
      }
      content = img;
    } else {
      content = const SizedBox.shrink();
    }

    // Layer base content + freehand brush/eraser strokes wrapped together so
    // BlendMode.clear inside the strokes erases only this layer's pixels.
    final layeredVisual = SizedBox(
      width: layer.width.clamp(1.0, 20000.0),
      height: layer.height.clamp(1.0, 20000.0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          if (layer.strokes.isNotEmpty)
            Positioned.fill(
              child: CustomPaint(
                painter: _StrokeLayerPainter(layer.strokes),
              ),
            ),
        ],
      ),
    );

    return Positioned(
      left: layer.left,
      top: layer.top,
      child: Transform(
        alignment: Alignment.topLeft,
        transform: Matrix4.identity()
          ..rotateZ(layer.rotation)
          ..scaleByDouble(layer.scaleX, layer.scaleY, 1.0, 1.0),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onTap,
          onPanStart: canDrag
              ? (_) {
                  onTap();
                  onDragStart();
                }
              : null,
          onPanUpdate:
              canDrag ? (d) => onDragDelta(d.delta.dx, d.delta.dy) : null,
          child: _BlendModeLayer(
            blendMode: layer.blendMode.flutterBlendMode,
            opacity: layer.opacity,
            child: layeredVisual,
          ),
        ),
      ),
    );
  }

  /// 5x4 color matrix applying brightness (`-1..1`) and contrast (`-100..100`).
  static List<double> _buildBrightnessContrastMatrix(
    double brightness,
    double contrast,
  ) {
    final c = ((100.0 + contrast) / 100.0).clamp(0.0, 4.0);
    final b = brightness * 255.0;
    final t = 128.0 * (1.0 - c) + b;
    return [
      c, 0, 0, 0, t,
      0, c, 0, 0, t,
      0, 0, c, 0, t,
      0, 0, 0, 1, 0,
    ];
  }
}

/// Applies true Photoshop-style [BlendMode] and [opacity] to any layer subtree
/// using `canvas.saveLayer`.
class _BlendModeLayer extends SingleChildRenderObjectWidget {
  final BlendMode blendMode;
  final double opacity;

  const _BlendModeLayer({
    required this.blendMode,
    required this.opacity,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderBlendModeLayer(blendMode: blendMode, opacity: opacity);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBlendModeLayer renderObject,
  ) {
    renderObject
      ..blendMode = blendMode
      ..opacity = opacity;
  }
}

class _RenderBlendModeLayer extends RenderProxyBox {
  BlendMode _blendMode;
  double _opacity;

  _RenderBlendModeLayer({
    required BlendMode blendMode,
    required double opacity,
  })  : _blendMode = blendMode,
        _opacity = opacity;

  set blendMode(BlendMode value) {
    if (_blendMode == value) return;
    _blendMode = value;
    markNeedsPaint();
  }

  set opacity(double value) {
    if (_opacity == value) return;
    _opacity = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing =>
      _blendMode != BlendMode.srcOver || _opacity < 1.0;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_blendMode == BlendMode.srcOver && _opacity >= 1.0) {
      super.paint(context, offset);
      return;
    }
    final paint = Paint()
      ..blendMode = _blendMode
      ..color = Color.fromRGBO(255, 255, 255, _opacity.clamp(0.0, 1.0));
    context.canvas.saveLayer(offset & size, paint);
    super.paint(context, offset);
    context.canvas.restore();
  }
}

class _StrokeLayerPainter extends CustomPainter {
  final List<PsdStroke> strokes;
  const _StrokeLayerPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.size
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = stroke.isEraser ? Colors.transparent : stroke.color
        ..blendMode =
            stroke.isEraser ? BlendMode.clear : BlendMode.srcOver;

      if (stroke.points.length == 1) {
        canvas.drawCircle(
          stroke.points.first,
          stroke.size / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final path = Path()
          ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
        for (int i = 1; i < stroke.points.length; i++) {
          path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StrokeLayerPainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}

class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 12.0;
    final light = Paint()..color = const Color(0xFFFFFFFF);
    final dark = Paint()..color = const Color(0xFFF1F5F9);
    canvas.drawRect(Offset.zero & size, light);
    final cols = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if ((r + c).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell, cell),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
