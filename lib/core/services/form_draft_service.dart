import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent local draft store mirroring Web `useFormDraft.ts` + `mediaDraftStore.ts`.
///
/// Stores per-tenant form field values and picked attachment references in
/// `SharedPreferences` (with a synchronous in-memory mirror) so drafts survive
/// dialog/sheet closes and app restarts across Mobile, Desktop, and Web.
class FormDraftService {
  FormDraftService._();

  static const String _prefix = 'ns_form_draft_';
  static final Map<String, Map<String, dynamic>> _memoryCache = {};
  static final Set<String> _clearedKeys = {};
  static bool _warmedUp = false;

  static String scopedKey(String key, {String? tenantId}) {
    final tenantSegment =
        (tenantId != null && tenantId.trim().isNotEmpty) ? tenantId.trim() : 'default';
    return '$_prefix${tenantSegment}_$key';
  }

  /// Preloads all saved form drafts from [SharedPreferences] into memory so
  /// dialogs and bottom sheets can hydrate drafts synchronously on first paint.
  static Future<void> warmUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefix));
      for (final fullKey in keys) {
        final raw = prefs.getString(fullKey);
        if (raw == null || raw.trim().isEmpty) continue;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            _memoryCache[fullKey] = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {}
      }
      _warmedUp = true;
    } catch (_) {}
  }

  @visibleForTesting
  static void resetCacheForTesting() {
    _memoryCache.clear();
    _clearedKeys.clear();
    _warmedUp = false;
  }

  /// Synchronously reads a cached draft if available in memory.
  static Map<String, dynamic>? loadDraftSync(
    String key, {
    String? tenantId,
  }) {
    if (!_warmedUp && _memoryCache.isEmpty) return null;
    final fullKey = scopedKey(key, tenantId: tenantId);
    if (_clearedKeys.contains(fullKey)) return null;
    final cached = _memoryCache[fullKey];
    if (cached == null) return null;
    return Map<String, dynamic>.from(cached);
  }

  /// Loads a saved JSON draft map for [key], or `null` if absent/corrupt.
  static Future<Map<String, dynamic>?> loadDraft(
    String key, {
    String? tenantId,
  }) async {
    final fullKey = scopedKey(key, tenantId: tenantId);
    if (_clearedKeys.contains(fullKey)) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(fullKey);
      if (raw == null || raw.trim().isEmpty) {
        _memoryCache.remove(fullKey);
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        _memoryCache[fullKey] = Map<String, dynamic>.from(map);
        return map;
      }
    } catch (_) {}
    return _memoryCache[fullKey] != null
        ? Map<String, dynamic>.from(_memoryCache[fullKey]!)
        : null;
  }

  /// Saves [data] immediately. If [hasContent] is false, clears the stored draft
  /// so empty resets do not leave stale keys behind (matching `useFormDraft.ts`).
  static Future<void> saveDraft(
    String key,
    Map<String, dynamic> data, {
    String? tenantId,
    bool hasContent = true,
  }) async {
    final fullKey = scopedKey(key, tenantId: tenantId);
    if (!hasContent) {
      _memoryCache.remove(fullKey);
      _clearedKeys.add(fullKey);
      await _removeFromPrefs(fullKey);
      return;
    }

    _clearedKeys.remove(fullKey);
    _memoryCache[fullKey] = Map<String, dynamic>.from(data);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(fullKey, jsonEncode(data));
    } catch (_) {}
  }

  static Future<void> _removeFromPrefs(String fullKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(fullKey);
    } catch (_) {}
  }

  /// Clears a saved draft for [key].
  static Future<void> clearDraft(
    String key, {
    String? tenantId,
  }) async {
    final fullKey = scopedKey(key, tenantId: tenantId);
    _memoryCache.remove(fullKey);
    _clearedKeys.add(fullKey);
    await _removeFromPrefs(fullKey);
  }

  /// Synchronously removes [key] from memory and clears persistent storage in
  /// the background so modal dismissal is never delayed by platform channels.
  static void clearDraftNonBlocking(
    String key, {
    String? tenantId,
  }) {
    final fullKey = scopedKey(key, tenantId: tenantId);
    _memoryCache.remove(fullKey);
    _clearedKeys.add(fullKey);
    unawaited(_removeFromPrefs(fullKey));
  }

  /// Serializes picked [XFile] items for draft persistence.
  static List<Map<String, dynamic>> serializeXFiles(List<XFile> files) {
    return files
        .where((f) => f.path.trim().isNotEmpty)
        .map(
          (f) => <String, dynamic>{
            'path': f.path,
            'name': f.name,
            if (f.mimeType != null) 'mimeType': f.mimeType,
          },
        )
        .toList();
  }

  /// Restores [XFile] items from a serialized draft list, skipping files whose
  /// local path no longer exists on disk.
  static List<XFile> restoreXFiles(dynamic rawList) {
    if (rawList is! List) return const [];
    final restored = <XFile>[];
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final path = (entry['path']?.toString() ?? '').trim();
      final name = (entry['name']?.toString() ?? '').trim();
      final mimeType = entry['mimeType']?.toString();
      if (path.isEmpty) continue;

      final isUrlLike = path.startsWith('http://') ||
          path.startsWith('https://') ||
          path.startsWith('blob:') ||
          path.startsWith('data:');
      if (!kIsWeb && !isUrlLike) {
        try {
          if (!File(path).existsSync()) continue;
        } catch (_) {
          continue;
        }
      }

      restored.add(
        XFile(
          path,
          name: name.isNotEmpty ? name : null,
          mimeType: mimeType,
        ),
      );
    }
    return restored;
  }
}

/// Lightweight microtask-coalesced draft save scheduler with zero pending timers.
class DraftDebouncer {
  final Duration duration;
  VoidCallback? _pendingAction;
  bool _microtaskQueued = false;

  DraftDebouncer({this.duration = const Duration(milliseconds: 220)});

  void schedule(VoidCallback action) {
    _pendingAction = action;
    if (_microtaskQueued) return;
    _microtaskQueued = true;
    Future.microtask(() {
      _microtaskQueued = false;
      final toRun = _pendingAction;
      _pendingAction = null;
      toRun?.call();
    });
  }

  void cancel() {
    _pendingAction = null;
  }

  void dispose() {
    cancel();
  }
}

/// Binds text controllers and optional non-text form state to [FormDraftService].
///
/// Works seamlessly inside both [State] classes and `StatefulBuilder` modals on
/// Mobile and Desktop:
/// - Captures initial field values at construction time so opening/closing an
///   unchanged Edit modal never creates a stale draft.
/// - Hydrates synchronously when available (and falls back cleanly to async load).
/// - Debounces edits, flushes on close/dispose, and clears on submit or manual
///   "Clear draft".
class FormDraftBinding {
  final String draftKey;
  final String? tenantId;
  final Map<String, TextEditingController> controllers;
  final Map<String, dynamic> Function()? extraValues;
  final void Function(Map<String, dynamic> extra)? restoreExtra;
  final bool Function()? hasExtraChanges;
  final VoidCallback? resetExtra;
  VoidCallback? onChanged;

  final Map<String, String> _initialTexts = {};
  final DraftDebouncer _debouncer = DraftDebouncer();
  bool _restoring = false;
  bool _submitted = false;
  bool _disposed = false;
  bool _attached = false;
  bool _lastHasDraft = false;

  FormDraftBinding({
    required this.draftKey,
    this.tenantId,
    required this.controllers,
    this.extraValues,
    this.restoreExtra,
    this.hasExtraChanges,
    this.resetExtra,
    this.onChanged,
  }) {
    for (final entry in controllers.entries) {
      _initialTexts[entry.key] = entry.value.text;
    }
  }

  bool get hasDraft {
    if (_submitted) return false;
    for (final entry in controllers.entries) {
      if (entry.value.text != (_initialTexts[entry.key] ?? '')) {
        return true;
      }
    }
    return hasExtraChanges?.call() ?? false;
  }

  Map<String, dynamic> _serialize() {
    return <String, dynamic>{
      'texts': <String, String>{
        for (final entry in controllers.entries) entry.key: entry.value.text,
      },
      if (extraValues != null) 'extra': extraValues!(),
    };
  }

  void _applySavedMap(Map<String, dynamic> saved) {
    _restoring = true;
    try {
      final rawTexts = saved['texts'];
      if (rawTexts is Map) {
        for (final entry in controllers.entries) {
          if (rawTexts.containsKey(entry.key)) {
            final value = rawTexts[entry.key]?.toString() ?? '';
            if (entry.value.text != value) {
              entry.value.text = value;
            }
          }
        }
      }
      final rawExtra = saved['extra'];
      if (restoreExtra != null && rawExtra is Map) {
        restoreExtra!(Map<String, dynamic>.from(rawExtra));
      }
      _lastHasDraft = hasDraft;
    } finally {
      _restoring = false;
    }
  }

  void _onControllerChanged() {
    notifyChanged();
  }

  /// Attaches controller listeners and restores any saved draft (sync + async).
  void attachAndRestore() {
    if (_disposed) return;
    if (!_attached) {
      _attached = true;
      for (final ctrl in controllers.values) {
        ctrl.addListener(_onControllerChanged);
      }
    }

    final syncSaved = FormDraftService.loadDraftSync(draftKey, tenantId: tenantId);
    if (syncSaved != null && !hasDraft) {
      _applySavedMap(syncSaved);
    }

    FormDraftService.loadDraft(draftKey, tenantId: tenantId).then((asyncSaved) {
      if (_disposed || _submitted || asyncSaved == null || hasDraft) return;
      _applySavedMap(asyncSaved);
      onChanged?.call();
    });
  }

  /// Call whenever dropdowns, checkboxes, dates, or file pickers change.
  void notifyChanged() {
    if (_restoring || _submitted || _disposed) return;
    final nowHasDraft = hasDraft;
    if (nowHasDraft != _lastHasDraft) {
      _lastHasDraft = nowHasDraft;
      onChanged?.call();
    }
    final payload = _serialize();
    _debouncer.schedule(() {
      if (_disposed || _submitted) return;
      FormDraftService.saveDraft(
        draftKey,
        payload,
        tenantId: tenantId,
        hasContent: nowHasDraft,
      );
    });
  }

  /// Immediately persists the current form state without waiting for debounce.
  Future<void> flushNow() async {
    _debouncer.cancel();
    if (_submitted || _disposed) return;
    await FormDraftService.saveDraft(
      draftKey,
      _serialize(),
      tenantId: tenantId,
      hasContent: hasDraft,
    );
  }

  /// Resets all bound controllers and custom fields to their initial values and
  /// deletes the persisted draft.
  Future<void> clearDraft() async {
    _debouncer.cancel();
    _restoring = true;
    try {
      for (final entry in controllers.entries) {
        entry.value.text = _initialTexts[entry.key] ?? '';
      }
      resetExtra?.call();
      _lastHasDraft = hasDraft;
    } finally {
      _restoring = false;
    }
    await FormDraftService.clearDraft(draftKey, tenantId: tenantId);
    if (!_disposed) onChanged?.call();
  }

  /// Marks the form as submitted and clears its stored draft so closing does
  /// not re-save it.
  Future<void> markSubmitted() async {
    _submitted = true;
    _lastHasDraft = false;
    _debouncer.cancel();
    FormDraftService.clearDraftNonBlocking(draftKey, tenantId: tenantId);
    if (!_disposed) onChanged?.call();
  }

  /// Flushes pending changes on close (unless submitted) and cleans up.
  void dispose() {
    if (_disposed) return;
    if (!_submitted && !_restoring) {
      FormDraftService.saveDraft(
        draftKey,
        _serialize(),
        tenantId: tenantId,
        hasContent: hasDraft,
      );
    }
    _disposed = true;
    _debouncer.dispose();
    if (_attached) {
      for (final ctrl in controllers.values) {
        ctrl.removeListener(_onControllerChanged);
      }
      _attached = false;
    }
  }
}
