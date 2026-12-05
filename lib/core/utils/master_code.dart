// Helpers for master data codes (customer, vendor, product, ...).
// A code is max 15 characters: A-Z and 0-9, with '-' or '/' allowed
// only BETWEEN characters (no leading, trailing or double separators).

class MasterCode {
  /// Maximum length of any master code.
  static const int maxLength = 15;

  // Full code: e.g. CUST00042, ITM-RICE/25KG
  static final RegExp _codePattern = RegExp(r'^[A-Z0-9]+([-/][A-Z0-9]+)*$');

  // Prefix: same rule, but may END with one separator, e.g. "CUST-"
  static final RegExp _prefixPattern =
      RegExp(r'^[A-Z0-9]+([-/][A-Z0-9]+)*[-/]?$');

  /// Trim spaces and convert to uppercase before validating or saving.
  static String normalize(String input) {
    return input.trim().toUpperCase();
  }

  /// Returns an error message, or null when the code is valid.
  /// Use this directly as a TextFormField validator after normalize().
  static String? validate(String? input) {
    final code = normalize(input ?? '');
    if (code.isEmpty) {
      return 'Code is required';
    }
    if (code.length > maxLength) {
      return 'Code can be at most $maxLength characters';
    }
    if (!_codePattern.hasMatch(code)) {
      return 'Use A-Z, 0-9, and "-" or "/" only between characters';
    }
    return null;
  }

  /// Returns an error message, or null when the prefix is valid.
  /// An empty prefix is allowed (codes are then just digits).
  static String? validatePrefix(String prefix, int padLength) {
    final value = normalize(prefix);
    if (value.isNotEmpty && !_prefixPattern.hasMatch(value)) {
      return 'Prefix may use A-Z, 0-9, and "-" or "/" between characters';
    }
    if (value.length + padLength > maxLength) {
      return 'Prefix + digits must be at most $maxLength characters';
    }
    return null;
  }

  /// Builds an auto code, e.g. buildAutoCode('CUST', 42, 5) -> 'CUST00042'.
  /// Dart builds the text; the database only gives the next number (same idea as R-19).
  static String buildAutoCode(String prefix, int number, int padLength) {
    final digits = number.toString().padLeft(padLength, '0');
    return '${normalize(prefix)}$digits';
  }
}
