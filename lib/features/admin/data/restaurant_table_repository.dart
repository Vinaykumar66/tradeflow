import 'package:flutter/foundation.dart';
// Fixed list of restaurant tables (table restaurant_tables).
// Kept by the owner/admin; waiters pick a table when taking a KOT.

import '../../../core/supabase/supabase_client.dart';

class RestaurantTable {
  final String id;
  final String businessId;
  final String tableNo; // e.g. T1, 12, AC-3
  final String? area; // e.g. AC hall, Garden
  final int? seats;
  final int sortOrder;
  final bool isActive;

  const RestaurantTable({
    required this.id,
    required this.businessId,
    required this.tableNo,
    this.area,
    this.seats,
    this.sortOrder = 0,
    this.isActive = true,
  });

  factory RestaurantTable.fromRow(Map<String, dynamic> r) => RestaurantTable(
        id: r['id'] as String,
        businessId: r['business_id'] as String,
        tableNo: r['table_no'] as String,
        area: r['area'] as String?,
        seats: r['seats'] as int?,
        sortOrder: r['sort_order'] as int? ?? 0,
        isActive: r['is_active'] as bool? ?? true,
      );

  // "T1 · AC hall · 4 seats"
  String get displayLabel => [
        tableNo,
        if (area != null && area!.isNotEmpty) area!,
        if (seats != null) '$seats seats',
      ].join(' · ');
}

class TableException implements Exception {
  final String message;
  TableException(this.message);
  @override
  String toString() => message;
}

class RestaurantTableRepository {
  Stream<List<RestaurantTable>> streamTables(String businessId) => supabase
      .from('restaurant_tables')
      .stream(primaryKey: ['id'])
      .eq('business_id', businessId)
      .map((rows) {
        final list = rows.map(RestaurantTable.fromRow).toList();
        // Order: sort order, then table number (T2 before T10)
        list.sort((a, b) {
          if (a.sortOrder != b.sortOrder) {
            return a.sortOrder.compareTo(b.sortOrder);
          }
          return naturalCompare(a.tableNo, b.tableNo);
        });
        return list;
      });

  // Add a new table or update an existing one (id == null → new)
  Future<void> saveTable({
    String? id,
    required String businessId,
    required String tableNo,
    String? area,
    int? seats,
    int sortOrder = 0,
    bool isActive = true,
  }) async {
    final map = {
      'business_id': businessId,
      'table_no': tableNo.trim().toUpperCase(),
      'area': (area == null || area.trim().isEmpty) ? null : area.trim(),
      'seats': seats,
      'sort_order': sortOrder,
      'is_active': isActive,
    };
    try {
      if (id == null) {
        await supabase.from('restaurant_tables').insert(map);
      } else {
        await supabase.from('restaurant_tables').update(map).eq('id', id);
      }
    } catch (e) {
      if (e.toString().contains('restaurant_tables_no_uniq')) {
        throw TableException('Table "${map['table_no']}" already exists.');
      }
      rethrow;
    }
  }

  Future<void> setActive(String id, bool active) => supabase
      .from('restaurant_tables')
      .update({'is_active': active}).eq('id', id);

  // Old bills keep their table number (snapshot), so deleting is safe.
  Future<void> deleteTable(String id) =>
      supabase.from('restaurant_tables').delete().eq('id', id);

  // Delete several tables (checkbox selection), one by one.
  // (One request with all ids gave "400 Bad Request" – fixed 17.12.2026)
  // Returns how many were deleted; throws with the first real error.
  Future<int> deleteTables(List<String> ids) async {
    var deleted = 0;
    Object? firstError;
    for (final id in ids) {
      try {
        await supabase.from('restaurant_tables').delete().eq('id', id);
        deleted++;
      } catch (e) {
        debugPrint('Delete table $id failed: $e');
        firstError ??= e;
      }
    }
    if (firstError != null) {
      throw TableException(
          '$deleted of ${ids.length} deleted. Error: $firstError');
    }
    return deleted;
  }

  // Adds T1..Tn in one go (skips numbers that already exist)
  Future<int> addRange({
    required String businessId,
    required String prefix,
    required int from,
    required int to,
    required Set<String> existing,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var n = from; n <= to; n++) {
      final no = '${prefix.trim().toUpperCase()}$n';
      if (existing.contains(no)) continue;
      rows.add({
        'business_id': businessId,
        'table_no': no,
        'sort_order': n,
        'is_active': true,
      });
    }
    if (rows.isEmpty) return 0;
    await supabase.from('restaurant_tables').insert(rows);
    return rows.length;
  }

  // Compares "T2" and "T10" by their number part
  static int naturalCompare(String a, String b) {
    final ra = RegExp(r'^(\D*)(\d+)$').firstMatch(a);
    final rb = RegExp(r'^(\D*)(\d+)$').firstMatch(b);
    if (ra != null && rb != null && ra.group(1) == rb.group(1)) {
      return int.parse(ra.group(2)!).compareTo(int.parse(rb.group(2)!));
    }
    return a.compareTo(b);
  }
}
