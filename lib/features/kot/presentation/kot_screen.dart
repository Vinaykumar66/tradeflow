import 'package:tradeflow/shared/widgets/responsive_body.dart';
// New KOT for one table: waiter → items (short code search) → Save.
// Waiter comes from Billing options:
//   'login'    → the logged-in member (their staff code is added automatically)
//   'dropdown' → pick the waiter from the list of active members

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/models/product.dart';
import '../../admin/data/restaurant_table_repository.dart';
import '../../auth/application/auth_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/widgets/product_picker_sheet.dart';
import '../application/kot_providers.dart';
import '../data/kot_printer.dart';
import '../../catalog/data/bundle_repository.dart';
import '../data/kot_repository.dart';

class KotScreen extends ConsumerStatefulWidget {
  final RestaurantTable table;
  const KotScreen({super.key, required this.table});

  @override
  ConsumerState<KotScreen> createState() => _KotScreenState();
}

class _KotScreenState extends ConsumerState<KotScreen> {
  List<InvoiceItem> _items = [];
  final _noteCtrl = TextEditingController();
  KotWaiter? _waiter; // chosen / logged-in waiter
  List<KotWaiter> _waiters = []; // dropdown mode
  bool _loadingWaiter = true;
  String? _myUid; // logged-in user, marked "(you)" in the waiter list
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadWaiter();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWaiter() async {
    final biz = await ref.read(activeBusinessProvider.future);
    final uid = ref.read(currentSupabaseUserProvider)?.id;
    if (biz == null || uid == null) return;
    final repo = ref.read(kotRepositoryProvider);
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // try {
    //   if (biz.waiterPickMode == 'dropdown') {
    //     _waiters = await repo.activeWaiters(biz.id);
    //   } else {
    //     _waiter = await repo.waiterForUser(biz.id, uid);
    //     // Not found as a member (should not happen): let them pick
    //     if (_waiter == null) _waiters = await repo.activeWaiters(biz.id);
    //   }
    // } catch (e) {
    // ↑↑ [kept from before] end
    // Waiter list is always shown and can always be changed.
    // Default = the logged-in member, but only when they have a waiter
    // code. No code (e.g. owner/cashier taking the order) = pick one.
    try {
      _waiters = await repo.activeWaiters(biz.id);
      final me = _waiters.where((w) => w.uid == uid).toList();
      if (me.isNotEmpty && (me.first.code ?? '').trim().isNotEmpty) {
        _waiter = me.first;
      }
      _myUid = uid;
    } catch (e) {
      debugPrint('Waiter load failed: $e');
    }
    if (mounted) setState(() => _loadingWaiter = false);
  }

  // Bundle / combo: its items go on the KOT (kitchen sees the dishes)
  Future<void> _addBundle(Product bundle) async {
    try {
      final lines = await BundleRepository().expand(bundle);
      if (!mounted) return;
      if (lines.isEmpty) {
        _snack('"${bundle.name}" has no items yet', error: true);
        return;
      }
      setState(() => _items = [..._items, ...lines]);
    } catch (e) {
      if (mounted) _snack('Could not add the bundle: $e', error: true);
    }
  }

  // Add a product (or +1 if it is already on this KOT)
  void _addProduct(Product p) {
    if (p.isBundle) {
      _addBundle(p);
      return;
    }
    final i = _items.indexWhere((it) => it.productId == p.id);
    setState(() {
      if (i >= 0) {
        _items[i] = _items[i].copyWith(quantity: _items[i].quantity + 1);
        _items = [..._items];
      } else {
        _items = [
          ..._items,
          InvoiceItem(
            id: '',
            invoiceId: '',
            businessId: p.businessId,
            productId: p.id,
            name: p.name,
            unit: p.unit ?? 'plate',
            unitPrice: p.sellingPrice,
            mrp: p.mrp,
            taxRate: p.taxRate,
            taxInclusive: p.taxInclusive,
            quantity: 1,
            hsnSacCode: p.hsnSacCode,
            commodityCode: p.commodityCode,
          ),
        ];
      }
    });
  }

  void _changeQty(int index, double delta) {
    final q = _items[index].quantity + delta;
    setState(() {
      if (q <= 0) {
        _items = [..._items]..removeAt(index);
      } else {
        _items = [..._items]..[index] = _items[index].copyWith(quantity: q);
      }
    });
  }

  Future<void> _pickItems() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    await ProductPickerSheet.show(
        context: context, bizId: bizId, onSelect: _addProduct);
  }

  Future<void> _save() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    final uid = ref.read(currentSupabaseUserProvider)?.id;
    if (biz == null || uid == null) return;
    if (_waiter == null) {
      _snack('Choose the waiter first', error: true);
      return;
    }
    if (_items.isEmpty) {
      _snack('Add at least one item', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final kot = await ref.read(kotRepositoryProvider).createKot(
            biz: biz,
            table: widget.table,
            waiter: _waiter!,
            items: _items,
            createdBy: uid,
            kitchenNote: _noteCtrl.text,
          );
      if (!mounted) return;
      // Kitchen copy. A printer problem must not lose the saved KOT.
      var printNote = '';
      try {
        await KotPrinter.print(kot, biz);
      } catch (e) {
        printNote = ' (not printed: $e)';
      }
      if (!mounted) return;
      _snack(
          'KOT ${KotRepository.shortNo(kot)} saved for table '
          '${widget.table.tableNo}$printNote',
          error: printNote.isNotEmpty);
      Navigator.pop(context, kot);
    } catch (e) {
      if (mounted) _snack('Could not save KOT: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m),
          backgroundColor: error ? AppColors.error : AppColors.success));

  Widget _waiterSection() {
    if (_loadingWaiter) {
      return const ListTile(
          leading: Icon(Icons.person_outline), title: Text('Loading waiter…'));
    }
    if (_waiters.isNotEmpty) {
      // Dropdown mode: pick the waiter (name + code)
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: ButtonTheme(
          alignedDropdown: true,
          child: DropdownButtonFormField<String>(
            borderRadius: BorderRadius.circular(20),
            isExpanded: true,
            initialValue: _waiter?.uid,
            // decoration: const InputDecoration(
            //     labelText: 'Waiter *', border: OutlineInputBorder()),
            decoration: InputDecoration(
                labelText: 'Waiter *',
                helperText: _waiter == null
                    ? 'You have no waiter code – choose who takes this order'
                    : 'Change it if another waiter takes this order',
                border: const OutlineInputBorder()),
            items: [
              for (final w in _waiters)
                // DropdownMenuItem(value: w.uid, child: Text(w.label)),
                DropdownMenuItem(
                    value: w.uid,
                    child: Text(
                        '${(w.code ?? '').isEmpty ? '(no code) ' : ''}${w.label}'
                        '${w.uid == _myUid ? ' (you)' : ''}',
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (uid) => setState(
                () => _waiter = _waiters.firstWhere((w) => w.uid == uid)),
          ),
        ),
      );
    }
    if (_waiter == null) {
      return const ListTile(
          leading: Icon(Icons.error_outline),
          title: Text('No active team members found to take the order'));
    }
    return ListTile(
      leading: const Icon(Icons.person_outline),
      title: Text('Waiter: ${_waiter!.label}'),
      subtitle: (_waiter!.code ?? '').isEmpty
          ? const Text('No waiter code yet – Admin → Team members → Set code')
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    String fmt(int p) => CurrencyFormatter.format(p,
        sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true);
    final total = _items.fold<int>(
        0, (s, it) => s + it.recalculate().lineTotal); // display only

    return Scaffold(
      appBar: CustomAppBar(title: 'KOT · Table ${widget.table.tableNo}'),
      body: ResponsiveBody(
          maxWidth: 760,
          child: Column(children: [
            _waiterSection(),
            // Search by short code / name → adds the item
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.search),
                label: const Text('Add item (short code, name…)'),
                onPressed: _pickItems,
              ),
            ),
            Expanded(
              child: _items.isEmpty
                  ? const Center(
                      child: Text('No items yet',
                          style: TextStyle(color: Colors.grey)))
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final it = _items[i];
                        return ListTile(
                          title: Text(it.name,
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(fmt(it.unitPrice)),
                          trailing:
                              Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                                tooltip: 'Less',
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => _changeQty(i, -1)),
                            Text(
                                it.quantity == it.quantity.roundToDouble()
                                    ? it.quantity.toStringAsFixed(0)
                                    : it.quantity.toString(),
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                            IconButton(
                                tooltip: 'More',
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => _changeQty(i, 1)),
                          ]),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                    labelText: 'Note for kitchen (optional)',
                    hintText: 'e.g. less spicy, no onion',
                    border: OutlineInputBorder(),
                    isDense: true),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    child: Text('${_items.length} items · ${fmt(total)}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                    label: const Text('Save KOT'),
                  ),
                ]),
              ),
            ),
          ])),
    );
  }
}
