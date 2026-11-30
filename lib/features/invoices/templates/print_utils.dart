import 'package:http/http.dart' as http;
import 'package:pdf/widgets.dart' as pw;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];

String fmtDate(DateTime d, String pattern) {
  String two(int n) => n.toString().padLeft(2, '0');
  return pattern.replaceAllMapped(RegExp(r'yyyy|yy|MMM|MM|dd|d|HH|mm|ss'), (m) {
    switch (m[0]) {
      case 'yyyy':
        return '${d.year}';
      case 'yy':
        return two(d.year % 100);
      case 'MMM':
        return _months[d.month - 1];
      case 'MM':
        return two(d.month);
      case 'dd':
        return two(d.day);
      case 'd':
        return '${d.day}';
      case 'HH':
        return two(d.hour);
      case 'mm':
        return two(d.minute);
      default:
        return two(d.second);
    }
  });
}

String fmtRate(double r) =>
    r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();

class Money {
  static String plain(int paise, {bool lakh = true}) {
    final neg = paise < 0, a = paise.abs();
    final whole = (a ~/ 100).toString();
    final frac = (a % 100).toString().padLeft(2, '0');
    return '${neg ? '-' : ''}${lakh ? _indian(whole) : _intl(whole)}.$frac';
  }

  static String signed(int paise, {bool lakh = true}) => // Vin style: (-)0.42
      paise < 0 ? '(-)${plain(-paise, lakh: lakh)}' : plain(paise, lakh: lakh);
  static String _intl(String s) =>
      s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  static String _indian(String s) {
    if (s.length <= 3) return s;
    final rest = s
        .substring(0, s.length - 3)
        .replaceAllMapped(RegExp(r'\B(?=(\d{2})+(?!\d))'), (_) => ',');
    return '$rest,${s.substring(s.length - 3)}';
  }
}

class AmountInWords {
  static const _o = [
    '',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
    'Thirteen',
    'Fourteen',
    'Fifteen',
    'Sixteen',
    'Seventeen',
    'Eighteen',
    'Nineteen'
  ];
  static const _t = [
    '',
    '',
    'Twenty',
    'Thirty',
    'Forty',
    'Fifty',
    'Sixty',
    'Seventy',
    'Eighty',
    'Ninety'
  ];
  static String _u100(int n) =>
      n < 20 ? _o[n] : _t[n ~/ 10] + (n % 10 == 0 ? '' : ' ${_o[n % 10]}');
  static String _u1000(int n) => [
        if (n ~/ 100 > 0) '${_o[n ~/ 100]} Hundred',
        if (n % 100 > 0) _u100(n % 100),
      ].join(' ');
  static String _int(int n) {
    if (n == 0) return 'Zero';
    final cr = n ~/ 10000000;
    n %= 10000000;
    final lk = n ~/ 100000;
    n %= 100000;
    final th = n ~/ 1000;
    n %= 1000;
    return [
      if (cr > 0) '${_int(cr)} Crore',
      if (lk > 0) '${_u100(lk)} Lakh',
      if (th > 0) '${_u100(th)} Thousand',
      if (n > 0) _u1000(n),
    ].join(' ');
  }

  static String inr(int paise, {String prefix = 'INR'}) {
    final a = paise.abs(), r = a ~/ 100, p = a % 100;
    final body = (r == 0 && p > 0)
        ? '${_u100(p)} paise'
        : '${_int(r)}${p > 0 ? ' and ${_u100(p)} paise' : ''}';
    return '$prefix $body Only';
  }
}

// GST state codes. Verify against the official GSTN list before relying on it.
const kGstStates = <String, String>{
  '01': 'Jammu and Kashmir',
  '02': 'Himachal Pradesh',
  '03': 'Punjab',
  '04': 'Chandigarh',
  '05': 'Uttarakhand',
  '06': 'Haryana',
  '07': 'Delhi',
  '08': 'Rajasthan',
  '09': 'Uttar Pradesh',
  '10': 'Bihar',
  '11': 'Sikkim',
  '12': 'Arunachal Pradesh',
  '13': 'Nagaland',
  '14': 'Manipur',
  '15': 'Mizoram',
  '16': 'Tripura',
  '17': 'Meghalaya',
  '18': 'Assam',
  '19': 'West Bengal',
  '20': 'Jharkhand',
  '21': 'Odisha',
  '22': 'Chhattisgarh',
  '23': 'Madhya Pradesh',
  '24': 'Gujarat',
  '26': 'Dadra and Nagar Haveli and Daman and Diu',
  '27': 'Maharashtra',
  '29': 'Karnataka',
  '30': 'Goa',
  '31': 'Lakshadweep',
  '32': 'Kerala',
  '33': 'Tamil Nadu',
  '34': 'Puducherry',
  '35': 'Andaman and Nicobar Islands',
  '36': 'Telangana',
  '37': 'Andhra Pradesh',
  '38': 'Ladakh',
};

String? gstStateCode(String? gstin, String? stateName) {
  if (gstin != null &&
      gstin.length >= 2 &&
      kGstStates.containsKey(gstin.substring(0, 2))) {
    return gstin.substring(0, 2);
  }
  final n = (stateName ?? '').trim().toLowerCase();
  if (n.isEmpty) return null;
  for (final e in kGstStates.entries) {
    if (e.value.toLowerCase() == n) return e.key;
  }
  return null;
}

String stateLine(String? gstin, String? stateName) {
  // "Karnataka, Code : 29"
  final code = gstStateCode(gstin, stateName);
  final name = (stateName != null && stateName.isNotEmpty)
      ? stateName
      : (code == null ? null : kGstStates[code]);
  if (name == null) return '';
  return code == null ? name : '$name, Code : $code';
}

Future<pw.MemoryImage?> fetchLogoImage(String? url) async {
  if (url == null || url.isEmpty) return null;
  try {
    final r =
        await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
    if (r.statusCode == 200) return pw.MemoryImage(r.bodyBytes);
  } catch (_) {}
  return null;
}
