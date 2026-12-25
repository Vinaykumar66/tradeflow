import 'package:supabase_flutter/supabase_flutter.dart';

/// One tab of the Change log screen. [key] = change_logs.area
class ChangeLogArea {
  const ChangeLogArea(this.key, this.label, {this.restaurantOnly = false});
  final String key;
  final String label;
  final bool restaurantOnly;
}

/// One section of the Change log screen. [key] = change_logs.section
class ChangeLogSection {
  const ChangeLogSection(this.key, this.label, this.areas);
  final String key;
  final String label;
  final List<ChangeLogArea> areas;
}

/// Sections and tabs. Keep the keys the same as in 20261224_change_log.sql.
const kChangeLogSections = <ChangeLogSection>[
  ChangeLogSection('sales', 'Sales', [
    ChangeLogArea('invoices', 'Invoices'),
    ChangeLogArea('credit_notes', 'Credit notes'),
    ChangeLogArea('quotations', 'Quotations'),
    ChangeLogArea('proformas', 'Proformas'),
    ChangeLogArea('estimates', 'Estimates'),
    ChangeLogArea('sales_orders', 'Sales orders'),
    ChangeLogArea('payments', 'Payments'),
    ChangeLogArea('eway_bills', 'E-way bills'),
    ChangeLogArea('kot', 'KOT', restaurantOnly: true),
  ]),
  ChangeLogSection('purchases', 'Purchases', [
    ChangeLogArea('purchase_orders', 'Purchase orders'),
    ChangeLogArea('goods_receipts', 'Goods receipts'),
    ChangeLogArea('purchase_bills', 'Purchase bills'),
    ChangeLogArea('vendor_payments', 'Vendor payments'),
  ]),
  ChangeLogSection('masters', 'Master data', [
    ChangeLogArea('customers', 'Customers'),
    ChangeLogArea('vendors', 'Vendors'),
    ChangeLogArea('products', 'Products'),
    ChangeLogArea('tax_codes', 'Tax codes'),
    ChangeLogArea('gl_accounts', 'GL accounts'),
  ]),
  ChangeLogSection('admin', 'Admin', [
    ChangeLogArea('business', 'Business settings'),
    ChangeLogArea('team', 'Team'),
    ChangeLogArea('permissions', 'Roles & permissions'),
    ChangeLogArea('number_ranges', 'Number ranges'),
    ChangeLogArea('print_designs', 'Print designs'),
    ChangeLogArea('tables', 'Tables', restaurantOnly: true),
  ]),
];

/// change_logs.action -> text on the screen
const kChangeLogActions = <String, String>{
  'created': 'Created',
  'changed': 'Changed',
  'cancelled': 'Cancelled',
  'deleted': 'Moved to Deleted',
  'restored': 'Restored',
  'removed': 'Removed for good',
};

/// One field of one change.
class ChangedField {
  const ChangedField(this.field, this.oldValue, this.newValue);
  final String field;
  final Object? oldValue;
  final Object? newValue;
}

/// One row of change_logs.
class ChangeLogEntry {
  const ChangeLogEntry({
    required this.id,
    required this.changedAt,
    required this.section,
    required this.area,
    required this.recordLabel,
    required this.parentLabel,
    required this.isLine,
    required this.action,
    required this.isAutomatic,
    required this.fields,
    required this.actorName,
    required this.actorRole,
  });

  final int id;
  final DateTime changedAt;
  final String section;
  final String area;
  final String recordLabel;
  final String parentLabel;
  final bool isLine;
  final String action;
  final bool isAutomatic;
  final List<ChangedField> fields;
  final String actorName;
  final String actorRole;

  factory ChangeLogEntry.fromRow(Map<String, dynamic> row) {
    final changes = (row['changes'] as Map?) ?? const {};
    final fields = <ChangedField>[];
    changes.forEach((field, value) {
      final pair = value is Map ? value : const {};
      fields.add(ChangedField(field.toString(), pair['old'], pair['new']));
    });
    fields.sort((a, b) => a.field.compareTo(b.field));

    return ChangeLogEntry(
      id: (row['id'] as num).toInt(),
      changedAt: DateTime.parse(row['changed_at'] as String).toLocal(),
      section: row['section'] as String? ?? '',
      area: row['area'] as String? ?? '',
      recordLabel: row['record_label'] as String? ?? '',
      parentLabel: row['parent_label'] as String? ?? '',
      isLine: row['is_line'] as bool? ?? false,
      action: row['action'] as String? ?? '',
      isAutomatic: row['is_automatic'] as bool? ?? false,
      fields: fields,
      actorName: row['actor_name'] as String? ?? '',
      actorRole: row['actor_role'] as String? ?? '',
    );
  }
}

/// What the user picked in the filter bar.
class ChangeLogFilter {
  const ChangeLogFilter({
    required this.from,
    required this.to,
    this.action,
    this.actorUid,
    this.search = '',
    this.showAutomatic = false,
    this.showLines = true,
  });

  final DateTime from; // first day
  final DateTime to; // last day (included)
  final String? action; // null = all
  final String? actorUid; // null = everyone
  final String search;
  final bool showAutomatic;
  final bool showLines;

  /// Changes when any filter changes, so the list knows it must reload.
  String get key => '$from|$to|$action|$actorUid|$search|$showAutomatic|$showLines';
}

class ChangeLogRepository {
  ChangeLogRepository(this._db);
  final SupabaseClient _db;

  static const pageSize = 50;

  /// Largest download in one file.
  static const maxExportEntries = 50000;

  /// Owner and admin only. The database decides (same rule as the RLS policy).
  Future<bool> canRead(String businessId) async {
    final result = await _db.rpc(
      'can_read_change_logs',
      params: {'p_business_id': businessId},
    );
    return result == true;
  }

  /// Is the change log on for this business? No row = off.
  Future<bool> isOn(String businessId) async {
    final row = await _db
        .from('change_log_settings')
        .select('is_on')
        .eq('business_id', businessId)
        .maybeSingle();
    return row?['is_on'] == true;
  }

  /// Turns the log on or off. The database refuses anyone but owner and admin.
  Future<void> setOn(String businessId, bool isOn) async {
    await _db.rpc(
      'set_change_log',
      params: {'p_business_id': businessId, 'p_is_on': isOn},
    );
  }

  /// True when this business has KOT or table entries, so those tabs are useful.
  Future<bool> hasRestaurantEntries(String businessId) async {
    final rows = await _db
        .from('change_logs')
        .select('id')
        .eq('business_id', businessId)
        .inFilter('area', ['kot', 'tables']).limit(1);
    return rows.isNotEmpty;
  }

  /// Team members for the "Changed by" filter: uid -> name.
  Future<Map<String, String>> members(String businessId) async {
    final rows = await _db
        .from('business_members')
        .select('uid, name, email')
        .eq('business_id', businessId);
    final result = <String, String>{};
    for (final row in rows) {
      final uid = row['uid'] as String?;
      if (uid == null) continue;
      final name = (row['name'] as String? ?? '').trim();
      final email = (row['email'] as String? ?? '').trim();
      result[uid] = name.isNotEmpty ? name : (email.isNotEmpty ? email : uid);
    }
    return result;
  }

  /// Newest first. Pass the last id you already have in [beforeId] for the next page.
  /// [area] = one tab, [section] = a whole section, both null = everything.
  Future<List<ChangeLogEntry>> fetch({
    required String businessId,
    required ChangeLogFilter filter,
    String? section,
    String? area,
    int? beforeId,
    int limit = pageSize,
  }) async {
    final firstDay =
        DateTime(filter.from.year, filter.from.month, filter.from.day);
    final dayAfterLast =
        DateTime(filter.to.year, filter.to.month, filter.to.day + 1);

    var query = _db
        .from('change_logs')
        .select()
        .eq('business_id', businessId)
        .gte('changed_at', firstDay.toUtc().toIso8601String())
        .lt('changed_at', dayAfterLast.toUtc().toIso8601String());

    if (section != null) query = query.eq('section', section);
    if (area != null) query = query.eq('area', area);
    if (filter.action != null) query = query.eq('action', filter.action!);
    if (filter.actorUid != null) {
      query = query.eq('actor_uid', filter.actorUid!);
    }
    if (!filter.showAutomatic) query = query.eq('is_automatic', false);
    if (!filter.showLines) query = query.eq('is_line', false);

    final search = filter.search.trim().toLowerCase();
    if (search.isNotEmpty) query = query.ilike('search_text', '%$search%');

    if (beforeId != null) query = query.lt('id', beforeId);

    final rows = await query.order('id', ascending: false).limit(limit);
    return rows.map(ChangeLogEntry.fromRow).toList();
  }

  /// Everything that matches the filter, for Excel. Stops at [maxExportEntries].
  Future<List<ChangeLogEntry>> fetchAll({
    required String businessId,
    required ChangeLogFilter filter,
    String? section,
    String? area,
  }) async {
    final all = <ChangeLogEntry>[];
    while (all.length < maxExportEntries) {
      final page = await fetch(
        businessId: businessId,
        filter: filter,
        section: section,
        area: area,
        beforeId: all.isEmpty ? null : all.last.id,
        limit: 500,
      );
      // Stop only on an empty page: the server may return fewer rows than asked
      if (page.isEmpty) break;
      all.addAll(page);
    }
    return all;
  }
}
