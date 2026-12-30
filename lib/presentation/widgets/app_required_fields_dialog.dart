import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/localization/app_translations.dart';
import '../../core/theme/app_colors.dart';
import '../providers/language_provider.dart';
import 'app_dropdown.dart';
import 'app_image_picker.dart';
import 'app_modal_sheet.dart';

/// Represents a single mandatory (`*`) field check for form submission.
class RequiredFieldCheck {
  final String label;
  final bool isMissing;
  final String? detail;

  const RequiredFieldCheck(
    this.label,
    this.isMissing, {
    this.detail,
  });
}

String _normalizeRequiredFieldLabel(String rawLabel) {
  return rawLabel
      .replaceAll(RegExp(r'\s*\*+\s*$'), '')
      .replaceAll(RegExp(r'^\s*\*+\s*'), '')
      .trim();
}

String _normalizeMatchKey(String raw) {
  return raw
      .replaceAll(RegExp(r'\s*\*+\s*$'), '')
      .replaceAll(RegExp(r'^\s*\*+\s*'), '')
      .replaceAll(RegExp(r'[*:：।?!]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
}

String _stripParenthetical(String raw) {
  return raw
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _localizedFillFieldMessage(String lang) {
  switch (lang) {
    case 'mr':
      return 'कृपया हे क्षेत्र भरा.';
    case 'hi':
      return 'कृपया यह फ़ील्ड भरें.';
    default:
      return 'Please fill out this field.';
  }
}

class _HighlightTarget {
  final String label;
  final Element element;
  final ScrollableState? scrollable;

  const _HighlightTarget({
    required this.label,
    required this.element,
    required this.scrollable,
  });
}

class _SingleFieldCalloutSession {
  final Element scopeRoot;
  final String missingLabel;
  final String messageText;
  final String? lang;
  final OverlayState overlay;
  final ValueNotifier<_HighlightTarget?> targetNotifier =
      ValueNotifier<_HighlightTarget?>(null);
  final List<Timer> timers = [];
  OverlayEntry? overlayEntry;
  TextEditingController? _watchedController;
  String _initialWatchedText = '';
  bool disposed = false;

  _SingleFieldCalloutSession({
    required this.scopeRoot,
    required this.missingLabel,
    required this.messageText,
    required this.lang,
    required this.overlay,
  });

  void start() {
    if (disposed || !scopeRoot.mounted) return;

    final resolved = _resolveFieldTargets(scopeRoot, [missingLabel], lang);
    if (resolved.isNotEmpty) {
      _activateTarget(resolved.first);
      return;
    }

    // If a lazy Scrollable (e.g. ListView) unbuilt offscreen top fields when scrolled to Submit,
    // scroll smoothly to top first, then resolve and highlight the first missed field.
    final verticalScrollable = _findPrimaryVerticalScrollable(scopeRoot);
    final canScrollUp = verticalScrollable != null &&
        verticalScrollable.mounted &&
        verticalScrollable.position.hasPixels &&
        verticalScrollable.position.pixels >
            verticalScrollable.position.minScrollExtent + 1;

    if (canScrollUp) {
      try {
        verticalScrollable.position
            .animateTo(
              verticalScrollable.position.minScrollExtent,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() {
          if (disposed || !scopeRoot.mounted) return;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (disposed || !scopeRoot.mounted) return;
            final afterScroll =
                _resolveFieldTargets(scopeRoot, [missingLabel], lang);
            if (afterScroll.isEmpty) {
              _finishSession();
              return;
            }
            _activateTarget(afterScroll.first);
          });
        });
      } catch (_) {
        _finishSession();
      }
      return;
    }

    _finishSession();
  }

  void _activateTarget(_HighlightTarget target) {
    if (disposed || !scopeRoot.mounted || !target.element.mounted) {
      _finishSession();
      return;
    }

    targetNotifier.value = target;

    overlayEntry = OverlayEntry(
      builder: (_) => _SingleFieldCalloutOverlay(
        targetNotifier: targetNotifier,
        messageText: messageText,
        overlay: overlay,
        onAutoInvalidate: _finishSession,
      ),
    );
    overlay.insert(overlayEntry!);

    _ensureTargetVisible(target);
    _attachInputListener(target.element);

    timers.add(
      Timer(const Duration(milliseconds: 160), () {
        if (disposed || !target.element.mounted) return;
        final focusNode = _findFocusNode(target.element);
        if (focusNode != null &&
            focusNode.canRequestFocus &&
            focusNode.context != null &&
            focusNode.context!.mounted) {
          focusNode.requestFocus();
        }
      }),
    );

    timers.add(
      Timer(const Duration(milliseconds: 4000), _finishSession),
    );
  }

  void _attachInputListener(Element targetElement) {
    final ctrl = _findEditableController(targetElement);
    if (ctrl == null) return;
    _watchedController = ctrl;
    _initialWatchedText = ctrl.text;
    ctrl.addListener(_onWatchedTextChanged);
  }

  void _onWatchedTextChanged() {
    if (disposed || _watchedController == null) return;
    if (_watchedController!.text.trim() != _initialWatchedText.trim() &&
        _watchedController!.text.trim().isNotEmpty) {
      _finishSession();
    }
  }

  void _finishSession() {
    if (identical(_activeSession, this)) {
      dismissRequiredFieldsHighlights();
    } else {
      dispose();
    }
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    _watchedController?.removeListener(_onWatchedTextChanged);
    _watchedController = null;
    for (final timer in timers) {
      timer.cancel();
    }
    timers.clear();
    if (overlayEntry != null && overlayEntry!.mounted) {
      overlayEntry!.remove();
    }
    overlayEntry = null;
    targetNotifier.dispose();
  }
}

_SingleFieldCalloutSession? _activeSession;

/// Dismisses any active required-field highlight border and callout.
void dismissRequiredFieldsHighlights() {
  _activeSession?.dispose();
  _activeSession = null;
}

/// Compatibility helper kept for callers/tests calling the previous cleanup name.
void dismissRequiredFieldsToast() => dismissRequiredFieldsHighlights();

/// Validates all [fields] in order and, if any mandatory (`*`) field is missing or incomplete,
/// focuses and highlights ONLY the first unfilled field with an inline pointer callout
/// using the app's theme before returning `false`. Once that field is filled and submitted,
/// the next unfilled field highlights in sequence.
/// Returns `true` when all required fields are valid.
Future<bool> validateAndShowRequiredPopup(
  BuildContext context, {
  required List<RequiredFieldCheck> fields,
  String? lang,
  String? headline,
  String? message,
}) async {
  RequiredFieldCheck? firstMissing;
  for (final field in fields) {
    if (!field.isMissing) continue;
    final clean = _normalizeRequiredFieldLabel(field.label);
    if (clean.isEmpty) continue;
    firstMissing = field;
    break;
  }
  if (firstMissing == null) {
    dismissRequiredFieldsHighlights();
    return true;
  }

  if (context.mounted) {
    final cleanLabel = _normalizeRequiredFieldLabel(firstMissing.label);
    final customDetail = firstMissing.detail?.trim();
    await showRequiredFieldsPopup(
      context,
      missingFields: [cleanLabel],
      lang: lang,
      headline: headline,
      message: (customDetail != null && customDetail.isNotEmpty)
          ? customDetail
          : message,
    );
  }
  return false;
}

/// Highlights the border of the first unfilled mandatory field in [missingFields]
/// and displays a crisp inline pointer callout ("Please fill out this field.")
/// using only the application's theme palette.
Future<void> showRequiredFieldsPopup(
  BuildContext context, {
  required List<String> missingFields,
  String? lang,
  String? headline,
  String? message,
}) async {
  if (!context.mounted) return;
  dismissRequiredFieldsHighlights();

  String? firstLabel;
  for (final raw in missingFields) {
    var clean = _normalizeRequiredFieldLabel(raw);
    final dashIdx = clean.indexOf(' — ');
    if (dashIdx > 0) {
      clean = clean.substring(0, dashIdx).trim();
    }
    if (clean.isNotEmpty) {
      firstLabel = clean;
      break;
    }
  }
  if (firstLabel == null) return;

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  final scopeRoot = _findFormScopeRoot(context);
  if (scopeRoot == null) return;

  final effectiveLang = lang ?? appLanguageValueNotifier.value;
  final resolvedMessage = (message != null && message.trim().isNotEmpty)
      ? message.trim()
      : _localizedFillFieldMessage(effectiveLang);

  final session = _SingleFieldCalloutSession(
    scopeRoot: scopeRoot,
    missingLabel: firstLabel,
    messageText: resolvedMessage,
    lang: effectiveLang,
    overlay: overlay,
  );
  _activeSession = session;
  session.start();
}

void _ensureTargetVisible(_HighlightTarget target) {
  if (!target.element.mounted) return;
  try {
    Scrollable.ensureVisible(
      target.element,
      alignment: 0.35,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  } catch (_) {
    // Non-scrollable or transiently laid-out elements safely ignore scroll requests.
  }
}

TextEditingController? _findEditableController(Element root) {
  TextEditingController? ctrl;
  void walk(Element el) {
    if (ctrl != null || !el.mounted) return;
    if (el.widget is EditableText) {
      ctrl = (el.widget as EditableText).controller;
      return;
    }
    el.visitChildren(walk);
  }

  walk(root);
  return ctrl;
}

FocusNode? _findFocusNode(Element root) {
  FocusNode? node;
  void walk(Element el) {
    if (node != null || !el.mounted) return;
    if (el.widget is EditableText) {
      node = (el.widget as EditableText).focusNode;
      return;
    }
    el.visitChildren(walk);
  }

  walk(root);
  return node;
}

ScrollableState? _findPrimaryVerticalScrollable(Element scopeRoot) {
  ScrollableState? found;
  void walk(Element el) {
    if (found != null || !el.mounted) return;
    if (el is StatefulElement && el.state is ScrollableState) {
      final s = el.state as ScrollableState;
      if (s.axisDirection == AxisDirection.down ||
          s.axisDirection == AxisDirection.up) {
        found = s;
        return;
      }
    }
    el.visitChildren(walk);
  }

  walk(scopeRoot);
  return found;
}

Element? _findFormScopeRoot(BuildContext context) {
  if (context is! Element) return null;
  Element? scope = context;
  Element? dialogOrSheetOrScaffold;

  context.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    final typeName = widget.runtimeType.toString();
    if (widget is Navigator ||
        widget is Overlay ||
        typeName.startsWith('_ModalScope')) {
      return false;
    }
    scope = ancestor;
    if (widget is Dialog || widget is BottomSheet || widget is Scaffold) {
      dialogOrSheetOrScaffold = ancestor;
      return false;
    }
    return true;
  });

  return dialogOrSheetOrScaffold ?? scope;
}

enum _LabelKind {
  fieldLabel,
  dropdownFormField,
  appDropdown,
  imagePickerField,
  inputDecorator,
  plainText,
}

class _LabelCandidate {
  final Element element;
  final _LabelKind kind;
  final List<String> texts;
  final bool isHintOnly;

  const _LabelCandidate({
    required this.element,
    required this.kind,
    required this.texts,
    this.isHintOnly = false,
  });
}

List<_HighlightTarget> _resolveFieldTargets(
  Element scopeRoot,
  List<String> missingLabels,
  String? lang,
) {
  final candidates = <_LabelCandidate>[];
  final allControls = <Element>[];

  void collect(Element el, {required bool insideSkippedHeaderOrButton}) {
    if (!el.mounted) return;
    final w = el.widget;

    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;

    final nextSkipped = insideSkippedHeaderOrButton ||
        w is ButtonStyleButton ||
        w is IconButton ||
        w is AppModalHeader;

    if (_isControlElement(el)) {
      allControls.add(el);
    }

    if (!nextSkipped) {
      if (w is AppFieldLabel) {
        final texts = <String>[w.label];
        if (lang != null) {
          final translated = AppTranslations.tr(w.label, lang: lang);
          if (translated != null && translated.isNotEmpty) {
            texts.add(translated);
          }
        }
        _collectTextStringsInside(el, texts);
        candidates.add(
          _LabelCandidate(
            element: el,
            kind: _LabelKind.fieldLabel,
            texts: texts,
          ),
        );
        return;
      }

      if (w is AppDropdownFormField) {
        final texts = <String>[
          if (w.label != null && w.label!.trim().isNotEmpty) w.label!,
          if (w.title != null && w.title!.trim().isNotEmpty) w.title!,
          if (w.hintText != null && w.hintText!.trim().isNotEmpty) w.hintText!,
        ];
        _collectTextStringsInside(el, texts, maxDepth: 6);
        candidates.add(
          _LabelCandidate(
            element: el,
            kind: _LabelKind.dropdownFormField,
            texts: texts,
          ),
        );
        return;
      }

      if (w is AppDropdown) {
        final texts = <String>[
          if (w.label != null && w.label!.trim().isNotEmpty) w.label!,
          if (w.title != null && w.title!.trim().isNotEmpty) w.title!,
          if (w.hintText != null && w.hintText!.trim().isNotEmpty) w.hintText!,
        ];
        if (texts.isNotEmpty) {
          candidates.add(
            _LabelCandidate(
              element: el,
              kind: _LabelKind.appDropdown,
              texts: texts,
            ),
          );
        }
      }

      if (w is AppImagePickerField) {
        final texts = <String>[
          if (w.label != null && w.label!.trim().isNotEmpty) w.label!,
        ];
        _collectTextStringsInside(el, texts, maxDepth: 5);
        candidates.add(
          _LabelCandidate(
            element: el,
            kind: _LabelKind.imagePickerField,
            texts: texts,
          ),
        );
        return;
      }

      if (w is InputDecorator) {
        final labelText = w.decoration.labelText;
        final hintText = w.decoration.hintText;
        final texts = <String>[
          if (labelText != null && labelText.trim().isNotEmpty) labelText,
          if (hintText != null && hintText.trim().isNotEmpty) hintText,
        ];
        if (texts.isNotEmpty) {
          candidates.add(
            _LabelCandidate(
              element: el,
              kind: _LabelKind.inputDecorator,
              texts: texts,
              isHintOnly: labelText == null || labelText.trim().isEmpty,
            ),
          );
        }
      }

      if (w is Text) {
        final raw = w.data ?? w.textSpan?.toPlainText() ?? '';
        final trimmed = raw.trim();
        if (trimmed.isNotEmpty &&
            trimmed.length <= 120 &&
            !_isInsideInputDecorator(el)) {
          candidates.add(
            _LabelCandidate(
              element: el,
              kind: _LabelKind.plainText,
              texts: [trimmed],
            ),
          );
        }
      } else if (w is RichText &&
          !_isInsideTextWidget(el) &&
          !_isInsideInputDecorator(el)) {
        final raw = w.text.toPlainText().trim();
        if (raw.isNotEmpty && raw.length <= 120) {
          candidates.add(
            _LabelCandidate(
              element: el,
              kind: _LabelKind.plainText,
              texts: [raw],
            ),
          );
        }
      }
    }

    el.visitChildren(
      (child) => collect(child, insideSkippedHeaderOrButton: nextSkipped),
    );
  }

  collect(scopeRoot, insideSkippedHeaderOrButton: false);

  final targets = <_HighlightTarget>[];
  final usedElements = <Element>{};

  for (final missing in missingLabels) {
    final targetKey = _normalizeMatchKey(missing);
    if (targetKey.isEmpty) continue;
    final strippedKey = _stripParenthetical(targetKey);

    Element? bestControl;
    int bestScore = -1;

    for (final candidate in candidates) {
      final matchScore =
          _scoreCandidateMatch(candidate, targetKey, strippedKey);
      if (matchScore <= bestScore) continue;

      final resolved = _resolveControlElement(
        candidate.element,
        candidate.kind,
        scopeRoot,
        allControls,
      );
      if (resolved == null || !resolved.mounted) continue;
      if (usedElements.contains(resolved) &&
          targets.length < allControls.length) {
        continue;
      }

      bestScore = matchScore;
      bestControl = resolved;
    }

    if (bestControl != null) {
      usedElements.add(bestControl);
      targets.add(
        _HighlightTarget(
          label: missing,
          element: bestControl,
          scrollable: Scrollable.maybeOf(bestControl),
        ),
      );
    }
  }

  return targets;
}

int _scoreCandidateMatch(
  _LabelCandidate candidate,
  String targetKey,
  String strippedKey,
) {
  int basePriority;
  switch (candidate.kind) {
    case _LabelKind.fieldLabel:
    case _LabelKind.dropdownFormField:
    case _LabelKind.imagePickerField:
    case _LabelKind.appDropdown:
      basePriority = 40;
      break;
    case _LabelKind.plainText:
      basePriority = 30;
      break;
    case _LabelKind.inputDecorator:
      basePriority = candidate.isHintOnly ? 10 : 35;
      break;
  }

  int best = -1;
  for (final raw in candidate.texts) {
    final candKey = _normalizeMatchKey(raw);
    if (candKey.isEmpty) continue;
    final candStripped = _stripParenthetical(candKey);

    if (candKey == targetKey) {
      best = math.max(best, basePriority + 100);
    } else if (strippedKey.isNotEmpty && candStripped == strippedKey) {
      best = math.max(best, basePriority + 80);
    } else if (candKey.startsWith(targetKey) || targetKey.startsWith(candKey)) {
      best = math.max(best, basePriority + 55);
    } else if (strippedKey.length >= 3 &&
        (candStripped.contains(strippedKey) ||
            strippedKey.contains(candStripped))) {
      best = math.max(best, basePriority + 30);
    }
  }
  return best;
}

bool _isInsideInputDecorator(Element el) {
  bool found = false;
  el.visitAncestorElements((ancestor) {
    if (ancestor.widget is InputDecorator) {
      found = true;
      return false;
    }
    return !(ancestor.widget is Column ||
        ancestor.widget is Scaffold ||
        ancestor.widget is Dialog);
  });
  return found;
}

bool _isInsideTextWidget(Element el) {
  bool found = false;
  el.visitAncestorElements((ancestor) {
    if (ancestor.widget is Text) {
      found = true;
      return false;
    }
    return false;
  });
  return found;
}

void _collectTextStringsInside(Element root, List<String> out,
    {int maxDepth = 4}) {
  void walk(Element el, int depth) {
    if (depth > maxDepth || !el.mounted) return;
    final w = el.widget;
    if (w is Text) {
      final t = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
      if (t.isNotEmpty && t != '*' && !out.contains(t)) {
        out.add(t);
      }
    }
    el.visitChildren((child) => walk(child, depth + 1));
  }

  walk(root, 0);
}

bool _isControlElement(Element el) {
  final w = el.widget;
  return w is InputDecorator ||
      w is AppDropdownFormField ||
      w is AppDropdown ||
      w is AppImagePickerField ||
      w is DropdownButton;
}

Element? _findFirstControlDescendant(Element root, {int maxDepth = 10}) {
  Element? found;

  void walk(Element el, int depth) {
    if (found != null || depth > maxDepth || !el.mounted) return;
    final w = el.widget;
    if (w is Offstage && w.offstage) return;
    if (w is Visibility && !w.visible) return;
    if (w is AppFieldLabel) return;

    if (w is AppDropdownFormField) {
      found = _findDropdownFormFieldBox(el) ?? el;
      return;
    }
    if (w is AppDropdown) {
      found = _findInkWellOrContainerDescendant(el) ?? el;
      return;
    }
    if (w is AppImagePickerField) {
      found = _findImagePickerBox(el) ?? el;
      return;
    }
    if (w is InputDecorator || w is DropdownButton) {
      found = el;
      return;
    }

    el.visitChildren((child) => walk(child, depth + 1));
  }

  walk(root, 0);
  if (found != null) return found;

  void walkInteractive(Element el, int depth) {
    if (found != null || depth > 6 || !el.mounted) return;
    final w = el.widget;
    if (w is ButtonStyleButton || w is IconButton || w is AppFieldLabel) return;
    if (w is InkWell || w is GestureDetector) {
      final ro = el.renderObject;
      if (ro is RenderBox &&
          ro.hasSize &&
          ro.size.height >= 30 &&
          ro.size.width >= 60) {
        found = el;
        return;
      }
    }
    el.visitChildren((child) => walkInteractive(child, depth + 1));
  }

  walkInteractive(root, 0);
  return found;
}

Element? _findDropdownFormFieldBox(Element dropdownEl) {
  Element? result;
  void walk(Element el, int depth) {
    if (result != null || depth > 8 || !el.mounted) return;
    if (el.widget is InkWell) {
      result = el;
      return;
    }
    el.visitChildren((child) => walk(child, depth + 1));
  }

  walk(dropdownEl, 0);
  return result;
}

Element? _findInkWellOrContainerDescendant(Element root) {
  Element? result;
  void walk(Element el, int depth) {
    if (result != null || depth > 6 || !el.mounted) return;
    if (el.widget is InkWell || el.widget is Container) {
      final ro = el.renderObject;
      if (ro is RenderBox && ro.hasSize && ro.size.height >= 32) {
        result = el;
        return;
      }
    }
    el.visitChildren((child) => walk(child, depth + 1));
  }

  walk(root, 0);
  return result;
}

Element? _findImagePickerBox(Element pickerEl) {
  Element? columnEl;
  void findCol(Element el, int depth) {
    if (columnEl != null || depth > 6 || !el.mounted) return;
    if (el.widget is Column) {
      columnEl = el;
      return;
    }
    el.visitChildren((child) => findCol(child, depth + 1));
  }

  findCol(pickerEl, 0);
  if (columnEl == null) return pickerEl;

  final children = <Element>[];
  columnEl!.visitChildren(children.add);
  bool passedLabel = false;
  for (final child in children) {
    if (_containsWidgetType<AppFieldLabel>(child)) {
      passedLabel = true;
      continue;
    }
    if (!passedLabel && children.first == child) {
      continue;
    }
    final ro = child.renderObject;
    if (ro is RenderBox && ro.hasSize && ro.size.height >= 40) {
      return child;
    }
  }
  return pickerEl;
}

bool _containsWidgetType<T extends Widget>(Element root) {
  bool found = false;
  void walk(Element el, int depth) {
    if (found || depth > 4 || !el.mounted) return;
    if (el.widget is T) {
      found = true;
      return;
    }
    el.visitChildren((child) => walk(child, depth + 1));
  }

  walk(root, 0);
  return found;
}

Element? _resolveControlElement(
  Element labelEl,
  _LabelKind kind,
  Element scopeRoot,
  List<Element> allControls,
) {
  switch (kind) {
    case _LabelKind.inputDecorator:
      return labelEl;
    case _LabelKind.dropdownFormField:
      return _findDropdownFormFieldBox(labelEl) ?? labelEl;
    case _LabelKind.appDropdown:
      return _findInkWellOrContainerDescendant(labelEl) ?? labelEl;
    case _LabelKind.imagePickerField:
      return _findImagePickerBox(labelEl) ?? labelEl;
    case _LabelKind.fieldLabel:
    case _LabelKind.plainText:
      Element? enclosingDecorator;
      labelEl.visitAncestorElements((ancestor) {
        if (ancestor.widget is InputDecorator) {
          enclosingDecorator = ancestor;
          return false;
        }
        return ancestor != scopeRoot;
      });
      if (enclosingDecorator != null) return enclosingDecorator;

      Element branch = labelEl;
      for (int hop = 0; hop < 4; hop++) {
        Element? parent;
        branch.visitAncestorElements((a) {
          parent = a;
          return false;
        });
        if (parent == null) break;

        final pw = parent!.widget;
        final isVerticalCol =
            pw is Column || (pw is Flex && pw.direction == Axis.vertical);
        if (isVerticalCol) {
          final siblings = <Element>[];
          parent!.visitChildren(siblings.add);
          final idx = siblings.indexOf(branch);
          if (idx >= 0) {
            for (int j = idx + 1; j < siblings.length && j <= idx + 4; j++) {
              final sib = siblings[j];
              if (sib.widget is SizedBox) {
                final sb = sib.widget as SizedBox;
                if (sb.child == null) continue;
              }
              final sibRo = sib.renderObject;
              if (sibRo is RenderBox && sibRo.hasSize && sibRo.size.height < 16) {
                continue;
              }
              if (_containsWidgetType<AppFieldLabel>(sib) &&
                  !_containsWidgetType<AppImagePickerField>(sib) &&
                  !_containsWidgetType<InputDecorator>(sib)) {
                break;
              }
              final ctrl = _findFirstControlDescendant(sib);
              if (ctrl != null) return ctrl;
            }
          }
        }
        if (parent == scopeRoot) break;
        branch = parent!;
      }

      final labelBox = labelEl.renderObject;
      if (labelBox is RenderBox && labelBox.hasSize) {
        final labelRect = labelBox.localToGlobal(Offset.zero) & labelBox.size;
        Element? nearest;
        double nearestScore = double.infinity;

        for (final ctrl in allControls) {
          final ro = ctrl.renderObject;
          if (ro is! RenderBox || !ro.hasSize) continue;
          final rect = ro.localToGlobal(Offset.zero) & ro.size;
          final dy = rect.top - labelRect.bottom;
          if (dy < -8 || dy > 110) continue;

          final overlapLeft = math.max(rect.left, labelRect.left - 12);
          final overlapRight = math.min(rect.right, labelRect.right + 120);
          if (overlapRight <= overlapLeft) continue;

          final score = dy.abs() + (rect.left - labelRect.left).abs() * 0.25;
          if (score < nearestScore) {
            nearestScore = score;
            nearest = ctrl;
          }
        }
        if (nearest != null) {
          return _findFirstControlDescendant(nearest, maxDepth: 2) ?? nearest;
        }
      }
      return null;
  }
}

class _SingleFieldCalloutOverlay extends StatefulWidget {
  final ValueNotifier<_HighlightTarget?> targetNotifier;
  final String messageText;
  final OverlayState overlay;
  final VoidCallback onAutoInvalidate;

  const _SingleFieldCalloutOverlay({
    required this.targetNotifier,
    required this.messageText,
    required this.overlay,
    required this.onAutoInvalidate,
  });

  @override
  State<_SingleFieldCalloutOverlay> createState() =>
      _SingleFieldCalloutOverlayState();
}

class _SingleFieldCalloutOverlayState extends State<_SingleFieldCalloutOverlay>
    with SingleTickerProviderStateMixin {
  ScrollPosition? _listenedPosition;
  final List<Timer> _refreshTimers = [];
  bool _postFrameScheduled = false;
  late final AnimationController _animController;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    final curved = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _fade = curved;
    _scale = Tween<double>(begin: 0.96, end: 1.0).animate(curved);
    _animController.forward();

    _syncScrollListener();
    _scheduleScrollSettleRefreshes();
    widget.targetNotifier.addListener(_onTargetChanged);
  }

  void _syncScrollListener() {
    final pos = widget.targetNotifier.value?.scrollable?.position;
    if (pos == _listenedPosition) return;
    _listenedPosition?.removeListener(_onScrollChanged);
    _listenedPosition = pos;
    _listenedPosition?.addListener(_onScrollChanged);
  }

  void _scheduleScrollSettleRefreshes() {
    for (final timer in _refreshTimers) {
      timer.cancel();
    }
    _refreshTimers.clear();
    for (final delayMs in const [80, 180, 260]) {
      _refreshTimers.add(
        Timer(Duration(milliseconds: delayMs), () {
          if (mounted) setState(() {});
        }),
      );
    }
  }

  void _onScrollChanged() {
    if (!mounted) return;
    if (!_postFrameScheduled) {
      _postFrameScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _postFrameScheduled = false;
        if (mounted) setState(() {});
      });
    }
  }

  void _onTargetChanged() {
    if (!mounted) return;
    _syncScrollListener();
    _animController.forward(from: 0);
    setState(() {});
    _scheduleScrollSettleRefreshes();
  }

  @override
  void dispose() {
    widget.targetNotifier.removeListener(_onTargetChanged);
    _listenedPosition?.removeListener(_onScrollChanged);
    _listenedPosition = null;
    for (final timer in _refreshTimers) {
      timer.cancel();
    }
    _refreshTimers.clear();
    _animController.dispose();
    super.dispose();
  }

  Rect? _measureRectInOverlay(
    Element element,
    RenderObject? overlayRenderObject,
  ) {
    if (!element.mounted) return null;
    final ro = element.renderObject;
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
    final size = ro.size;
    if (size.isEmpty) return null;
    final offset =
        ro.localToGlobal(Offset.zero, ancestor: overlayRenderObject);
    return offset & size;
  }

  bool _isVisibleInsideScrollable(
    Rect targetRect,
    ScrollableState? scrollable,
    RenderObject? overlayRenderObject,
  ) {
    if (scrollable == null || !scrollable.mounted) return true;
    final ro = scrollable.context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return true;
    final viewportOffset =
        ro.localToGlobal(Offset.zero, ancestor: overlayRenderObject);
    final viewportRect = viewportOffset & ro.size;
    return viewportRect.inflate(4).contains(targetRect.center);
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.targetNotifier.value;
    if (target == null || !target.element.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onAutoInvalidate();
      });
      return const SizedBox.shrink();
    }

    final overlayRo = widget.overlay.context.findRenderObject();
    final overlayBox = overlayRo is RenderBox ? overlayRo : null;
    final overlaySize = overlayBox?.size ?? MediaQuery.of(context).size;

    final rect = _measureRectInOverlay(target.element, overlayRo);
    if (rect == null ||
        !_isVisibleInsideScrollable(rect, target.scrollable, overlayRo)) {
      return const SizedBox.shrink();
    }

    const maxBubbleWidth = 270.0;
    const bubbleHeightEstimate = 52.0;
    final bubbleWidth = math.min(maxBubbleWidth, overlaySize.width - 24.0);

    // Place tooltip pointer near center-left of the target input box, clamped safely inside overlay.
    final minAnchor = math.min(rect.left + 20.0, rect.center.dx);
    final maxAnchor = math.max(minAnchor, rect.right - 20.0);
    final double anchorX = (rect.left + math.min(rect.width * 0.42, 165.0))
        .clamp(minAnchor, maxAnchor)
        .toDouble();
    final double rawLeft = anchorX - 38.0;
    final double maxBubbleLeft =
        math.max(12.0, overlaySize.width - bubbleWidth - 12.0);
    final double bubbleLeft =
        rawLeft.clamp(12.0, maxBubbleLeft).toDouble();
    final double maxArrowX = math.max(18.0, bubbleWidth - 26.0);
    final double arrowOffsetInBubble =
        (anchorX - bubbleLeft).clamp(18.0, maxArrowX).toDouble();

    final showAbove =
        (rect.bottom + bubbleHeightEstimate + 14.0) > overlaySize.height;
    final bubbleTop = showAbove
        ? math.max(8.0, rect.top - bubbleHeightEstimate - 2.0)
        : (rect.bottom + 1.0);

    return IgnorePointer(
      ignoring: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Hollow app-theme border glow strictly around the perimeter (interior stays untouched)
          Positioned(
            left: rect.left - 1.5,
            top: rect.top - 1.5,
            width: rect.width + 3,
            height: rect.height + 3,
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: CustomPaint(
                  key: const ValueKey('required_field_highlight_0'),
                  painter: const _HollowBorderGlowPainter(
                    borderColor: AppColors.brand500,
                    glowColor: AppColors.brand400,
                    borderRadius: 11.0,
                    borderWidth: 2.0,
                  ),
                ),
              ),
            ),
          ),

          // Compact inline pointer bubble directly attached below (or above) the field
          Positioned(
            left: bubbleLeft,
            top: bubbleTop,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bubbleWidth),
              child: FadeTransition(
                opacity: _fade,
                child: ScaleTransition(
                  scale: _scale,
                  alignment: showAbove
                      ? Alignment.bottomLeft
                      : Alignment.topLeft,
                  child: _CalloutBubble(
                    key: const ValueKey('required_field_callout'),
                    message: widget.messageText,
                    arrowOffsetX: arrowOffsetInBubble,
                    pointDown: showAbove,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalloutBubble extends StatelessWidget {
  final String message;
  final double arrowOffsetX;
  final bool pointDown;

  const _CalloutBubble({
    super.key,
    required this.message,
    required this.arrowOffsetX,
    this.pointDown = false,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.slate300, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.brandPrimary,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(
              Icons.priority_high_rounded,
              color: Colors.white,
              size: 14,
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
                height: 1.25,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );

    const arrowHeight = 6.0;
    const arrowWidth = 12.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: EdgeInsets.only(
            top: pointDown ? 0 : arrowHeight - 1,
            bottom: pointDown ? arrowHeight - 1 : 0,
          ),
          child: box,
        ),
        Positioned(
          left: arrowOffsetX - (arrowWidth / 2),
          top: pointDown ? null : 0,
          bottom: pointDown ? 0 : null,
          child: CustomPaint(
            size: const Size(arrowWidth, arrowHeight),
            painter: _CalloutArrowPainter(pointDown: pointDown),
          ),
        ),
      ],
    );
  }
}

class _CalloutArrowPainter extends CustomPainter {
  final bool pointDown;

  const _CalloutArrowPainter({required this.pointDown});

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = AppColors.slate300
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final fillPath = Path();
    final borderPath = Path();

    if (pointDown) {
      fillPath
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0)
        ..close();
      borderPath
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    } else {
      fillPath
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..close();
      borderPath
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    }

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CalloutArrowPainter oldDelegate) =>
      oldDelegate.pointDown != pointDown;
}

class _HollowBorderGlowPainter extends CustomPainter {
  final Color borderColor;
  final Color glowColor;
  final double borderRadius;
  final double borderWidth;

  const _HollowBorderGlowPainter({
    required this.borderColor,
    required this.glowColor,
    required this.borderRadius,
    required this.borderWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final outerRect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      outerRect.deflate(borderWidth / 2),
      Radius.circular(borderRadius),
    );

    // Clip strictly outside the field interior so the input body is never tinted.
    final clipOutsidePath = Path()
      ..addRect(outerRect.inflate(18))
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;

    canvas.save();
    canvas.clipPath(clipOutsidePath);
    final glowPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawRRect(rrect, glowPaint);
    canvas.restore();

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;
    canvas.drawRRect(rrect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _HollowBorderGlowPainter oldDelegate) =>
      oldDelegate.borderColor != borderColor ||
      oldDelegate.glowColor != glowColor ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.borderWidth != borderWidth;
}
