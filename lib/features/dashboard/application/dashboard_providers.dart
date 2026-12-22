import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/invoice.dart';
part 'dashboard_providers.g.dart';

class DashboardStats {
  final int revenueToday;
  final int revenueWeek;
  final int revenueMonth;
  final int totalOutstanding;
  final int overdueAmount;
  final int invoiceCountMonth;
  final int lowStockCount;
  final int outOfStockCount;
  final int draftInvoiceCount;
  final int totalPayables;
  const DashboardStats({
    this.revenueToday = 0,
    this.revenueWeek = 0,
    this.revenueMonth = 0,
    this.totalOutstanding = 0,
    this.overdueAmount = 0,
    this.invoiceCountMonth = 0,
    this.lowStockCount = 0,
    this.outOfStockCount = 0,
    this.draftInvoiceCount = 0,
    this.totalPayables = 0,
  });
}

@riverpod
Future<DashboardStats> dashboardStats(DashboardStatsRef ref) async {
//rebuild when business changes
  final biz = ref.watch(activeBusinessProvider).asData?.value;
  if (biz == null) return const DashboardStats();
  final bizId = biz.id;
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();
  final weekStart = now
          .subtract(Duration(days: now.weekday - 1))
          .toLocal()
          .toString()
          .substring(0, 10) +
      'T00:00:00';
  final monthStart = DateTime(now.year, now.month, 1).toIso8601String();

  //Run all queries in parallel
  final results = await Future.wait([
    //Revenue today (paid invoices)
    _sumInvoices(bizId, todayStart, null, kStatusPaid),
    //Revnue this week
    _sumInvoices(bizId, weekStart, null, kStatusPaid),
    //Revenuw this month
    _sumInvoices(bizId, monthStart, null, kStatusPaid),
    //Total outstanding across alll customers
    _sumOutstanding(bizId),
    //Overdue amount
    _sumOverdue(bizId),
    //invoice count this month
    _countInvoices(bizId, monthStart),
    //Low stock products
    _countLowStock(bizId),
    //out of stock
    _countOutOfStock(bizId),
    //draft invoices
    _countDrafts(bizId),
    //Vendor payables
    _sumVendorPayables(bizId),
    //credit notes
    _sumCreditNotes(bizId, todayStart, null),
    _sumCreditNotes(bizId, weekStart, null),
    _sumCreditNotes(bizId, monthStart, null),
  ]);
  return DashboardStats(
    revenueToday: results[0] - results[10],
    revenueWeek: results[1] - results[11],
    revenueMonth: results[2] - results[12],
    totalOutstanding: results[3],
    overdueAmount: results[4],
    invoiceCountMonth: results[5],
    lowStockCount: results[6],
    outOfStockCount: results[7],
    draftInvoiceCount: results[8],
    totalPayables: results[9],
  );
}

Future<int> _sumInvoices(
    String bizId, String from, String? to, String status) async {
  var q = supabase
      .from('invoices')
      .select('total')
      .eq('business_id', bizId)
      .eq('document_type', kDocTypeInvoice) // only tax invoices are revenue
      .eq('status', status)
      .isFilter('deleted_at', null) // R-43
      .gte('created_at', from);
  if (to != null) q = q.lte('created_at', to);
  final rows = await q;
  return rows.fold<int>(0, (s, r) => s + ((r['total'] as num?)?.toInt() ?? 0));
}

Future<int> _sumOutstanding(String bizId) async {
  final rows = await supabase
      .from('customers')
      .select('outstanding')
      .eq('business_id', bizId)
      .eq('is_active', true)
      .gt('outstanding', 0);
  return rows.fold<int>(
      0, (s, r) => s + ((r['outstanding'] as num?)?.toInt() ?? 0));
}

Future<int> _sumOverdue(String bizId) async {
  final now = DateTime.now().toIso8601String();
  final rows = await supabase
      .from('invoices')
      // FIX: the column is amount_paid ('paid_amount' does not exist);
      // only real tax invoices can be overdue
      // [kept from before] .select('total, paid_amount')
      .select('total, amount_paid')
      .eq('business_id', bizId)
      .eq('document_type', kDocTypeInvoice)
      .isFilter('deleted_at', null) // R-43
      .lt('due_date', now)
      .not('status', 'in',
          '(${kStatusPaid},${kStatusCancelled},${kStatusDraft})');
  return rows.fold<int>(
      0,
      (s, r) =>
          s +
          (((r['total'] as num?)?.toInt() ?? 0) -
              // [kept from before] ((r['paid_amount'] as num?)?.toInt() ?? 0)));
              ((r['amount_paid'] as num?)?.toInt() ?? 0)));
}

Future<int> _countInvoices(String bizId, String from) async {
  final rows = await supabase
      .from('invoices')
      .select('id')
      .eq('business_id', bizId)
      // tax invoices only (not quotations, KOTs, sales orders …)
      .eq('document_type', kDocTypeInvoice)
      .neq('status', kStatusCancelled)
      .isFilter('deleted_at', null) // R-43
      .gte('created_at', from);
  return rows.length;
}

Future<int> _countLowStock(String bizId) async {
  final rows = await supabase
      .from('products')
      .select('id, stock_qty, reorder_level')
      .eq('business_id', bizId)
      .eq('is_active', true)
      .eq('track_inventory', true)
      .gt('stock_qty', 0);
  return rows
      // FIX: stock is a decimal since 2026-12-21 (G-34); 'as int' failed
      // [kept from before] .where((r) => (r['stock_qty'] as int) <= (r['reorder_level'] as int))
      .where((r) =>
          ((r['stock_qty'] as num?) ?? 0) <= ((r['reorder_level'] as num?) ?? 0))
      .length;
}

Future<int> _countOutOfStock(String bizId) async {
  final rows = await supabase
      .from('products')
      .select('id')
      .eq('business_id', bizId)
      .eq('is_active', true)
      .eq('track_inventory', true)
      .lte('stock_qty', 0);
  return rows.length;
}

Future<int> _countDrafts(String bizId) async {
  final rows = await supabase
      .from('invoices')
      .select('id')
      .eq('business_id', bizId)
      .eq('document_type', kDocTypeInvoice) // draft tax invoices
      .eq('status', kStatusDraft)
      .isFilter('deleted_at', null); // R-43
  return rows.length;
}

Future<int> _sumVendorPayables(String bizId) async {
  final rows = await supabase
      .from('vendors')
      .select('outstanding')
      .eq('business_id', bizId)
      .eq('is_active', true)
      .gt('outstanding', 0);
  return rows.fold<int>(
      0, (s, r) => s + ((r['outstanding'] as num?)?.toInt() ?? 0));
}

Future<int> _sumCreditNotes(String bizId, String from, String? to) async {
  var q = supabase
      .from('invoices')
      .select('total')
      .eq('business_id', bizId)
      .eq('document_type', kDocTypeCreditNote)
      .neq('status', kStatusCancelled)
      .isFilter('deleted_at', null) // R-43
      .gte('issue_date', from);
  if (to != null) q = q.lte('issue_date', to);
  final rows = await q;
  return rows.fold<int>(0, (s, r) => s + ((r['total'] as num?)?.toInt() ?? 0));
}
