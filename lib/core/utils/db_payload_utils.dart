/// Utilities for normalizing Flutter model values into strict PostgreSQL /
/// PostgREST column types before inserting or updating Supabase tables.
class DbPayloadUtils {
  DbPayloadUtils._();

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Returns `true` if [value] is a valid UUID string.
  static bool isUuid(String? value) {
    if (value == null) return false;
    return _uuidRegex.hasMatch(value.trim());
  }

  /// Returns the trimmed UUID if valid, or `null` for empty/non-UUID strings.
  static String? nullableUuid(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty || !_uuidRegex.hasMatch(trimmed)) return null;
    return trimmed;
  }

  /// Parses [value] into an `int`, returning `null` if blank or invalid.
  static int? nullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    final trimmed = _normalizeDigits(value.toString().trim());
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }

  /// Parses [value] into a trimmed non-empty string, or `null`.
  static String? nullableText(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Normalizes date strings (`YYYY-MM-DD`, ISO8601, `DD/MM/YYYY`, `DD-MM-YYYY`)
  /// into `YYYY-MM-DD` for PostgreSQL `date` columns, or `null` if empty/invalid.
  static String? nullableDate(String? value) {
    if (value == null) return null;
    final trimmed = _normalizeDigits(value.trim());
    if (trimmed.isEmpty) return null;

    final isoMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(trimmed);
    if (isoMatch != null) {
      return isoMatch.group(1);
    }

    final dmyMatch =
        RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(trimmed);
    if (dmyMatch != null) {
      final day = int.tryParse(dmyMatch.group(1)!);
      final month = int.tryParse(dmyMatch.group(2)!);
      final year = int.tryParse(dmyMatch.group(3)!);
      if (day != null &&
          month != null &&
          year != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      }
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return parsed.toIso8601String().split('T').first;
    }
    return null;
  }

  /// Normalizes time strings (`HH:mm`, `HH:mm:ss`, `hh:mm AM/PM`) into 24-hour
  /// `HH:mm:ss` for PostgreSQL `time without time zone` columns, or `null`.
  static String? nullableTime24(String? value) {
    if (value == null) return null;
    final trimmed = _normalizeDigits(value.trim());
    if (trimmed.isEmpty) return null;

    final match24 =
        RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(trimmed);
    if (match24 != null) {
      final hour = int.tryParse(match24.group(1)!);
      final minute = int.tryParse(match24.group(2)!);
      final second = int.tryParse(match24.group(3) ?? '0');
      if (hour != null &&
          minute != null &&
          second != null &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59 &&
          second >= 0 &&
          second <= 59) {
        return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:${second.toString().padLeft(2, '0')}';
      }
      return null;
    }

    final match12 =
        RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM|am|pm)')
            .firstMatch(trimmed);
    if (match12 != null) {
      var hour = int.tryParse(match12.group(1)!) ?? -1;
      final minute = int.tryParse(match12.group(2)!) ?? -1;
      final second = int.tryParse(match12.group(3) ?? '0') ?? 0;
      final meridiem = match12.group(4)!.toUpperCase();
      if (hour < 1 || hour > 12 || minute < 0 || minute > 59) return null;
      if (meridiem == 'PM' && hour < 12) hour += 12;
      if (meridiem == 'AM' && hour == 12) hour = 0;
      return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:${second.toString().padLeft(2, '0')}';
    }

    return null;
  }

  /// Strips non-schema keys and optional null/empty `id` before insert.
  static Map<String, dynamic> stripInsertId(Map<String, dynamic> payload) {
    final copy = Map<String, dynamic>.from(payload);
    copy.remove('id');
    return copy;
  }

  static String _normalizeDigits(String input) {
    const devanagari = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];
    var out = input;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(devanagari[i], i.toString());
    }
    return out;
  }
}

