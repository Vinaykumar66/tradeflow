// Indian states and Union Territories with their GST state codes
// (the first two digits of a GSTIN). Used for:
//   • the State dropdown on the customer and vendor screens (no spelling
//     differences, so the CGST+SGST / IGST split always works)
//   • filling the State from the GSTIN automatically
//   • reading the state of old vendors that only have a GSTIN

class IndianState {
  final String code; // GST state code, '29'
  final String name; // stored in customers.state / vendors.state
  final bool isUnionTerritory;
  const IndianState(this.code, this.name, {this.isUnionTerritory = false});
}

const kIndianStates = <IndianState>[
  IndianState('35', 'Andaman and Nicobar Islands', isUnionTerritory: true),
  IndianState('37', 'Andhra Pradesh'),
  IndianState('12', 'Arunachal Pradesh'),
  IndianState('18', 'Assam'),
  IndianState('10', 'Bihar'),
  IndianState('04', 'Chandigarh', isUnionTerritory: true),
  IndianState('22', 'Chhattisgarh'),
  IndianState('26', 'Dadra and Nagar Haveli and Daman and Diu',
      isUnionTerritory: true),
  IndianState('07', 'Delhi'),
  IndianState('30', 'Goa'),
  IndianState('24', 'Gujarat'),
  IndianState('06', 'Haryana'),
  IndianState('02', 'Himachal Pradesh'),
  IndianState('01', 'Jammu and Kashmir'),
  IndianState('20', 'Jharkhand'),
  IndianState('29', 'Karnataka'),
  IndianState('32', 'Kerala'),
  IndianState('38', 'Ladakh', isUnionTerritory: true),
  IndianState('31', 'Lakshadweep', isUnionTerritory: true),
  IndianState('23', 'Madhya Pradesh'),
  IndianState('27', 'Maharashtra'),
  IndianState('14', 'Manipur'),
  IndianState('17', 'Meghalaya'),
  IndianState('15', 'Mizoram'),
  IndianState('13', 'Nagaland'),
  IndianState('21', 'Odisha'),
  IndianState('34', 'Puducherry'),
  IndianState('03', 'Punjab'),
  IndianState('08', 'Rajasthan'),
  IndianState('11', 'Sikkim'),
  IndianState('33', 'Tamil Nadu'),
  IndianState('36', 'Telangana'),
  IndianState('16', 'Tripura'),
  IndianState('09', 'Uttar Pradesh'),
  IndianState('05', 'Uttarakhand'),
  IndianState('19', 'West Bengal'),
  IndianState('97', 'Other Territory', isUnionTerritory: true),
];

/// Old codes that now belong to another entry
const _oldCodes = {'25': '26', '28': '37'};

/// State of a GSTIN (first two digits), or null when it cannot be read
String? stateFromGstin(String? gstin) {
  final g = (gstin ?? '').trim();
  if (g.length < 2) return null;
  var code = g.substring(0, 2);
  code = _oldCodes[code] ?? code;
  for (final s in kIndianStates) {
    if (s.code == code) return s.name;
  }
  return null;
}

/// The list entry for a typed / saved state ("karnataka", "KA" style
/// differences in case and spaces are ignored), or null when not in the list
String? matchIndianState(String? value) {
  final v = (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (v.isEmpty) return null;
  for (final s in kIndianStates) {
    if (s.name.toLowerCase() == v || s.code == v) return s.name;
  }
  return null;
}
