// DASHBOARD WITH SECTIONS (request 2026-12-20, replaces EditableDashboard)
// • The user's dashboard = sections (e.g. "Shortcuts", "Sales today"),
//   each with its own tiles.
// • Edit mode:
//     sections – Add section, rename, ▲ ▼ move, delete
//     tiles    – "Add tile" inside a section, drag onto another tile or onto
//                a section's drop area (phones: press and hold),
//                ◀ ▶ move, ⤢ 1 or 2 columns wide, ✕ remove
// • Saved per user + business in user_dashboard_layouts as
//     {"v": 2, "sections": [{"title": "...", "items": [{"id","span"}]}]}
//   An older flat list (v1) opens as one section.
// • Tiles show only when the role may use them; a section with no visible
//   tile is hidden outside edit mode.
// • Grid: 2 columns on phones, 4 on tablets, 6 on wide screens.
// Tile catalogue (kDashTiles) lives in editable_dashboard.dart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import 'editable_dashboard.dart'
    show DashItem, DashKind, DashTileDef, dashTileDef, kDashTiles;

// ── data ──────────────────────────────────────────────────────────────────
class DashSection {
  String title;
  List<DashItem> items;
  DashSection(this.title, [List<DashItem>? items]) : items = items ?? [];

  DashSection copy() =>
      DashSection(title, [for (final i in items) DashItem(i.id, i.span)]);

  Map<String, dynamic> toJson() =>
      {'title': title, 'items': [for (final i in items) i.toJson()]};

  static DashSection? fromJson(dynamic m) {
    if (m is! Map) return null;
    return DashSection(
        (m['title'] as String?) ?? 'Section',
        [for (final i in (m['items'] as List? ?? const [])) DashItem.fromJson(i)]
            .whereType<DashItem>()
            .toList());
  }
}

List<DashSection> defaultDashSections() => [
      DashSection('Shortcuts', [
        DashItem('new_invoice'),
        DashItem('add_product'),
        DashItem('add_customer'),
        DashItem('goods_receipt'),
      ]),
      DashSection('Revenue', [
        DashItem('rev_today'),
        DashItem('rev_week'),
        DashItem('rev_month'),
      ]),
      DashSection('Receivables and payables', [
        DashItem('outstanding'),
        DashItem('overdue'),
        DashItem('drafts'),
        DashItem('payables'),
      ]),
      DashSection('Inventory', [
        DashItem('low_stock'),
        DashItem('out_stock'),
        DashItem('inv_month'),
      ]),
      DashSection('Recent', [DashItem('recent_invoices')]),
    ];

class DashSectionsRepository {
  Future<List<DashSection>?> load(String businessId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await supabase
        .from('user_dashboard_layouts')
        .select('layout')
        .eq('uid', uid)
        .eq('business_id', businessId)
        .maybeSingle();
    final layout = row?['layout'];
    // v2: {"v":2,"sections":[...]}
    if (layout is Map && layout['sections'] is List) {
      return [
        for (final s in layout['sections'] as List) DashSection.fromJson(s)
      ].whereType<DashSection>().toList();
    }
    // v1: flat list of tiles → one section
    if (layout is List) {
      return [
        DashSection('Dashboard',
            [for (final m in layout) DashItem.fromJson(m)].whereType<DashItem>().toList())
      ];
    }
    return null;
  }

  Future<void> save(String businessId, List<DashSection> sections) async {
    await supabase.from('user_dashboard_layouts').upsert({
      'business_id': businessId,
      'layout': {
        'v': 2,
        'sections': [for (final s in sections) s.toJson()],
      },
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'uid,business_id');
  }
}

final dashSectionsProvider =
    FutureProvider.autoDispose<List<DashSection>>((ref) async {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) return defaultDashSections();
  try {
    return await DashSectionsRepository().load(bizId) ?? defaultDashSections();
  } catch (_) {
    return defaultDashSections(); // table missing / offline
  }
});

// ── screen ────────────────────────────────────────────────────────────────
class SectionDashboard extends ConsumerStatefulWidget {
  const SectionDashboard({super.key});
  @override
  ConsumerState<SectionDashboard> createState() => _SectionDashboardState();
}

class _SectionDashboardState extends ConsumerState<SectionDashboard> {
  List<DashSection>? _draft; // non-null = edit mode
  bool get _editing => _draft != null;

  bool _allowed(DashTileDef d, Business? biz, {bool watch = true}) {
    if (d.restaurantOnly && !(biz?.isRestaurant ?? false)) return false;
    if (d.screenKey == null) return true;
    final p = hasScreenPermissionProvider(d.screenKey!, d.action);
    return watch ? ref.watch(p) : ref.read(p);
  }

  void _toast(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(m), backgroundColor: error ? Colors.red : null));

  // ── edit actions ──
  Future<void> _save() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    try {
      await DashSectionsRepository().save(bizId, _draft!);
      ref.invalidate(dashSectionsProvider);
      setState(() => _draft = null);
      _toast('Dashboard saved');
    } catch (e) {
      final missing = '$e'.contains('user_dashboard_layouts');
      _toast(
          missing
              ? 'Could not save: the dashboard table is missing. Run '
                  '20261220_dashboard_layouts.sql on the database.'
              : 'Could not save the dashboard: $e',
          error: true);
    }
  }

  Future<String?> _askName(String title, String initial) async {
    final c = TextEditingController(text: initial);
    final r = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(title),
                content: TextField(
                    controller: c,
                    autofocus: true,
                    decoration:
                        const InputDecoration(labelText: 'Section name'),
                    onSubmitted: (v) => Navigator.pop(ctx, v)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, c.text),
                      child: const Text('OK')),
                ]));
    final v = r?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _addSection() async {
    final name = await _askName('New section', '');
    if (name != null) setState(() => _draft!.add(DashSection(name)));
  }

  Future<void> _renameSection(DashSection s) async {
    final name = await _askName('Rename section', s.title);
    if (name != null) setState(() => s.title = name);
  }

  Future<void> _deleteSection(DashSection s) async {
    if (s.items.isNotEmpty) {
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('Delete "${s.title}"?'),
                  content: Text(
                      'Its ${s.items.length} tile(s) are removed too. You can add them again later.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Delete')),
                  ]));
      if (ok != true) return;
    }
    setState(() => _draft!.remove(s));
  }

  void _moveSection(DashSection s, int by) => setState(() {
        final i = _draft!.indexOf(s);
        final j = i + by;
        if (i < 0 || j < 0 || j >= _draft!.length) return;
        _draft!.removeAt(i);
        _draft!.insert(j, s);
      });

  Future<void> _addTile(DashSection s, Business? biz) async {
    final used = {for (final sec in _draft!) for (final i in sec.items) i.id};
    final choices = kDashTiles
        .where((d) => !used.contains(d.id) && _allowed(d, biz, watch: false))
        .toList();
    final id = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.8),
                child: ListView(shrinkWrap: true, children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Add a tile to "${s.title}"',
                          style: const TextStyle(fontWeight: FontWeight.bold))),
                  if (choices.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                            'All tiles you may use are already on the dashboard.',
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
                ]))));
    if (id == null) return;
    setState(() => s.items.add(DashItem(id)));
    _toast('Added "${dashTileDef(id)?.title}" to ${s.title}');
  }

  /// Move tile [id] in front of [beforeId] in [to] (null = to the end)
  void _moveTile(String id, DashSection to, {String? beforeId}) => setState(() {
        DashItem? item;
        for (final s in _draft!) {
          final i = s.items.indexWhere((x) => x.id == id);
          if (i >= 0) {
            item = s.items.removeAt(i);
            break;
          }
        }
        if (item == null) return;
        final at =
            beforeId == null ? -1 : to.items.indexWhere((x) => x.id == beforeId);
        if (at < 0) {
          to.items.add(item);
        } else {
          to.items.insert(at, item);
        }
      });

  void _nudge(DashSection s, DashItem item, int by) => setState(() {
        final i = s.items.indexOf(item);
        final j = i + by;
        if (i < 0 || j < 0 || j >= s.items.length) return;
        s.items.removeAt(i);
        s.items.insert(j, item);
      });

  // ── tile tap (outside edit mode) ──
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

  // ── build ──
  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final saved = ref.watch(dashSectionsProvider);
    final stats = ref.watch(dashboardStatsProvider).asData?.value;
    final sections =
        _draft ?? saved.asData?.value ?? defaultDashSections();
    String fmt(int v) => CurrencyFormatter.format(v,
        sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardStatsProvider);
          if (!_editing) ref.invalidate(dashSectionsProvider);
        },
        child: ListView(padding: const EdgeInsets.all(16), children: [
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
                      onPressed: () => setState(() =>
                          _draft = [for (final s in sections) s.copy()]))
                else
                  Wrap(spacing: 4, children: [
                    TextButton.icon(
                        icon: const Icon(Icons.add_box_outlined),
                        label: const Text('Add section'),
                        onPressed: _addSection),
                    TextButton(
                        onPressed: () =>
                            setState(() => _draft = defaultDashSections()),
                        child: const Text('Reset')),
                    TextButton(
                        onPressed: () => setState(() => _draft = null),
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
                    'Drag a tile onto another tile or onto a section\'s drop area '
                    '(phone: press and hold). ◀ ▶ move, ⤢ width, ✕ remove.',
                    style: TextStyle(fontSize: 12, color: Colors.grey))),
          const SizedBox(height: 8),
          for (final s in sections) ..._section(s, biz, stats, fmt),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  List<Widget> _section(DashSection s, Business? biz, DashboardStats? stats,
      String Function(int) fmt) {
    final visible = [
      for (final i in s.items)
        if (dashTileDef(i.id) case final d? when _allowed(d, biz)) (i, d)
    ];
    if (!_editing && visible.isEmpty) return const [];

    return [
      const SizedBox(height: 12),
      // section header
      Row(children: [
        Expanded(
            child: Text(s.title,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey))),
        if (_editing) ...[
          _iconBtn(Icons.add, 'Add tile', () => _addTile(s, biz)),
          _iconBtn(Icons.edit_outlined, 'Rename', () => _renameSection(s)),
          _iconBtn(Icons.arrow_upward, 'Move section up', () => _moveSection(s, -1)),
          _iconBtn(Icons.arrow_downward, 'Move section down',
              () => _moveSection(s, 1)),
          _iconBtn(Icons.delete_outline, 'Delete section', () => _deleteSection(s)),
        ],
      ]),
      const SizedBox(height: 8),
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

        final touch = c.maxWidth < 600;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final (item, def) in visible)
            SizedBox(
                width: widthOf(item, def),
                child: _editing
                    ? _editTile(s, item, def, stats, fmt, touch,
                        widthOf(item, def))
                    : _tile(def, stats, fmt)),
          // drop area + add button at the end of the section (edit mode)
          if (_editing)
            SizedBox(
                width: visible.isEmpty ? c.maxWidth : unit,
                child: DragTarget<String>(
                  onAcceptWithDetails: (d) => _moveTile(d.data, s),
                  builder: (_, cand, __) => InkWell(
                    onTap: () => _addTile(s, biz),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 92),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: cand.isNotEmpty
                              ? AppColors.primary.withValues(alpha: 0.08)
                              : null,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: cand.isNotEmpty
                                  ? AppColors.primary
                                  : Colors.grey.shade400)),
                      child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add, color: Colors.grey),
                            Text('Add tile / drop here',
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(fontSize: 11, color: Colors.grey)),
                          ]),
                    ),
                  ),
                )),
        ]);
      }),
    ];
  }

  Widget _iconBtn(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      icon: Icon(icon),
      onPressed: onTap);

  // edit mode: control bar ABOVE the tile (not on top of it), tile full width
  Widget _editTile(DashSection s, DashItem item, DashTileDef def,
      DashboardStats? stats, String Function(int) fmt, bool touch, double width) {
    Widget mini(IconData icon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: InkWell(
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(4), child: Icon(icon, size: 16))));

    final body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(alignment: WrapAlignment.end, children: [
            Icon(touch ? Icons.touch_app_outlined : Icons.drag_indicator,
                size: 16, color: Colors.grey),
            mini(Icons.chevron_left, 'Move back', () => _nudge(s, item, -1)),
            mini(Icons.chevron_right, 'Move forward', () => _nudge(s, item, 1)),
            if (def.kind != DashKind.recent)
              mini(Icons.open_in_full, 'Width 1 / 2 columns',
                  () => setState(() => item.span = item.span == 1 ? 2 : 1)),
            mini(Icons.close, 'Remove',
                () => setState(() => s.items.remove(item))),
          ]),
          AbsorbPointer(child: _tile(def, stats, fmt)),
        ]);
    final feedback = Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: width, child: _tile(def, stats, fmt)));
    final ghost = Opacity(opacity: 0.3, child: body);

    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != item.id,
      onAcceptWithDetails: (d) => _moveTile(d.data, s, beforeId: item.id),
      builder: (context, cand, _) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: cand.isNotEmpty ? AppColors.primary : Colors.grey.shade400,
                width: cand.isNotEmpty ? 2 : 1)),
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

  Widget _tile(DashTileDef d, DashboardStats? s, String Function(int) fmt) {
    switch (d.kind) {
      case DashKind.recent:
        return _RecentInvoices(fmt: fmt);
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

  // full width of its box (the old one shrank to its text); no fixed height
  Widget _card(
          {required Color color,
          required VoidCallback onTap,
          required Widget child}) =>
      MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
              onTap: onTap,
              child: Container(
                  width: double.infinity,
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

class _RecentInvoices extends ConsumerWidget {
  final String Function(int) fmt;
  const _RecentInvoices({required this.fmt});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = (ref.watch(invoiceListProvider()).asData?.value ?? [])
        .where((i) => i.documentType != kDocTypeSalesOrder)
        .take(5)
        .toList();
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
