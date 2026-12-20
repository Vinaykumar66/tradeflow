// Sales Orders list (Phase B). Opened from Invoices → "Sales Orders".
// New SO = the normal invoice screen with document type "Sales Order".

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../../shared/widgets/draggable_fab.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/create_invoice_screen.dart';
import '../../purchase_orders/presentation/purchase_orders_screen.dart'
    show PoStatusChip;
import '../data/sales_order_repository.dart';
import '../../../core/router/app_router.dart';
import '../../../shared/utils/active_tab.dart';
import 'sales_order_screen.dart';

/// All sales orders of the active business (invalidate after a change)
final salesOrderListProvider =
    FutureProvider.autoDispose<List<Invoice>>((ref) async {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) return const [];
  return SalesOrderRepository().list(bizId);
});

Color soStatusColor(String s) => switch (s) {
      kSoPartInvoiced => Colors.orange,
      kStatusConverted => Colors.green,
      kStatusCancelled => Colors.red,
      _ => Colors.blue,
    };

class SalesOrdersScreen extends ConsumerStatefulWidget {
  const SalesOrdersScreen({super.key});
  @override
  ConsumerState<SalesOrdersScreen> createState() => _SalesOrdersScreenState();
}

class _SalesOrdersScreenState extends ConsumerState<SalesOrdersScreen> {
  String _query = '';
  String _filter = 'open';
  static const _filters = <String, String>{
    'open': 'Open',
    kSoPartInvoiced: 'Part invoiced',
    kStatusConverted: 'Invoiced',
    kStatusCancelled: 'Cancelled',
    'all': 'All',
  };

  bool _matches(Invoice s) {
    final st = s.status;
    final ok = switch (_filter) {
      'open' => st != kStatusConverted && st != kStatusCancelled,
      'all' => true,
      _ => st == _filter,
    };
    if (!ok) return false;
    final q = _query.trim().toLowerCase();
    return q.isEmpty ||
        s.invoiceNumber.toLowerCase().contains(q) ||
        (s.customerName ?? '').toLowerCase().contains(q);
  }

  Future<void> _newSo() async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => const CreateInvoiceScreen(
                initialDocType: kDocTypeSalesOrder)));
    ref.invalidate(salesOrderListProvider);
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final async = ref.watch(salesOrderListProvider);
    final canCreate = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.salesOrders, PermissionAction.create));
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    String d(DateTime x) => '${x.day}/${x.month}/${x.year}';

    final body = Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
              decoration: InputDecoration(
                  hintText: 'Search SO number or customer...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10))),
              onChanged: (v) => setState(() => _query = v))),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final e in _filters.entries)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                      label: Text(e.value),
                      selected: _filter == e.key,
                      onSelected: (_) => setState(() => _filter = e.key))),
          ])),
      Expanded(
          child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Could not load: $e')),
              data: (all) {
                final list = all.where(_matches).toList();
                if (list.isEmpty) {
                  return const Center(
                      child: Text('No sales orders',
                          style: TextStyle(color: Colors.grey)));
                }
                return RefreshIndicator(
                    onRefresh: () async =>
                        ref.invalidate(salesOrderListProvider),
                    child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final s = list[i];
                          return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              child: ListTile(
                                  title: Row(children: [
                                    Flexible(
                                        child: Text(s.invoiceNumber,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600))),
                                    const SizedBox(width: 8),
                                    PoStatusChip(soStatusLabel(s.status),
                                        soStatusColor(s.status)),
                                  ]),
                                  subtitle: Text(
                                      '${s.customerName ?? 'Walk-in'} · ${d(s.issueDate)}'),
                                  trailing: Text(money(s.total),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primary)),
                                  onTap: () async {
                                    await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                SalesOrderScreen(soId: s.id)));
                                    ref.invalidate(salesOrderListProvider);
                                  }));
                        }));
              })),
    ]);

    return Scaffold(
      // [kept from before] appBar: CustomAppBar(title: 'Sales Orders'),
      // As its own tab (request 5) there is no back arrow; opened from
      // Invoices it keeps one
      appBar: CustomAppBar(
          title: 'Sales Orders',
          showBackButton: activeTabPath(context) != AppRoutes.salesOrders),
      body: canCreate
          ? DraggableFabArea(
              fab: FloatingActionButton.extended(
                  heroTag: 'new_so',
                  onPressed: _newSo,
                  icon: const Icon(Icons.add),
                  label: const Text('New Sales Order')),
              child: body)
          : body,
    );
  }
}
