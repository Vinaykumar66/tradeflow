// Things a business can customise about printing that are NOT tied to one layout:
// its own messages (greetings, shop rules) and a few switches.
// Saved as ONE json object in businesses.print_prefs.

// Where a message is printed
const kPositionTop = 'top'; // just under the business name and address
const kPositionTerms =
    'terms'; // in the "Terms & conditions" box above the signature
const kPositionFooter = 'footer'; // the last lines of the page

const kPositionLabels = {
  kPositionTop: 'Top of the page',
  kPositionTerms: 'Terms & conditions box',
  kPositionFooter: 'Bottom of the page',
};
const kDocTypeLabels = {
  'invoice': 'Tax invoice',
  'proforma': 'Proforma',
  'estimate': 'Estimate',
  'quotation': 'Quotation',
  'credit_note': 'Credit note',
};
// Words in curly braces are replaced when the bill is printed.
const kPlaceholders = [
  '{customer_name}',
  '{invoice_no}',
  '{business_name}',
  '{date}',
  '{due_date}'
];

/// A message the business wants on its printed bills.
class PrintTextBlock {
  final String id, title, text, position;
  final bool enabled, bold, center;
  final DateTime? from,
      to; // optional: show only on bills dated between these days
  final List<String> docTypes; // empty = every document type

  const PrintTextBlock({
    required this.id,
    required this.title,
    required this.text,
    this.position = kPositionFooter,
    this.enabled = true,
    this.bold = false,
    this.center = true,
    this.from,
    this.to,
    this.docTypes = const [],
  });

  PrintTextBlock copyWith({
    String? title,
    String? text,
    String? position,
    bool? enabled,
    bool? bold,
    bool? center,
    DateTime? from,
    DateTime? to,
    bool clearFrom = false,
    bool clearTo = false,
    List<String>? docTypes,
  }) =>
      PrintTextBlock(
          id: id,
          title: title ?? this.title,
          text: text ?? this.text,
          position: position ?? this.position,
          enabled: enabled ?? this.enabled,
          bold: bold ?? this.bold,
          center: center ?? this.center,
          from: clearFrom ? null : (from ?? this.from),
          to: clearTo ? null : (to ?? this.to),
          docTypes: docTypes ?? this.docTypes);

  static String? _day(DateTime? d) => d?.toIso8601String().split('T').first;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'position': position,
        'enabled': enabled,
        'bold': bold,
        'center': center,
        'from': _day(from),
        'to': _day(to),
        'doc_types': docTypes,
      };

  factory PrintTextBlock.fromJson(Map<String, dynamic> j) => PrintTextBlock(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      text: '${j['text'] ?? ''}',
      position: '${j['position'] ?? kPositionFooter}',
      enabled: j['enabled'] != false,
      bold: j['bold'] == true,
      center: j['center'] != false,
      from: DateTime.tryParse('${j['from'] ?? ''}'),
      to: DateTime.tryParse('${j['to'] ?? ''}'),
      docTypes: [for (final d in (j['doc_types'] as List? ?? const [])) '$d']);

  /// Should this message appear on a bill of this type, issued on this day?
  /// The date window is checked against the BILL's date, so a bill issued during
  /// Deepavali week keeps its greeting even when it is reprinted in January.
  bool appliesTo(String docType, DateTime issueDate) {
    if (!enabled || text.trim().isEmpty) return false;
    if (docTypes.isNotEmpty && !docTypes.contains(docType)) return false;
    final day = DateTime(issueDate.year, issueDate.month, issueDate.day);
    if (from != null &&
        day.isBefore(DateTime(from!.year, from!.month, from!.day)))
      return false;
    if (to != null && day.isAfter(DateTime(to!.year, to!.month, to!.day)))
      return false;
    return true;
  }

  /// Fills in the {placeholders}, then tidies up if a value was empty
  /// ("Thank you {customer_name}!" for a walk-in customer becomes "Thank you!").
  RenderedBlock rendered(Map<String, String> vars) {
    var out = text;
    vars.forEach((key, value) => out = out.replaceAll('{$key}', value));
    out = out
        .replaceAll(RegExp(r'[ \t]+([!,.?])'), r'$1')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
    return RenderedBlock(
        text: out, position: position, bold: bold, center: center);
  }
}

/// A message after the placeholders were filled in, ready for a layout to print.
class RenderedBlock {
  final String text, position;
  final bool bold, center;
  const RenderedBlock(
      {required this.text,
      required this.position,
      required this.bold,
      required this.center});
}

/// A ready-made message the owner can pick and then edit.
class BlockStarter {
  final String title, text, position;
  final bool bold, center;
  const BlockStarter(
      {required this.title,
      required this.text,
      required this.position,
      this.bold = false,
      this.center = true});
}

const kBlockStarters = [
  BlockStarter(
      title: 'Festival greeting',
      position: kPositionFooter,
      bold: true,
      text: 'Wishing you and your family a very happy Deepavali!'),
  BlockStarter(
      title: 'Thank you',
      position: kPositionFooter,
      text: 'Thank you for shopping with {business_name}, {customer_name}!'),
  // "Except for defective goods" matters: a shop cannot take away a customer's legal right
  // to a refund for faulty goods, so do not print an unconditional "no return".
  BlockStarter(
      title: 'No exchange, no return',
      position: kPositionTerms,
      center: false,
      text: 'No exchange or return, except for defective goods.'),
  BlockStarter(
      title: 'Exchange terms',
      position: kPositionTerms,
      center: false,
      text:
          '1. Exchange within 7 days with this bill.\n2. Goods must be unused and in original packing.\n3. Sale items cannot be exchanged.'),
  BlockStarter(
      title: 'Payment terms',
      position: kPositionTerms,
      center: false,
      text:
          'Payment is due by {due_date}. Please quote {invoice_no} when paying.'),
  BlockStarter(
      title: 'Standard terms & conditions',
      position: kPositionTerms,
      center: false,
      text:
          '1. Goods once sold are exchanged only for manufacturing defects.\n2. Payment is due by {due_date}.\n3. Subject to local jurisdiction only.'),
];

/// Wrapper around the json saved in businesses.print_prefs.
class PrintPrefs {
  final Map<String, dynamic> raw;
  const PrintPrefs(this.raw);

  bool get autoPrint =>
      raw['auto_print'] == true; // print straight after saving an invoice

  List<PrintTextBlock> get blocks => [
        for (final e in (raw['text_blocks'] as List? ?? const []))
          PrintTextBlock.fromJson(Map<String, dynamic>.from(e as Map))
      ];

  PrintPrefs withBlocks(List<PrintTextBlock> list) => PrintPrefs({
        ...raw,
        'text_blocks': [for (final b in list) b.toJson()]
      });

  PrintPrefs withFlag(String key, bool value) =>
      PrintPrefs({...raw, key: value});
}
