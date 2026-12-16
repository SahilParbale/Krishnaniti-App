import 'dart:typed_data';
import 'dart:ui' as ui;

/// Available interactive tools on the PSD Editor canvas.
enum PsdToolType {
  select,
  move,
  text,
  brush,
  eraser,
}

/// Supported layer blend modes matching PSD & Flutter Canvas compositing.
enum PsdCanvasBlendMode {
  normal('Normal', ui.BlendMode.srcOver),
  multiply('Multiply', ui.BlendMode.multiply),
  screen('Screen', ui.BlendMode.screen),
  overlay('Overlay', ui.BlendMode.overlay),
  darken('Darken', ui.BlendMode.darken),
  lighten('Lighten', ui.BlendMode.lighten),
  colorDodge('Color Dodge', ui.BlendMode.colorDodge),
  colorBurn('Color Burn', ui.BlendMode.colorBurn),
  hardLight('Hard Light', ui.BlendMode.hardLight),
  softLight('Soft Light', ui.BlendMode.softLight),
  difference('Difference', ui.BlendMode.difference),
  exclusion('Exclusion', ui.BlendMode.exclusion),
  hue('Hue', ui.BlendMode.hue),
  saturation('Saturation', ui.BlendMode.saturation),
  color('Color', ui.BlendMode.color),
  luminosity('Luminosity', ui.BlendMode.luminosity);

  final String displayLabel;
  final ui.BlendMode flutterBlendMode;

  const PsdCanvasBlendMode(this.displayLabel, this.flutterBlendMode);

  /// Returns a localized display label for English (`en`), Marathi (`mr`), or Hindi (`hi`).
  String localizedLabel(String lang) {
    if (lang == 'mr') {
      switch (this) {
        case PsdCanvasBlendMode.normal:
          return 'सामान्य (Normal)';
        case PsdCanvasBlendMode.multiply:
          return 'मल्टिप्लाय (Multiply)';
        case PsdCanvasBlendMode.screen:
          return 'स्क्रीन (Screen)';
        case PsdCanvasBlendMode.overlay:
          return 'ओव्हरले (Overlay)';
        case PsdCanvasBlendMode.darken:
          return 'गडद (Darken)';
        case PsdCanvasBlendMode.lighten:
          return 'उजळ (Lighten)';
        case PsdCanvasBlendMode.colorDodge:
          return 'कलर डॉज (Color Dodge)';
        case PsdCanvasBlendMode.colorBurn:
          return 'कलर बर्न (Color Burn)';
        case PsdCanvasBlendMode.hardLight:
          return 'हार्ड लाइट (Hard Light)';
        case PsdCanvasBlendMode.softLight:
          return 'सॉफ्ट लाइट (Soft Light)';
        case PsdCanvasBlendMode.difference:
          return 'फरक (Difference)';
        case PsdCanvasBlendMode.exclusion:
          return 'एक्सक्लूजन (Exclusion)';
        case PsdCanvasBlendMode.hue:
          return 'रंगछटा (Hue)';
        case PsdCanvasBlendMode.saturation:
          return 'संपृक्तता (Saturation)';
        case PsdCanvasBlendMode.color:
          return 'रंग (Color)';
        case PsdCanvasBlendMode.luminosity:
          return 'तेजस्विता (Luminosity)';
      }
    }
    if (lang == 'hi') {
      switch (this) {
        case PsdCanvasBlendMode.normal:
          return 'सामान्य (Normal)';
        case PsdCanvasBlendMode.multiply:
          return 'मल्टीप्लाई (Multiply)';
        case PsdCanvasBlendMode.screen:
          return 'स्क्रीन (Screen)';
        case PsdCanvasBlendMode.overlay:
          return 'ओवरले (Overlay)';
        case PsdCanvasBlendMode.darken:
          return 'डार्कन (Darken)';
        case PsdCanvasBlendMode.lighten:
          return 'लाइटन (Lighten)';
        case PsdCanvasBlendMode.colorDodge:
          return 'कलर डॉज (Color Dodge)';
        case PsdCanvasBlendMode.colorBurn:
          return 'कलर बर्न (Color Burn)';
        case PsdCanvasBlendMode.hardLight:
          return 'हार्ड लाइट (Hard Light)';
        case PsdCanvasBlendMode.softLight:
          return 'सॉफ्ट लाइट (Soft Light)';
        case PsdCanvasBlendMode.difference:
          return 'डिफरेंस (Difference)';
        case PsdCanvasBlendMode.exclusion:
          return 'एक्सक्लूज़न (Exclusion)';
        case PsdCanvasBlendMode.hue:
          return 'ह्यू (Hue)';
        case PsdCanvasBlendMode.saturation:
          return 'सैचुरेशन (Saturation)';
        case PsdCanvasBlendMode.color:
          return 'कलर (Color)';
        case PsdCanvasBlendMode.luminosity:
          return 'ल्यूमिनोसिटी (Luminosity)';
      }
    }
    return displayLabel;
  }
}

/// Freehand stroke drawn onto a layer via the brush or eraser tool.
class PsdStroke {
  final bool isEraser;
  final int colorValue;
  final double size;
  final List<ui.Offset> points;

  const PsdStroke({
    required this.isEraser,
    required this.colorValue,
    required this.size,
    required this.points,
  });

  ui.Color get color => ui.Color(colorValue);

  PsdStroke copyWith({
    bool? isEraser,
    int? colorValue,
    double? size,
    List<ui.Offset>? points,
  }) {
    return PsdStroke(
      isEraser: isEraser ?? this.isEraser,
      colorValue: colorValue ?? this.colorValue,
      size: size ?? this.size,
      points: points ?? this.points,
    );
  }

  Map<String, dynamic> toJson() => {
        'isEraser': isEraser,
        'colorValue': colorValue,
        'size': size,
        'points': points.map((p) => [p.dx, p.dy]).toList(),
      };

  factory PsdStroke.fromJson(Map<String, dynamic> json) {
    final rawPts = json['points'] as List<dynamic>? ?? const [];
    final pts = <ui.Offset>[];
    for (final pt in rawPts) {
      if (pt is List && pt.length >= 2) {
        pts.add(
          ui.Offset(
            (pt[0] as num).toDouble(),
            (pt[1] as num).toDouble(),
          ),
        );
      }
    }
    return PsdStroke(
      isEraser: json['isEraser'] == true,
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF0284C7,
      size: (json['size'] as num?)?.toDouble() ?? 10.0,
      points: pts,
    );
  }
}

/// Structured typography metadata extracted from a PSD text layer or created inline.
class PsdTextData {
  final String originalText;
  final double fontSize;
  final int colorValue;
  final String fontFamily;
  final bool isBold;
  final bool isItalic;

  const PsdTextData({
    required this.originalText,
    this.fontSize = 48.0,
    this.colorValue = 0xFF0F172A,
    this.fontFamily = 'Sans Serif',
    this.isBold = false,
    this.isItalic = false,
  });

  ui.Color get color => ui.Color(colorValue);

  Map<String, dynamic> toJson() => {
        'originalText': originalText,
        'fontSize': fontSize,
        'colorValue': colorValue,
        'fontFamily': fontFamily,
        'isBold': isBold,
        'isItalic': isItalic,
      };

  factory PsdTextData.fromJson(Map<String, dynamic> json) {
    return PsdTextData(
      originalText: json['originalText']?.toString() ?? '',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 48.0,
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF0F172A,
      fontFamily: json['fontFamily']?.toString() ?? 'Sans Serif',
      isBold: json['isBold'] == true,
      isItalic: json['isItalic'] == true,
    );
  }
}

/// Document-level metadata for the loaded PSD or image canvas, isolated per [tenantId].
class PsdDocumentMetadata {
  final String tenantId;
  final int width;
  final int height;
  final int channels;
  final int bitsPerChannel;
  final String colorMode;
  final String fileName;

  const PsdDocumentMetadata({
    this.tenantId = 'default',
    required this.width,
    required this.height,
    this.channels = 4,
    this.bitsPerChannel = 8,
    this.colorMode = 'RGB',
    this.fileName = 'design.psd',
  });

  Map<String, dynamic> toJson() => {
        'tenantId': tenantId,
        'width': width,
        'height': height,
        'channels': channels,
        'bitsPerChannel': bitsPerChannel,
        'colorMode': colorMode,
        'fileName': fileName,
      };

  factory PsdDocumentMetadata.fromJson(Map<String, dynamic> json) {
    return PsdDocumentMetadata(
      tenantId: json['tenantId']?.toString() ?? 'default',
      width: (json['width'] as num?)?.toInt() ?? 1080,
      height: (json['height'] as num?)?.toInt() ?? 1080,
      channels: (json['channels'] as num?)?.toInt() ?? 4,
      bitsPerChannel: (json['bitsPerChannel'] as num?)?.toInt() ?? 8,
      colorMode: json['colorMode']?.toString() ?? 'RGB',
      fileName: json['fileName']?.toString() ?? 'design.psd',
    );
  }
}

/// Immutable representation of a single layer inside the PSD Editor canvas.
class PsdLayerModel {
  final String uniqueId;
  final String name;
  final Uint8List? imageBytes;
  final String? assetId;
  final String? storagePath;
  final double left;
  final double top;
  final double width;
  final double height;
  final double scaleX;
  final double scaleY;
  final double rotation;
  final double opacity;
  final PsdCanvasBlendMode blendMode;
  final bool hidden;
  final double brightness;
  final double contrast;
  final double blur;
  final PsdTextData? textData;
  final String? editableText;
  final double? editableFontSize;
  final int? editableColorValue;
  final String? editableFontFamily;
  final bool? editableBold;
  final bool? editableItalic;
  final List<PsdStroke> strokes;

  const PsdLayerModel({
    required this.uniqueId,
    required this.name,
    this.imageBytes,
    this.assetId,
    this.storagePath,
    this.left = 0,
    this.top = 0,
    required this.width,
    required this.height,
    this.scaleX = 1.0,
    this.scaleY = 1.0,
    this.rotation = 0.0,
    this.opacity = 1.0,
    this.blendMode = PsdCanvasBlendMode.normal,
    this.hidden = false,
    this.brightness = 0.0,
    this.contrast = 0.0,
    this.blur = 0.0,
    this.textData,
    this.editableText,
    this.editableFontSize,
    this.editableColorValue,
    this.editableFontFamily,
    this.editableBold,
    this.editableItalic,
    this.strokes = const [],
  });

  bool get isTextLayer => textData != null || editableText != null;
  bool get hasTextOverride => editableText != null;
  bool get isBulkTargetEligible => isTextLayer || imageBytes != null;

  String get effectiveText => editableText ?? textData?.originalText ?? '';
  double get effectiveFontSize => editableFontSize ?? textData?.fontSize ?? 48.0;
  ui.Color get effectiveColor =>
      ui.Color(editableColorValue ?? textData?.colorValue ?? 0xFF0F172A);
  String get effectiveFontFamily =>
      editableFontFamily ?? textData?.fontFamily ?? 'Sans Serif';
  bool get effectiveBold => editableBold ?? textData?.isBold ?? false;
  bool get effectiveItalic => editableItalic ?? textData?.isItalic ?? false;

  PsdLayerModel copyWith({
    String? uniqueId,
    String? name,
    Uint8List? imageBytes,
    bool clearImageBytes = false,
    String? assetId,
    String? storagePath,
    double? left,
    double? top,
    double? width,
    double? height,
    double? scaleX,
    double? scaleY,
    double? rotation,
    double? opacity,
    PsdCanvasBlendMode? blendMode,
    bool? hidden,
    double? brightness,
    double? contrast,
    double? blur,
    PsdTextData? textData,
    String? editableText,
    double? editableFontSize,
    int? editableColorValue,
    String? editableFontFamily,
    bool? editableBold,
    bool? editableItalic,
    List<PsdStroke>? strokes,
  }) {
    return PsdLayerModel(
      uniqueId: uniqueId ?? this.uniqueId,
      name: name ?? this.name,
      imageBytes: clearImageBytes ? null : (imageBytes ?? this.imageBytes),
      assetId: assetId ?? this.assetId,
      storagePath: storagePath ?? this.storagePath,
      left: left ?? this.left,
      top: top ?? this.top,
      width: width ?? this.width,
      height: height ?? this.height,
      scaleX: scaleX ?? this.scaleX,
      scaleY: scaleY ?? this.scaleY,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      blendMode: blendMode ?? this.blendMode,
      hidden: hidden ?? this.hidden,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      blur: blur ?? this.blur,
      textData: textData ?? this.textData,
      editableText: editableText ?? this.editableText,
      editableFontSize: editableFontSize ?? this.editableFontSize,
      editableColorValue: editableColorValue ?? this.editableColorValue,
      editableFontFamily: editableFontFamily ?? this.editableFontFamily,
      editableBold: editableBold ?? this.editableBold,
      editableItalic: editableItalic ?? this.editableItalic,
      strokes: strokes ?? this.strokes,
    );
  }

  Map<String, dynamic> toJson() => {
        'uniqueId': uniqueId,
        'name': name,
        'assetId': assetId,
        'storagePath': storagePath,
        'left': left,
        'top': top,
        'width': width,
        'height': height,
        'scaleX': scaleX,
        'scaleY': scaleY,
        'rotation': rotation,
        'opacity': opacity,
        'blendMode': blendMode.name,
        'hidden': hidden,
        'brightness': brightness,
        'contrast': contrast,
        'blur': blur,
        if (textData != null) 'textData': textData!.toJson(),
        'editableText': editableText,
        'editableFontSize': editableFontSize,
        'editableColorValue': editableColorValue,
        'editableFontFamily': editableFontFamily,
        'editableBold': editableBold,
        'editableItalic': editableItalic,
        'strokes': strokes.map((s) => s.toJson()).toList(),
      };

  factory PsdLayerModel.fromJson(
    Map<String, dynamic> json, {
    Uint8List? imageBytes,
  }) {
    final rawMode = json['blendMode']?.toString() ?? 'normal';
    final blendMode = PsdCanvasBlendMode.values.firstWhere(
      (m) => m.name == rawMode,
      orElse: () => PsdCanvasBlendMode.normal,
    );
    final rawText = json['textData'];
    final rawStrokes = json['strokes'] as List<dynamic>? ?? const [];

    return PsdLayerModel(
      uniqueId: json['uniqueId']?.toString() ?? 'layer-restored',
      name: json['name']?.toString() ?? 'Layer',
      imageBytes: imageBytes,
      assetId: json['assetId']?.toString(),
      storagePath: json['storagePath']?.toString(),
      left: (json['left'] as num?)?.toDouble() ?? 0.0,
      top: (json['top'] as num?)?.toDouble() ?? 0.0,
      width: (json['width'] as num?)?.toDouble() ?? 100.0,
      height: (json['height'] as num?)?.toDouble() ?? 100.0,
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1.0,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      blendMode: blendMode,
      hidden: json['hidden'] == true,
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 0.0,
      blur: (json['blur'] as num?)?.toDouble() ?? 0.0,
      textData: rawText is Map
          ? PsdTextData.fromJson(Map<String, dynamic>.from(rawText))
          : null,
      editableText: json['editableText']?.toString(),
      editableFontSize: (json['editableFontSize'] as num?)?.toDouble(),
      editableColorValue: (json['editableColorValue'] as num?)?.toInt(),
      editableFontFamily: json['editableFontFamily']?.toString(),
      editableBold: json['editableBold'] as bool?,
      editableItalic: json['editableItalic'] as bool?,
      strokes: rawStrokes
          .whereType<Map>()
          .map((m) => PsdStroke.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}

/// A single banner row inside the Bulk Banner Generation dialog.
class PsdBulkJob {
  final String id;
  final Map<String, String> overrides;

  const PsdBulkJob({
    required this.id,
    this.overrides = const {},
  });

  PsdBulkJob copyWith({
    String? id,
    Map<String, String>? overrides,
  }) {
    return PsdBulkJob(
      id: id ?? this.id,
      overrides: overrides ?? this.overrides,
    );
  }
}
