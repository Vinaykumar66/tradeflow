// Purchase Orders list: search + status filter chips.
// Route: AppRoutes.purchaseOrders (guarded by RequirePermission in the router)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../../shared/widgets/draggable_fab.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../application/purchase_order_providers.dart';
import '../domain/purchase_order_models.dart';

/// Colour of a status chip
Color poStatusColor(String s) => switch (s) {
      kPoDraft => Colors.grey,
      kPoReleased => Colors.blue,
      kPoPartReceived => Colors.orange,
      kPoReceived => Colors.green,
      kPoClosed => Colors.blueGrey,
      kPoCancelled => Colors.red,
      _ => Colors.grey,
    };

class PoStatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const PoStatusChip(this.label, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10)),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 11, color: color, fontWeight: FontWeight.w600)),
      );
}

class PurchaseOrdersScreen extends ConsumerStatefulWidget {
  const PurchaseOrdersScreen({super.key});
  @override
  ConsumerState<PurchaseOrdersScreen> createState() =>
      _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends ConsumerState<PurchaseOrdersScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  // 'open' = released / part received / received, 'all' = everything
  String _filter = 'open';

  static const _filters = <String, String>{
    'open': 'Open',
    kPoDraft: 'Draft',
    'to_bill': 'To bill',
    kPoClosed: 'Closed',
    kPoCancelled: 'Cancelled',
    'all': 'All',
    'deleted': 'Deleted', // request 3
  };

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matches(PurchaseOrder po) {
    // request 3: deleted POs show only in the Deleted section
    if (_filter == 'deleted') {
      if (!po.isDeleted) return false;
    } else if (po.isDeleted) {
      return false;
    }
    switch (_filter) {
      case 'deleted':
        break;
      case 'open':
        if (!po.isOpen) return false;
      case 'to_bill':
        if (!po.isOpen || po.billingStatus == kBillFull) return false;
      case 'all':
        break;
      default:
        if (po.status != _filter) return false;
    }
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return po.poNumber.toLowerCase().contains(q) ||
        (po.vendorName ?? '').toLowerCase().contains(q) ||
        (po.reference ?? '').toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final async = ref.watch(purchaseOrderListProvider);
    final canCreate = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchaseOrders, PermissionAction.create));
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    String d(DateTime x) => '${x.day}/${x.month}/${x.year}';

    final body = Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                  hintText: 'Search PO number, vendor, reference...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _query = '';
                              }))
                      : null,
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
        ]),
      ),
      Expanded(
          child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load: $e')),
        data: (all) {
          final list = all.where(_matches).toList();
          if (list.isEmpty) {
            return Center(
                child: Text(
                    all.isEmpty
                        ? 'No purchase orders yet'
                        : 'No purchase orders match',
                    style: const TextStyle(color: Colors.grey)));
          }
          return ListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final po = list[i];
                return Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: ListTile(
                        title: Row(children: [
                          Flexible(
                              child: Text(po.poNumber,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600))),
                          const SizedBox(width: 8),
                          if (po.isDeleted)
                            const PoStatusChip('Deleted', Colors.red),
                          if (po.isDeleted) const SizedBox(width: 4),
                          PoStatusChip(poStatusLabel(po.status),
                              poStatusColor(po.status)),
                        ]),
                        subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(po.vendorName ?? '-',
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(
                                  '${d(po.poDate)}'
                                  '${po.isOpen ? '  ·  ${billStatusLabel(po.billingStatus)}' : ''}',
                                  style: const TextStyle(fontSize: 12)),
                            ]),
                        trailing: Text(money(po.total),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary)),
                        onTap: () => context.push(AppRoutes.purchaseOrderEdit,
                            extra: po.id)));
              });
        },
      )),
    ]);

    return Scaffold(
      appBar: CustomAppBar(title: 'Purchase Orders'),
      body: canCreate
          ? DraggableFabArea(
              fab: FloatingActionButton.extended(
                  heroTag: 'new_po',
                  onPressed: () => context.push(AppRoutes.purchaseOrderEdit),
                  icon: const Icon(Icons.add),
                  label: const Text('New PO')),
              child: body)
          : body,
    );
  }
}
