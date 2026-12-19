// GL accounts (D-44): simple chart of accounts used by PO lines and costs.

import '../../../core/supabase/supabase_client.dart';
import '../domain/purchase_order_models.dart';

class GlAccountRepository {
  Future<List<GlAccount>> list(String businessId,
      {bool activeOnly = false}) async {
    var q = supabase.from('gl_accounts').select().eq('business_id', businessId);
    if (activeOnly) q = q.eq('is_active', true);
    final rows = await q.order('code');
    return [for (final r in rows) GlAccount.fromMap(r)];
  }

  Future<void> save(GlAccount a) async {
    if (a.id.isEmpty) {
      await supabase.from('gl_accounts').insert(a.toInsertMap());
    } else {
      await supabase
          .from('gl_accounts')
          .update(a.toInsertMap())
          .eq('id', a.id);
    }
  }

  /// A few common accounts so a new business can start at once.
  /// Codes that already exist are skipped.
  Future<int> addStarterAccounts(String businessId) async {
    const starter = [
      ('5100', 'Freight inward', 'expense'),
      ('5110', 'Packing charges', 'expense'),
      ('5120', 'Insurance on purchases', 'expense'),
      ('5130', 'Loading and unloading', 'expense'),
      ('5200', 'Office expenses', 'expense'),
      ('5210', 'Repairs and maintenance', 'expense'),
      ('5220', 'Rent', 'expense'),
      ('5230', 'Electricity', 'expense'),
      ('5240', 'Consumables', 'expense'),
      ('1500', 'Furniture and fixtures', 'asset'),
      ('1510', 'Computers and equipment', 'asset'),
    ];
    final existing = {for (final a in await list(businessId)) a.code};
    final rows = [
      for (final s in starter)
        if (!existing.contains(s.$1))
          {
            'business_id': businessId,
            'code': s.$1,
            'name': s.$2,
            'account_type': s.$3,
          }
    ];
    if (rows.isNotEmpty) await supabase.from('gl_accounts').insert(rows);
    return rows.length;
  }
}
