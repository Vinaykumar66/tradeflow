// GOODS RECEIPT tab (own permission: AppScreenKeys.goodsReceipts)
// For store keepers / site staff who accept goods and services but may NOT
// see PO prices: no rates or amounts are shown anywhere on this screen.
//   • To receive – released POs with open lines → "Receive" (goods receipt
//                  for stock lines, service acceptance for GL/service lines)
//   • Receipts   – latest receipts; reverse one (needs Delete)
// Stock goes up at receipt (D-43, trigger grn_item_sync).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';
import 'goods_receipt_sheet.dart';

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _d(DateTime? d) => d == null ? '' : '${d.day}/${d.month}/${d.year}';

class GoodsReceiptsScreen extends ConsumerStatefulWidget {
  const GoodsReceiptsScreen({super.key});
  @override
  ConsumerState<GoodsReceiptsScreen> createState() =>
      _GoodsReceiptsScreenState();
}

class _GoodsReceiptsScreenState extends ConsumerState<GoodsReceiptsScreen> {
  final _repo = PurchaseOrderRepository();
  Future<List<PurchaseOrder>>? _open;
  Future<List<({GoodsReceipt grn, String poId, String poNumber, String vendor})>>?
      _done;
  String? _bizId;
  String _q = '';

  void _reload() {
    if (_bizId == null) return;
    setState(() {
      _open = _repo.openForReceipt(_bizId!);
      _done = _repo.recentReceipts(_bizId!);
    });
  }

  void _toast(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));

  bool _match(String text) =>
      _q.trim().isEmpty || text.toLowerCase().contains(_q.trim().toLowerCase());

  Future<void> _receive(PurchaseOrder po) async {
    if (await showGoodsReceiptSheet(context, po)) {
      _toast('Receipt saved – stock updated');
      _reload();
    }
  }

  Future<void> _reverse(GoodsReceipt g, String poId) async {
    try {
      // a received quantity that is already billed cannot be taken back
      final po = await _repo.fetchFull(poId);
      for (final gl in g.lines) {
        final line = po?.lines.where((l) => l.id == gl.poItemId).firstOrNull;
        if (line != null && line.billedQty > line.receivedQty - gl.quantity) {
          _toast('${line.name} from this receipt is already billed. '
              'The bill must be deleted first.', error: true);
          return;
        }
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('Reverse ${g.grnNumber}?'),
                  content: const Text(
                      'The stock this receipt added is taken out again.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('No')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Reverse')),
                  ]));
      if (ok != true) return;
      await _repo.reverseReceipt(g.id);
      _toast('Receipt reversed');
      _reload();
    } catch (e) {
      _toast('Could not reverse: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
    if (bizId != null && bizId != _bizId) {
      _bizId = bizId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
    }
    final canPost = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.goodsReceipts, PermissionAction.create));
    final canReverse = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.goodsReceipts, PermissionAction.delete));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: CustomAppBar(
            title: 'Goods Receipt',
            showBackButton: false,
            bottom: const TabBar(tabs: [
              Tab(text: 'To receive'),
              Tab(text: 'Receipts'),
            ])),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                  decoration: InputDecoration(
                      hintText: 'Search PO number, vendor or item...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10))),
                  onChanged: (v) => setState(() => _q = v))),
          Expanded(
              child: TabBarView(children: [
            _toReceive(canPost),
            _receipts(canReverse),
          ])),
        ]),
      ),
    );
  }

  // Cards: two per row on wide screens, one per row on phones
  Widget _cards(List<Widget> cards) => LayoutBuilder(builder: (_, c) {
        final two = c.maxWidth >= 900;
        final w = two ? (c.maxWidth - 36) / 2 : c.maxWidth - 24;
        return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              for (final card in cards) SizedBox(width: w, child: card)
            ]));
      });

  Widget _toReceive(bool canPost) => FutureBuilder<List<PurchaseOrder>>(
      future: _open,
      builder: (_, snap) {
        if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final pos = snap.data!
            .where((p) =>
                p.lines.any((l) => l.openToReceive > 0) &&
                (_match(p.poNumber) ||
                    _match(p.vendorName ?? '') ||
                    p.lines.any((l) => _match(l.name))))
            .toList();
        if (pos.isEmpty) {
          return const Center(
              child: Text('Nothing waiting to be received',
                  style: TextStyle(color: Colors.grey)));
        }
        final today = DateTime.now();
        return _cards([
          for (final p in pos)
            Card(
                margin: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text('${p.poNumber} · ${p.vendorName ?? ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600))),
                            if (canPost)
                              TextButton.icon(
                                  icon: const Icon(Icons.move_to_inbox_outlined),
                                  label: const Text('Receive'),
                                  onPressed: () => _receive(p)),
                          ]),
                          if (p.deliveryDate != null)
                            Text('Due ${_d(p.deliveryDate)}',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: p.deliveryDate!.isBefore(DateTime(
                                            today.year, today.month, today.day))
                                        ? Colors.red
                                        : Colors.grey)),
                          const Divider(),
                          for (final l in p.lines.where((l) => l.openToReceive > 0))
                            Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(children: [
                                  Icon(
                                      l.accountType == kAcctGl
                                          ? Icons.handyman_outlined
                                          : Icons.inventory_2_outlined,
                                      size: 16,
                                      color: Colors.grey),
                                  const SizedBox(width: 6),
                                  Expanded(
                                      child: Text(
                                          '${l.name}${l.accountType == kAcctGl ? ' (service / expense)' : ''}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis)),
                                  Text('${_n(l.openToReceive)} ${l.unit} open',
                                      style: const TextStyle(fontSize: 12)),
                                ])),
                        ]))),
        ]);
      });

  Widget _receipts(bool canReverse) => FutureBuilder(
      future: _done,
      builder: (_, snap) {
        if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!
            .where((r) =>
                _match(r.grn.grnNumber) ||
                _match(r.poNumber) ||
                _match(r.vendor) ||
                r.grn.lines.any((l) => _match(l.name)))
            .toList();
        if (list.isEmpty) {
          return const Center(
              child: Text('No receipts yet', style: TextStyle(color: Colors.grey)));
        }
        return _cards([
          for (final r in list)
            Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                    title: Text('${r.grn.grnNumber} · ${_d(r.grn.receiptDate)}'),
                    subtitle: Text([
                      '${r.poNumber} · ${r.vendor}',
                      for (final l in r.grn.lines) '${l.name}: ${_n(l.quantity)}',
                      if ((r.grn.deliveryNote ?? '').isNotEmpty)
                        'Challan ${r.grn.deliveryNote}',
                    ].join('\n')),
                    trailing: canReverse
                        ? IconButton(
                            tooltip: 'Reverse receipt',
                            icon: const Icon(Icons.undo),
                            onPressed: () => _reverse(r.grn, r.poId))
                        : null)),
        ]);
      });
}
