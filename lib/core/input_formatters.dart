import 'package:flutter/services.dart';

/// Keeps only digits, truncated to [maxLen].
String cleanDigits(String v, int maxLen) {
  final d = v.replaceAll(RegExp(r'\D'), '');
  return d.length > maxLen ? d.substring(0, maxLen) : d;
}

/// Digits with at most one decimal point: [intDigits] before it, [decDigits] after.
/// A comma counts as a decimal point; anything else is dropped.
String cleanDecimal(
  String v, {
  required int intDigits,
  required int decDigits,
}) {
  final parts = v
      .replaceAll(',', '.')
      .replaceAll(RegExp(r'[^\d.]'), '')
      .split('.');
  final head = parts.first.length > intDigits
      ? parts.first.substring(0, intDigits)
      : parts.first;
  if (parts.length == 1) return head;
  final dec = parts.sublist(1).join();
  return '$head.${dec.length > decDigits ? dec.substring(0, decDigits) : dec}';
}

/// Cleans text as it is typed or pasted (truncating, not rejecting).
class _CleaningFormatter extends TextInputFormatter {
  const _CleaningFormatter(this.clean);
  final String Function(String) clean;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    final text = clean(next.text);
    if (text == next.text) return next;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Reps: whole number, at most 2 digits (0–99).
final repsFormatter = _CleaningFormatter((v) => cleanDigits(v, 2));

/// Weight: at most 2 digits, optional decimal point, at most 2 decimals (e.g. 38.75).
final weightFormatter = _CleaningFormatter(
  (v) => cleanDecimal(v, intDigits: 2, decDigits: 2),
);

/// Cardio distance: up to 5 digits, optional decimals.
final distanceFormatter = _CleaningFormatter(
  (v) => cleanDecimal(v, intDigits: 5, decDigits: 2),
);

/// Weigh-in: up to 3 digits with one decimal (e.g. 80.4).
final bodyWeightFormatter = _CleaningFormatter(
  (v) => cleanDecimal(v, intDigits: 3, decDigits: 1),
);

/// 32.0 → "32", 38.75 → "38.75" (no trailing zeros).
String fmtNum(num v) {
  final s = v.toStringAsFixed(2);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}
