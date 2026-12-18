// Admin → Tables (hotels/restaurants): the fixed list of tables waiters pick
// from when taking a KOT. Owner/admin add, edit, deactivate or delete.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/utils/helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import '../../../core/theme/app_colors.dart';
import '../../business/application/business_providers.dart';
import '../application/team_setup_providers.dart';
import '../data/restaurant_table_repository.dart';

class RestaurantTablesScreen extends ConsumerStatefulWidget {
  const RestaurantTablesScreen({super.key});
  @override
  ConsumerState<RestaurantTablesScreen> createState() =>
      _RestaurantTablesScreenState();
}

// How the list is ordered
enum _TableSort { numberAsc, numberDesc, area }

class _RestaurantTablesScreenState
    extends ConsumerState<RestaurantTablesScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _TableSort _sort = _TableSort.numberAsc;
  // Ids ticked for "Delete selected"; empty = normal mode
  final Set<String> _selected = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _snack(BuildContext context, String msg, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg),
          backgroundColor: error ? AppColors.error : AppColors.success));

  // Add (table == null) or edit one table
  Future<void> _edit(BuildContext context, {RestaurantTable? table}) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    final noCtrl = TextEditingController(text: table?.tableNo ?? '');
    final areaCtrl = TextEditingController(text: table?.area ?? '');
    final seatsCtrl =
        TextEditingController(text: table?.seats?.toString() ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(table == null ? 'Add table' : 'Edit table'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: noCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [LengthLimitingTextInputFormatter(10)],
              decoration: const InputDecoration(
                  labelText: 'Table number *', hintText: 'e.g. T1 or 12'),
            ),
            TextField(
              controller: areaCtrl,
              decoration: const InputDecoration(
                  labelText: 'Area (optional)', hintText: 'e.g. AC hall'),
            ),
            TextField(
              controller: seatsCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Seats (optional)'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (noCtrl.text.trim().isEmpty) {
      _snack(context, 'Table number is required', error: true);
      return;
    }
    try {
      await ref.read(restaurantTableRepositoryProvider).saveTable(
            id: table?.id,
            businessId: bizId,
            tableNo: noCtrl.text,
            area: areaCtrl.text,
            seats: int.tryParse(seatsCtrl.text),
            sortOrder: table?.sortOrder ?? 0,
            isActive: table?.isActive ?? true,
          );
    } catch (e) {
      if (context.mounted) _snack(context, '$e', error: true);
    }
  }

  // Quick setup: add T1..T20 in one go
  Future<void> _addRange(
      BuildContext context, List<RestaurantTable> existing) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    final prefixCtrl = TextEditingController(text: 'T');
    final fromCtrl = TextEditingController(text: '1');
    final toCtrl = TextEditingController(text: '20');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add many tables'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: prefixCtrl,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [LengthLimitingTextInputFormatter(5)],
              decoration: const InputDecoration(
                  labelText: 'Prefix (optional)', hintText: 'T')),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: fromCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'From'))),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: toCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'To'))),
          ]),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final from = int.tryParse(fromCtrl.text) ?? 1;
    final to = int.tryParse(toCtrl.text) ?? from;
    if (to < from || to - from > 199) {
      _snack(context, 'Use a range of up to 200 tables', error: true);
      return;
    }
    try {
      final added = await ref.read(restaurantTableRepositoryProvider).addRange(
          businessId: bizId,
          prefix: prefixCtrl.text,
          from: from,
          to: to,
          existing: existing.map((t) => t.tableNo).toSet());
      if (context.mounted) _snack(context, '$added tables added');
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not add: $e', error: true);
    }
  }

  // Delete one table, or all ticked ones (ids)
  Future<void> _deleteIds(BuildContext context, List<String> ids,
      {required String what}) async {
    final ok = await onWillPop(context, 'Delete $what?',
        'Old bills keep their table number. To hide a table for a while, switch it off instead.');

    // showDialog<bool>(
    //   context: context,
    //   builder: (ctx) => AlertDialog(
    //     title: Text('Delete $what?'),
    //     content: const Text(
    //         'Old bills keep their table number. To hide a table for a while, switch it off instead.'),
    //     actions: [
    //       TextButton(
    //           onPressed: () => Navigator.pop(ctx, false),
    //           child: const Text('Cancel')),
    //       FilledButton(
    //           onPressed: () => Navigator.pop(ctx, true),
    //           child: const Text('Delete')),
    //     ],
    //   ),
    // );
    if (ok != true) return;
    try {
      await ref.read(restaurantTableRepositoryProvider).deleteTables(ids);
      setState(() => _selected.removeAll(ids));
      if (context.mounted) _snack(context, '${ids.length} deleted');
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not delete: $e', error: true);
    }
  }

  // Search + sort applied to the full list
  List<RestaurantTable> _visible(List<RestaurantTable> all) {
    final q = _query.trim().toLowerCase();
    final list = all
        .where((t) =>
            q.isEmpty ||
            t.tableNo.toLowerCase().contains(q) ||
            (t.area?.toLowerCase().contains(q) ?? false))
        .toList();
    int byNo(RestaurantTable a, RestaurantTable b) =>
        RestaurantTableRepository.naturalCompare(a.tableNo, b.tableNo);
    switch (_sort) {
      case _TableSort.numberAsc:
        list.sort(byNo);
      case _TableSort.numberDesc:
        list.sort((a, b) => byNo(b, a));
      case _TableSort.area:
        list.sort((a, b) {
          final c = (a.area ?? '')
              .toLowerCase()
              .compareTo((b.area ?? '').toLowerCase());
          return c != 0 ? c : byNo(a, b);
        });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final tablesAsync = ref.watch(restaurantTablesProvider);
    final tables = tablesAsync.asData?.value ?? const <RestaurantTable>[];
    final visible = _visible(tables);
    final selecting = _selected.isNotEmpty;
    final allVisibleTicked =
        visible.isNotEmpty && visible.every((t) => _selected.contains(t.id));

    return Scaffold(
      appBar: CustomAppBar(
          title: selecting ? '${_selected.length} selected' : 'Tables',
          actions: [
            if (selecting) ...[
              IconButton(
                  tooltip:
                      allVisibleTicked ? 'Clear selection' : 'Select all shown',
                  icon: Icon(
                      allVisibleTicked ? Icons.deselect : Icons.select_all),
                  onPressed: () => setState(() {
                        if (allVisibleTicked) {
                          _selected.clear();
                        } else {
                          _selected.addAll(visible.map((t) => t.id));
                        }
                      })),
              IconButton(
                  tooltip: 'Delete selected',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteIds(context, _selected.toList(),
                      what: '${_selected.length} tables')),
              IconButton(
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear)),
            ] else ...[
              IconButton(
                  tooltip: 'Select tables',
                  icon: const Icon(Icons.checklist),
                  onPressed: visible.isEmpty
                      ? null
                      : () => setState(() => _selected.add(visible.first.id))),
              IconButton(
                  tooltip: 'Add many tables',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => _addRange(context, tables)),
            ],
          ]),
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Add table')),
        child: tablesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (_) => tables.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('No tables yet'),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                          icon: const Icon(Icons.playlist_add),
                          label: const Text('Add T1 to T20'),
                          onPressed: () => _addRange(context, tables)),
                    ]),
                  ),
                )
              : Column(children: [
                  // ── Search + sort ───────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: 'Search table number or area',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () => setState(() {
                                          _searchCtrl.clear();
                                          _query = '';
                                        })),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      PopupMenuButton<_TableSort>(
                        tooltip: 'Sort',
                        icon: const Icon(Icons.sort),
                        initialValue: _sort,
                        onSelected: (v) => setState(() => _sort = v),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: _TableSort.numberAsc,
                              child: Text('Table number 1 → 9')),
                          PopupMenuItem(
                              value: _TableSort.numberDesc,
                              child: Text('Table number 9 → 1')),
                          PopupMenuItem(
                              value: _TableSort.area, child: Text('Area')),
                        ],
                      ),
                    ]),
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(child: Text('No table matches "$_query"'))
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 96),
                            itemCount: visible.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final t = visible[i];
                              final ticked = _selected.contains(t.id);
                              void toggle() => setState(() => ticked
                                  ? _selected.remove(t.id)
                                  : _selected.add(t.id));
                              return ListTile(
                                // Checkbox in selection mode, icon otherwise
                                leading: selecting
                                    ? Checkbox(
                                        value: ticked,
                                        onChanged: (_) => toggle())
                                    : const Icon(
                                        Icons.table_restaurant_outlined),
                                title: Text(t.displayLabel),
                                subtitle: t.isActive
                                    ? null
                                    : const Text('Off – not shown to waiters'),
                                selected: ticked,
                                // Tap: edit (or tick in selection mode);
                                // long-press: start selecting
                                onTap: selecting
                                    ? toggle
                                    : () => _edit(context, table: t),
                                onLongPress: toggle,
                                trailing: selecting
                                    ? null
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                            Switch(
                                                value: t.isActive,
                                                onChanged: (v) => ref
                                                    .read(
                                                        restaurantTableRepositoryProvider)
                                                    .setActive(t.id, v)),
                                            IconButton(
                                                tooltip: 'Delete',
                                                icon: const Icon(
                                                    Icons.delete_outline),
                                                onPressed: () => _deleteIds(
                                                    context, [t.id],
                                                    what:
                                                        'table ${t.tableNo}')),
                                          ]),
                              );
                            },
                          ),
                  ),
                ]),
        ),
      ),
    );
  }
}
