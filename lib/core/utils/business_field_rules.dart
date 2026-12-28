// Checks for the business address and tax number, per country.
// Phase 1: strict checks for India only. To add a country later, add its
// 'case' in the functions below – the screens do not need to change.

import '../constants/indian_states.dart';

/// Tax number as it is stored: GSTIN in capitals, others as typed.
/// Empty text becomes null.
String? cleanTaxId(String countryCode, String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return null;
  return countryCode == 'IN' ? v.toUpperCase() : v;
}

/// State as it is stored. India: the exact name from the state list
/// ("karnataka" or "29" becomes "Karnataka"). Empty text becomes null.
String? cleanState(String countryCode, String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return null;
  return countryCode == 'IN' ? (matchIndianState(v) ?? v) : v;
}

/// Error text for a wrong tax number, null when it is fine.
/// Empty is allowed (not every business is registered).
String? checkTaxId(String countryCode, String? value) {
  final v = cleanTaxId(countryCode, value);
  if (v == null) return null;
  switch (countryCode) {
    case 'IN':
      if (v.length != 15) return 'GSTIN must be exactly 15 characters';
      // state code + PAN + entity + Z + check character
      final format =
          RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');
      if (!format.hasMatch(v)) {
        return 'Invalid GSTIN format. Example: 29AAAAA0000A1Z5';
      }
      return null;
    default:
      return null;
  }
}

/// Error text for a wrong PIN / postal code, null when it is fine.
String? checkPostalCode(String countryCode, String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return null;
  switch (countryCode) {
    case 'IN':
      return RegExp(r'^[1-9][0-9]{5}$').hasMatch(v)
          ? null
          : 'PIN code must be 6 digits';
    default:
      return null;
  }
}

String postalCodeLabel(String countryCode) => switch (countryCode) {
      'IN' => 'PIN code',
      'AE' => 'P.O. Box',
      _ => 'Postal code',
    };

String stateLabel(String countryCode) => switch (countryCode) {
      'IN' => 'State',
      'AE' => 'Emirate',
      'SA' => 'Region',
      _ => 'State / Province',
    };

/// India: the state name that belongs to the first 2 digits of the GSTIN.
/// Null for other countries, an empty GSTIN or an unknown code.
String? stateOfTaxId(String countryCode, String? taxId) {
  final v = cleanTaxId(countryCode, taxId);
  if (countryCode != 'IN' || v == null || v.length < 2) return null;
  return matchIndianState(v.substring(0, 2));
}

/// India: the GSTIN and the address must be in the same state, otherwise
/// invoices get the wrong split (CGST+SGST or IGST). Null when it is fine.
String? checkTaxIdMatchesState(
    String countryCode, String? taxId, String? state) {
  final fromTaxId = stateOfTaxId(countryCode, taxId);
  final s = (state ?? '').trim();
  if (fromTaxId == null || s.isEmpty) return null;
  final fromAddress = matchIndianState(s) ?? s;
  return fromTaxId == fromAddress
      ? null
      : 'This GSTIN belongs to $fromTaxId, but the address is in $fromAddress';
}
