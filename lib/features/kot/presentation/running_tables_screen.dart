import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/shared/utils/active_tab.dart';
import 'package:tradeflow/shared/widgets/responsive_body.dart';
// Tables & KOT (hotels/restaurants).
// Grid of tables: free or busy (open KOTs, amount, minutes since first KOT).
//   • Free table → new KOT
//   • Busy table → its KOTs: add another KOT, cancel one, or make the bill
// Bill: tick the KOTs → optional tip (if on in Billing options) → ONE tax
// invoice → invoice screen (print / payment).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/business.dart';
import '../../../shared/models/invoice.dart';
import '../../admin/data/restaurant_table_repository.dart';
import '../../auth/application/auth_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/invoice_detail_screen.dart';
import '../application/kot_providers.dart';
import '../data/kot_printer.dart';
import '../data/kot_repository.dart';
import 'kot_screen.dart';

String _fmt(Business? biz, int paise) => CurrencyFormatter.format(paise,
    sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true);

class RunningTablesScreen extends ConsumerStatefulWidget {
  const RunningTablesScreen({super.key});
  @override
  ConsumerState<RunningTablesScreen> createState() =>
      _RunningTablesScreenState();
}

class _RunningTablesScreenState extends ConsumerState<RunningTablesScreen> {
  String _query = '';
  bool _busyOnly = false;

  void _openTable(RestaurantTable t, List<Invoice> kots) {
    if (kots.isEmpty) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => KotScreen(table: t)));
    } else {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => TableOrdersScreen(table: t)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final tablesAsync = ref.watch(activeTablesProvider);
    final kots = ref.watch(openKotsProvider).asData?.value ?? const <Invoice>[];
    final tab = activeTabPath(context);
    // Open KOTs grouped by table
    final byTable = <String, List<Invoice>>{};
    for (final k in kots) {
      if (k.tableId != null) (byTable[k.tableId!] ??= []).add(k);
    }

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Tables & KOT',
        showBackButton: tab == AppRoutes.kot ? false : true,
      ),
      body: tablesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (tables) {
          if (tables.isEmpty) {
            return const Center(
                child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                        'No tables yet. The owner or admin adds them in Admin → Tables.',
                        textAlign: TextAlign.center)));
          }
          final q = _query.trim().toLowerCase();
          final shown = tables
              .where((t) => q.isEmpty || t.tableNo.toLowerCase().contains(q))
              .where((t) => !_busyOnly || (byTable[t.id]?.isNotEmpty ?? false))
              .toList()
            ..sort((a, b) =>
                RestaurantTableRepository.naturalCompare(a.tableNo, b.tableNo));
          final busyCount = tables.where((t) => byTable[t.id] != null).length;

          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                decoration: InputDecoration(
                    hintText: 'Table number',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10))),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                FilterChip(
                    label: Text('All (${tables.length})'),
                    selected: !_busyOnly,
                    onSelected: (_) => setState(() => _busyOnly = false)),
                const SizedBox(width: 8),
                FilterChip(
                    label: Text('Running ($busyCount)'),
                    selected: _busyOnly,
                    onSelected: (_) => setState(() => _busyOnly = true)),
              ]),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.1),
                itemCount: shown.length,
                itemBuilder: (_, i) {
                  final t = shown[i];
                  final list = byTable[t.id] ?? const <Invoice>[];
                  final amount = list.fold<int>(0, (s, k) => s + k.total);
                  final since = list.isEmpty
                      ? null
                      : DateTime.now().difference(
                          list.first.createdAt ?? list.first.issueDate);
                  final busy = list.isNotEmpty;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _openTable(t, list),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: busy
                            ? AppColors.primary.withValues(alpha: 0.12)
                            : Colors.white,
                        border: Border.all(
                            color: busy
                                ? AppColors.primary
                                : Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(t.tableNo,
                                style: const TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            busy
                                ? '${list.length} KOT · ${_fmt(biz, amount)}'
                                : 'Free',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: busy ? AppColors.primary : Colors.grey),
                          ),
                          if (since != null)
                            Text('${since.inMinutes} min',
                                maxLines: 1,
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ── One table: its open KOTs, add KOT, cancel KOT, make the bill ─────────
class TableOrdersScreen extends ConsumerStatefulWidget {
  final RestaurantTable table;
  const TableOrdersScreen({super.key, required this.table});
  @override
  ConsumerState<TableOrdersScreen> createState() => _TableOrdersScreenState();
}

class _TableOrdersScreenState extends ConsumerState<TableOrdersScreen> {
  List<Invoice> _kots = []; // with items
  final Set<String> _ticked = {}; // KOTs included in the bill
  bool _loading = true;
  bool _billing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(kotRepositoryProvider);
      final ids = await repo.openKotIdsForTable(
          widget.table.businessId, widget.table.id);
      final full = await repo.getKotsWithItems(ids);
      if (!mounted) return;
      setState(() {
        _kots = full.where((k) => k.status == kStatusOpen).toList();
        _ticked
          ..clear()
          ..addAll(_kots.map((k) => k.id)); // all KOTs ticked by default
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _snack('Could not load KOTs: $e', error: true);
      }
    }
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m),
          backgroundColor: error ? AppColors.error : AppColors.success));

  Future<void> _addKot() async {
    final saved = await Navigator.push<Invoice>(context,
        MaterialPageRoute(builder: (_) => KotScreen(table: widget.table)));
    if (saved != null) await _load();
  }

  Future<void> _cancel(Invoice kot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel KOT ${KotRepository.shortNo(kot)}?'),
        content:
            const Text('It stays on record as cancelled and is not billed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancel KOT')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(kotRepositoryProvider).cancelKot(kot.id);
    setState(() {
      _kots.removeWhere((k) => k.id == kot.id);
      _ticked.remove(kot.id);
    });
  }

  // Optional tip in rupees → paise; null = cancelled
  Future<int?> _askTip(Business biz) async {
    final ctrl = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tip (optional)'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          decoration: InputDecoration(
              prefixText: '${biz.currencySymbol} ',
              hintText: '0',
              helperText: 'Not taxed. Leave empty for no tip.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Back')),
          FilledButton(
              onPressed: () => Navigator.pop(
                  ctx, ((double.tryParse(ctrl.text) ?? 0) * 100).round()),
              child: const Text('Make bill')),
        ],
      ),
    );
  }

  Future<void> _makeBill() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    final uid = ref.read(currentSupabaseUserProvider)?.id;
    if (biz == null || uid == null) return;
    final chosen = _kots.where((k) => _ticked.contains(k.id)).toList();
    if (chosen.isEmpty) {
      _snack('Tick at least one KOT', error: true);
      return;
    }
    var tip = 0;
    if (biz.tipsEnabled) {
      final t = await _askTip(biz);
      if (t == null) return; // Back pressed
      tip = t;
    }
    setState(() => _billing = true);
    try {
      final bill = await ref
          .read(kotRepositoryProvider)
          .convertToBill(biz: biz, kots: chosen, tipPaise: tip, createdBy: uid);
      if (!mounted) return;
      // Replace this screen with the new invoice (print / payment there)
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => InvoiceDetailScreen(invoice: bill)));
    } catch (e) {
      if (mounted) _snack('Could not make the bill: $e', error: true);
    } finally {
      if (mounted) setState(() => _billing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;

    final billTotal = _kots
        .where((k) => _ticked.contains(k.id))
        .fold<int>(0, (s, k) => s + k.total);

    return Scaffold(
      appBar: CustomAppBar(
          title: 'Table ${widget.table.tableNo}',
          showBackButton: true,
          actions: [
            IconButton(
                tooltip: 'Add KOT',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _addKot),
          ]),
      // Wide screens: centred and compact
      body: ResponsiveBody(
          maxWidth: 900,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _kots.isEmpty
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('No open KOTs on this table'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                            icon: const Icon(Icons.add),
                            label: const Text('New KOT'),
                            onPressed: _addKot),
                      ]),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        for (final k in _kots)
                          Card(
                            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                            child: Column(children: [
                              CheckboxListTile(
                                value: _ticked.contains(k.id),
                                onChanged: (v) => setState(() => v == true
                                    ? _ticked.add(k.id)
                                    : _ticked.remove(k.id)),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(
                                    'KOT ${KotRepository.shortNo(k)} · ${_fmt(biz, k.total)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text([
                                  if ((k.waiterName ?? '').isNotEmpty)
                                    [k.waiterCode, k.waiterName]
                                        .whereType<String>()
                                        .join(' – '),
                                  if ((k.notes ?? '').isNotEmpty)
                                    'Note: ${k.notes}',
                                ].join('\n')),
                                secondary: PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'cancel') return _cancel(k);
                                    final biz = ref
                                        .read(activeBusinessProvider)
                                        .asData
                                        ?.value;
                                    if (biz == null) return;
                                    try {
                                      await KotPrinter.print(k, biz);
                                    } catch (e) {
                                      _snack('Could not print: $e',
                                          error: true);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'print',
                                        child: Text('Reprint KOT')),
                                    PopupMenuItem(
                                        value: 'cancel',
                                        child: Text('Cancel KOT')),
                                  ],
                                ),
                              ),
                              for (final it in k.items)
                                ListTile(
                                  dense: true,
                                  title: Text(it.name),
                                  trailing: Text(
                                      '× ${it.quantity == it.quantity.roundToDouble() ? it.quantity.toStringAsFixed(0) : it.quantity}'),
                                ),
                            ]),
                          ),
                      ],
                    )),
      bottomNavigationBar: _kots.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    child: Text(
                        '${_ticked.length} of ${_kots.length} KOT · ${_fmt(biz, billTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  FilledButton.icon(
                    onPressed: _billing ? null : _makeBill,
                    icon: _billing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.receipt_long),
                    label: const Text('Make bill'),
                  ),
                ]),
              ),
            ),
    );
  }
}
