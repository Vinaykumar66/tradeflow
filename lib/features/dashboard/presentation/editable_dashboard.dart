// EDITABLE DASHBOARD (request 4)
// • Tiles: figures (revenue, receivables, payables, stock), shortcuts
//   (new invoice, new PO, goods receipt …) and the recent-invoices list.
// • "Edit" → drag a tile onto another to move it (phones: press and hold),
//   ◀ ▶ to nudge, ⤢ to make it 1 or 2 columns wide, ✕ to remove,
//   "Add tile" to bring one back, "Reset" for the standard layout.
// • Saved per user and business in user_dashboard_layouts, so it follows
//   the user to every device.
// • A tile shows only if the role may use it (Permission Settings);
//   owner/admin see all (D-28).
// • Grid: 2 columns on phones, 4 on tablets, 6 on wide screens.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/business.dart';
import '../../../shared/models/invoice.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/application/invoice_providers.dart';
import '../../invoices/presentation/create_invoice_screen.dart';
import '../../purchase_orders/presentation/bill_against_po_screen.dart';
import '../application/dashboard_providers.dart';

// ── tile catalogue ────────────────────────────────────────────────────────
enum DashKind { stat, shortcut, recent }

class DashTileDef {
  final String id;
  final String title;
  final IconData icon;
  final Color color;
  final DashKind kind;
  final String? screenKey; // permission needed (null = anyone on Dashboard)
  final PermissionAction action;
  final bool restaurantOnly;
  const DashTileDef(this.id, this.title, this.icon, this.color, this.kind,
      {this.screenKey,
      this.action = PermissionAction.view,
      this.restaurantOnly = false});
}

const kDashTiles = <DashTileDef>[
  // shortcuts
  DashTileDef('new_invoice', 'New Invoice', Icons.add_circle_outline,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.invoices, action: PermissionAction.create),
  DashTileDef('new_quotation', 'New Quotation', Icons.request_quote_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.invoices, action: PermissionAction.create),
  DashTileDef('new_so', 'New Sales Order', Icons.shopping_bag_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.salesOrders, action: PermissionAction.create),
  DashTileDef('add_product', 'Add Product', Icons.storefront_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.catalog, action: PermissionAction.create),
  DashTileDef('add_customer', 'Add Customer', Icons.person_add_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.customers, action: PermissionAction.create),
  DashTileDef('new_po', 'New Purchase Order', Icons.assignment_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.purchaseOrders, action: PermissionAction.create),
  DashTileDef('goods_receipt', 'Goods Receipt', Icons.move_to_inbox_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.goodsReceipts, action: PermissionAction.create),
  DashTileDef('new_bill', 'New Purchase Bill', Icons.receipt_long_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.purchases, action: PermissionAction.create),
  DashTileDef('bill_po', 'Bill against PO', Icons.fact_check_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.purchases, action: PermissionAction.create),
  DashTileDef('kot', 'Tables & KOT', Icons.table_restaurant_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.kot, restaurantOnly: true),
  DashTileDef('reports', 'Reports', Icons.bar_chart_outlined,
      AppColors.primary, DashKind.shortcut,
      screenKey: AppScreenKeys.reports),
  // figures
  DashTileDef('rev_today', 'Revenue today', Icons.today_outlined, Colors.blue,
      DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('rev_week', 'Revenue this week', Icons.date_range_outlined,
      Colors.indigo, DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('rev_month', 'Revenue this month', Icons.calendar_month_outlined,
      AppColors.primary, DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('outstanding', 'Outstanding',
      Icons.account_balance_wallet_outlined, Colors.orange, DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('overdue', 'Overdue', Icons.warning_amber_outlined, Colors.red,
      DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('drafts', 'Draft invoices', Icons.drafts_outlined, Colors.grey,
      DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('inv_month', 'Invoices this month', Icons.receipt_outlined,
      Colors.teal, DashKind.stat,
      screenKey: AppScreenKeys.invoices),
  DashTileDef('payables', 'Owed to vendors', Icons.local_shipping_outlined,
      Colors.deepPurple, DashKind.stat,
      screenKey: AppScreenKeys.purchases),
  DashTileDef('low_stock', 'Low stock', Icons.inventory_2_outlined,
      Colors.orange, DashKind.stat,
      screenKey: AppScreenKeys.inventory),
  DashTileDef('out_stock', 'Out of stock',
      Icons.remove_shopping_cart_outlined, Colors.red, DashKind.stat,
      screenKey: AppScreenKeys.inventory),
  // list
  DashTileDef('recent_invoices', 'Recent invoices', Icons.history,
      Colors.grey, DashKind.recent,
      screenKey: AppScreenKeys.invoices),
];

DashTileDef? dashTileDef(String id) {
  for (final t in kDashTiles) {
    if (t.id == id) return t;
  }
  return null;
}

/// One tile in the user's layout
class DashItem {
  final String id;
  int span; // 1 or 2 columns (the list tile always takes the full row)
  DashItem(this.id, [this.span = 1]);
  Map<String, dynamic> toJson() => {'id': id, 'span': span};
  static DashItem? fromJson(dynamic m) {
    if (m is! Map || m['id'] is! String) return null;
    return DashItem(m['id'] as String, (m['span'] as num?)?.toInt() ?? 1);
  }
}

List<DashItem> defaultDashLayout() => [
      DashItem('new_invoice'),
      DashItem('add_product'),
      DashItem('add_customer'),
      DashItem('goods_receipt'),
      DashItem('rev_today'),
      DashItem('rev_week'),
      DashItem('rev_month'),
      DashItem('outstanding'),
      DashItem('overdue'),
      DashItem('drafts'),
      DashItem('payables'),
      DashItem('low_stock'),
      DashItem('out_stock'),
      DashItem('inv_month'),
      DashItem('recent_invoices'),
    ];

// ── saved layout ──────────────────────────────────────────────────────────
class DashLayoutRepository {
  Future<List<DashItem>?> load(String businessId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await supabase
        .from('user_dashboard_layouts')
        .select('layout')
        .eq('uid', uid)
        .eq('business_id', businessId)
        .maybeSingle();
    final list = row?['layout'];
    if (list is! List) return null;
    return [for (final m in list) DashItem.fromJson(m)].whereType<DashItem>().toList();
  }

  Future<void> save(String businessId, List<DashItem> items) async {
    await supabase.from('user_dashboard_layouts').upsert({
      'business_id': businessId,
      'layout': [for (final i in items) i.toJson()],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'uid,business_id');
  }
}

final dashLayoutProvider =
    FutureProvider.autoDispose<List<DashItem>>((ref) async {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) return defaultDashLayout();
  try {
    return await DashLayoutRepository().load(bizId) ?? defaultDashLayout();
  } catch (_) {
    // table missing / offline: still show the standard dashboard
    return defaultDashLayout();
  }
});

// ── screen ────────────────────────────────────────────────────────────────
class EditableDashboard extends ConsumerStatefulWidget {
  const EditableDashboard({super.key});
  @override
  ConsumerState<EditableDashboard> createState() => _EditableDashboardState();
}

class _EditableDashboardState extends ConsumerState<EditableDashboard> {
  bool _editing = false;
  List<DashItem>? _draft; // the layout while editing

  // watch = true inside build; false in button callbacks (ref.read there)
  bool _allowed(DashTileDef d, Business? biz, {bool watch = true}) {
    if (d.restaurantOnly && !(biz?.isRestaurant ?? false)) return false;
    if (d.screenKey == null) return true;
    final p = hasScreenPermissionProvider(d.screenKey!, d.action);
    return watch ? ref.watch(p) : ref.read(p);
  }

  void _startEdit(List<DashItem> current) => setState(() {
        _editing = true;
        _draft = [for (final i in current) DashItem(i.id, i.span)];
      });

  Future<void> _save() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null || _draft == null) return;
    try {
      await DashLayoutRepository().save(bizId, _draft!);
      ref.invalidate(dashLayoutProvider);
      setState(() {
        _editing = false;
        _draft = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Dashboard saved')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not save the dashboard: $e'),
            backgroundColor: Colors.red));
      }
    }
  }

  void _move(String fromId, String toId) => setState(() {
        final list = _draft!;
        final from = list.indexWhere((i) => i.id == fromId);
        final to = list.indexWhere((i) => i.id == toId);
        if (from < 0 || to < 0 || from == to) return;
        final item = list.removeAt(from);
        list.insert(to, item);
      });

  void _nudge(String id, int by) => setState(() {
        final list = _draft!;
        final i = list.indexWhere((x) => x.id == id);
        final j = i + by;
        if (i < 0 || j < 0 || j >= list.length) return;
        final item = list.removeAt(i);
        list.insert(j, item);
      });

  Future<void> _addTile(Business? biz) async {
    final inLayout = {for (final i in _draft!) i.id};
    final choices = kDashTiles
        .where((d) => !inLayout.contains(d.id) && _allowed(d, biz, watch: false))
        .toList();
    final id = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Add a tile',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              if (choices.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('All tiles you may use are already shown.',
                        style: TextStyle(color: Colors.grey))),
              for (final d in choices)
                ListTile(
                    leading: Icon(d.icon, color: d.color),
                    title: Text(d.title),
                    subtitle: Text(switch (d.kind) {
                      DashKind.shortcut => 'Shortcut',
                      DashKind.stat => 'Figure',
                      DashKind.recent => 'List',
                    }),
                    onTap: () => Navigator.pop(ctx, d.id)),
            ])));
    if (id != null) setState(() => _draft!.add(DashItem(id)));
  }

  // what a tile does when tapped (not in edit mode)
  void _open(DashTileDef d) {
    switch (d.id) {
      case 'new_invoice':
        context.push(AppRoutes.createInvoice);
      case 'new_quotation':
        context.push(AppRoutes.createInvoice,
            extra: const CreateInvoiceArgs(docType: kDocTypeQuotation));
      case 'new_so':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const CreateInvoiceScreen(
                    initialDocType: kDocTypeSalesOrder)));
      case 'add_product':
        context.push(AppRoutes.addProduct);
      case 'add_customer':
        context.push(AppRoutes.addCustomer);
      case 'new_po':
        context.push(AppRoutes.purchaseOrderEdit);
      case 'goods_receipt':
        context.go(AppRoutes.goodsReceipts);
      case 'new_bill':
        context.push(AppRoutes.createPurchaseBill);
      case 'bill_po':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const BillAgainstPoScreen()));
      case 'kot':
        context.go(AppRoutes.kot);
      case 'reports':
        context.go(AppRoutes.reports);
      case 'payables':
        context.go(AppRoutes.purchases);
      case 'low_stock' || 'out_stock':
        context.go(AppRoutes.inventory);
      default:
        context.go(AppRoutes.invoices);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final saved = ref.watch(dashLayoutProvider);
    final stats = ref.watch(dashboardStatsProvider).asData?.value;
    final layout = _draft ?? saved.asData?.value ?? defaultDashLayout();
    final items = [
      for (final i in layout)
        if (dashTileDef(i.id) case final d? when _allowed(d, biz)) (i, d)
    ];
    String fmt(int v) => CurrencyFormatter.format(v,
        sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardStatsProvider);
          ref.invalidate(dashLayoutProvider);
        },
        child: ListView(padding: const EdgeInsets.all(16), children: [
          // header: name, greeting, edit buttons (wrap on narrow screens)
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${biz?.name ?? ''} - Dashboard',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  Text(_greeting(), style: const TextStyle(color: Colors.grey)),
                ]),
                if (!_editing)
                  TextButton.icon(
                      icon: const Icon(Icons.dashboard_customize_outlined),
                      label: const Text('Edit'),
                      onPressed: () => _startEdit(layout))
                else
                  Wrap(spacing: 4, children: [
                    TextButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add tile'),
                        onPressed: () => _addTile(biz)),
                    TextButton(
                        onPressed: () =>
                            setState(() => _draft = defaultDashLayout()),
                        child: const Text('Reset')),
                    TextButton(
                        onPressed: () => setState(() {
                              _editing = false;
                              _draft = null;
                            }),
                        child: const Text('Cancel')),
                    TextButton(
                        onPressed: _save,
                        child: const Text('Done',
                            style: TextStyle(fontWeight: FontWeight.bold))),
                  ]),
              ]),
          if (_editing)
            const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                    'Drag a tile onto another to move it (phone: press and hold). '
                    '◀ ▶ move, ⤢ width, ✕ remove.',
                    style: TextStyle(fontSize: 12, color: Colors.grey))),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth < 600
                ? 2
                : c.maxWidth < 1000
                    ? 4
                    : 6;
            const gap = 8.0;
            final unit = (c.maxWidth - gap * (cols - 1)) / cols;
            double widthOf(DashItem i, DashTileDef d) {
              if (d.kind == DashKind.recent) return c.maxWidth;
              final span = i.span.clamp(1, cols);
              return unit * span + gap * (span - 1);
            }

            final touch = c.maxWidth < 600; // phones: press and hold to drag
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (final (item, def) in items)
                SizedBox(
                    width: widthOf(item, def),
                    child: _editing
                        ? _editableTile(item, def, stats, fmt, touch,
                            widthOf(item, def))
                        : _tile(def, stats, fmt)),
            ]);
          }),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _editableTile(DashItem item, DashTileDef def, DashboardStats? stats,
      String Function(int) fmt, bool touch, double width) {
    final body = Stack(children: [
      AbsorbPointer(child: _tile(def, stats, fmt)),
      Positioned(
          top: 0,
          right: 0,
          child: Material(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _miniBtn(Icons.chevron_left, 'Move back',
                    () => _nudge(item.id, -1)),
                _miniBtn(Icons.chevron_right, 'Move forward',
                    () => _nudge(item.id, 1)),
                if (def.kind != DashKind.recent)
                  _miniBtn(Icons.open_in_full, 'Width 1 / 2 columns',
                      () => setState(() => item.span = item.span == 1 ? 2 : 1)),
                _miniBtn(Icons.close, 'Remove',
                    () => setState(() => _draft!.remove(item))),
              ]))),
    ]);
    final feedback = Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: width, child: _tile(def, stats, fmt)));
    final ghost = Opacity(opacity: 0.3, child: body);

    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != item.id,
      onAcceptWithDetails: (d) => _move(d.data, item.id),
      builder: (context, candidates, _) => Container(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: candidates.isNotEmpty
                    ? AppColors.primary
                    : Colors.grey.shade400,
                width: candidates.isNotEmpty ? 2 : 1)),
        child: touch
            ? LongPressDraggable<String>(
                data: item.id,
                feedback: feedback,
                childWhenDragging: ghost,
                child: body)
            : Draggable<String>(
                data: item.id,
                feedback: feedback,
                childWhenDragging: ghost,
                child: MouseRegion(cursor: SystemMouseCursors.grab, child: body)),
      ),
    );
  }

  Widget _miniBtn(IconData icon, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: InkWell(
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(4), child: Icon(icon, size: 16))));

  Widget _tile(DashTileDef d, DashboardStats? s, String Function(int) fmt) {
    switch (d.kind) {
      case DashKind.recent:
        return _RecentInvoicesTile(fmt: fmt);
      case DashKind.shortcut:
        return _card(
            color: AppColors.primary,
            onTap: () => _open(d),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(d.icon, color: AppColors.primary),
              const SizedBox(height: 6),
              Text(d.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
            ]));
      case DashKind.stat:
        final (value, money) = _statValue(d.id, s);
        return _card(
            color: d.color,
            onTap: () => _open(d),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(d.icon, color: d.color, size: 20),
                  const SizedBox(height: 8),
                  Text(s == null ? '…' : (money ? fmt(value) : '$value'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: money ? 14 : 20,
                          fontWeight: FontWeight.bold,
                          color: d.color)),
                  Text(d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ]));
    }
  }

  (int, bool) _statValue(String id, DashboardStats? s) => switch (id) {
        'rev_today' => (s?.revenueToday ?? 0, true),
        'rev_week' => (s?.revenueWeek ?? 0, true),
        'rev_month' => (s?.revenueMonth ?? 0, true),
        'outstanding' => (s?.totalOutstanding ?? 0, true),
        'overdue' => (s?.overdueAmount ?? 0, true),
        'payables' => (s?.totalPayables ?? 0, true),
        'drafts' => (s?.draftInvoiceCount ?? 0, false),
        'inv_month' => (s?.invoiceCountMonth ?? 0, false),
        'low_stock' => (s?.lowStockCount ?? 0, false),
        'out_stock' => (s?.outOfStockCount ?? 0, false),
        _ => (0, false),
      };

  // R-30: no fixed height, only a minimum
  Widget _card(
          {required Color color,
          required VoidCallback onTap,
          required Widget child}) =>
      MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
              onTap: onTap,
              child: Container(
                  constraints: const BoxConstraints(minHeight: 92),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: color.withValues(alpha: 0.2))),
                  child: child)));

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _RecentInvoicesTile extends ConsumerWidget {
  final String Function(int) fmt;
  const _RecentInvoicesTile({required this.fmt});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = (ref.watch(invoiceListProvider()).asData?.value ?? [])
        .where((i) => i.documentType != kDocTypeSalesOrder)
        .take(5)
        .toList();
    return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Recent invoices',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey))),
          if (invoices.isEmpty)
            const Padding(
                padding: EdgeInsets.all(8),
                child: Text('No invoices yet.',
                    style: TextStyle(color: Colors.grey))),
          for (final inv in invoices)
            ListTile(
                dense: true,
                title: Text(inv.invoiceNumber),
                subtitle: Text(inv.status.toUpperCase(),
                    style: const TextStyle(fontSize: 11)),
                trailing: Text(fmt(inv.total),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () => context.push(AppRoutes.invoiceDetail, extra: inv)),
        ]));
  }
}
