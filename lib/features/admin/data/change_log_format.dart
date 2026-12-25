import 'dart:convert';

import 'package:tradeflow/core/utils/simple_xlsx.dart';
import 'package:tradeflow/features/admin/data/change_log_repository.dart';

/// Columns that hold money. All money is integer paise (R-01).
/// If an amount shows without decimals, add its ending here.
final _moneyField = RegExp(
    r'(price|amount|total|outstanding|credit_limit|paid|balance|round_off|round_off_step|cost|taxable_value)$');

bool _isMoney(String field, Object? value) =>
    value is int && _moneyField.hasMatch(field);

final _isoDateTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}');

/// 'credit_limit' -> 'Credit limit', 'screens.invoices.canView' -> 'Invoices: can view'
String fieldLabel(String field) {
  final parts = field.split('.').map(_words).toList();
  // "Screens" / "Fields" in front of a permission adds nothing
  if (parts.length == 3) parts.removeAt(0);
  final text = parts.join(': ');
  if (text.isEmpty) return field;
  return text[0].toUpperCase() + text.substring(1);
}

/// 'canView' -> 'can view', 'credit_limit' -> 'credit limit'
String _words(String text) => text
    .replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
    .replaceAll('_', ' ')
    .toLowerCase();

String _two(int n) => n.toString().padLeft(2, '0');

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// 24 Dec 2026
String formatLogDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// 24 Dec 2026, 21:37
String formatLogTime(DateTime d) =>
    '${formatLogDate(d)}, ${_two(d.hour)}:${_two(d.minute)}';

/// Text for the screen.
String valueText(String field, Object? value) {
  if (value == null || value == '') return '–';
  if (value is bool) return value ? 'Yes' : 'No';
  if (_isMoney(field, value)) {
    final paise = value as int;
    final sign = paise < 0 ? '-' : '';
    return '$sign${paise.abs() ~/ 100}.${_two(paise.abs() % 100)}';
  }
  if (value is String && _isoDateTime.hasMatch(value)) {
    final date = DateTime.tryParse(value);
    if (date != null) return formatLogTime(date.toLocal());
  }
  if (value is Map || value is List) return jsonEncode(value);
  return value.toString();
}

/// Value for an Excel cell: numbers stay numbers, dates stay dates.
Object? _excelValue(String field, Object? value) {
  if (value == null) return null;
  if (_isMoney(field, value)) return XlsxMoney(value as int);
  if (value is num) return value;
  if (value is String && _isoDateTime.hasMatch(value)) {
    return DateTime.tryParse(value) ?? value;
  }
  return valueText(field, value);
}

/// Excel file with 2 sheets:
///   Changes - one row per changed field, ready for filters and pivot tables
///   About   - which filters were used and what is left out (R-07)
List<int> buildChangeLogExcel({
  required List<ChangeLogEntry> entries,
  required String businessName,
  required String scope,
  required ChangeLogFilter filter,
  required String changedBy,
}) {
  final sectionNames = {for (final s in kChangeLogSections) s.key: s.label};
  final areaNames = {
    for (final s in kChangeLogSections)
      for (final a in s.areas) a.key: a.label,
  };

  final rows = <List<Object?>>[];
  for (final entry in entries) {
    // An entry without fields still gets one row
    final fields = entry.fields.isEmpty
        ? const [ChangedField('', null, null)]
        : entry.fields;
    for (final f in fields) {
      rows.add([
        entry.id,
        entry.changedAt,
        sectionNames[entry.section] ?? entry.section,
        areaNames[entry.area] ?? entry.area,
        kChangeLogActions[entry.action] ?? entry.action,
        entry.recordLabel,
        entry.parentLabel,
        entry.isLine,
        f.field.isEmpty ? '' : fieldLabel(f.field),
        _excelValue(f.field, f.oldValue),
        _excelValue(f.field, f.newValue),
        entry.actorName,
        entry.actorRole,
        entry.isAutomatic,
      ]);
    }
  }

  final reachedLimit = entries.length >= ChangeLogRepository.maxExportEntries;

  return buildXlsx([
    XlsxSheet(
      name: 'Changes',
      header: const [
        'Log no.', 'Date and time', 'Section', 'Tab', 'Action', 'Record', //
        'Belongs to', 'Item line', 'Field', 'Old value', 'New value',
        'Changed by', 'Role', 'Automatic',
      ],
      columnWidths: const [
        10, 21, 13, 20, 18, 34, 28, 10, 26, 26, 26, 20, 14, 11, //
      ],
      rows: rows,
    ),
    XlsxSheet(
      name: 'About',
      header: const ['Item', 'Value'],
      columnWidths: const [24, 90],
      rows: [
        ['Business', businessName],
        ['Downloaded', DateTime.now()],
        ['Shows', scope],
        ['Period', '${formatLogDate(filter.from)} to ${formatLogDate(filter.to)}'],
        ['Action', kChangeLogActions[filter.action] ?? 'All'],
        ['Changed by', changedBy],
        ['Search', filter.search.trim().isEmpty ? 'None' : filter.search.trim()],
        ['Automatic changes', filter.showAutomatic ? 'Included' : 'Left out'],
        ['Item lines', filter.showLines ? 'Included' : 'Left out'],
        ['Log entries', entries.length],
        [
          'Complete',
          reachedLimit
              ? 'NO - stopped at ${ChangeLogRepository.maxExportEntries} entries, older ones are missing. Pick a shorter period.'
              : 'Yes, for the filters above',
        ],
        ['Rows', 'One row per changed field. Use Log no. to see the fields of one change together.'],
        // [kept from before]
        // ['Not in this log', 'Changes made before the change log was switched on, logins, and screens that were only viewed.'],
        ['Not in this log', 'Changes made while the change log was off, entries older than one year, logins, and screens that were only viewed.'],
      ],
    ),
  ]);
}
