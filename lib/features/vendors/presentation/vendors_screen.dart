import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import 'package:tradeflow/shared/models/vendor.dart';
import 'package:tradeflow/features/master_codes/presentation/master_code_field.dart';
import 'package:tradeflow/shared/utils/active_tab.dart';
import '../../../core/router/app_router.dart';
import '../application/vendor_providers.dart';

class VendorsScreen extends ConsumerStatefulWidget {
  const VendorsScreen({super.key});

  @override
  ConsumerState<VendorsScreen> createState() => _VendorsScreenState();
}

class _VendorsScreenState extends ConsumerState<VendorsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Match on code, name, phone or GSTIN.
  List<Vendor> _filter(List<Vendor> all) {
    if (_query.isEmpty) return all;
    final q = _query.toLowerCase();
    return all
        .where((v) =>
            v.name.toLowerCase().contains(q) ||
            (v.code?.toLowerCase().contains(q) ?? false) ||
            (v.phone?.contains(_query) ?? false) ||
            (v.gstin?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final vendorsAsync = ref.watch(vendorListProvider);
    final tab = activeTabPath(context); // e.g. "/invoices"
    // if (isTabActive(context, AppRoutes.kot)) {
    //   // the user is on Tables & KOT or a screen opened from it
    // }
    return Scaffold(
      appBar: CustomAppBar(
        title: 'Vendors',
        showBackButton: tab == AppRoutes.vendors ? false : true,
      ),
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => context.push(AppRoutes.addVendor),
            icon: const Icon(Icons.add),
            label: const Text('Add Vendor')),
        child: Column(children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                  hintText: 'Search by code, name, phone or GSTIN...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _query = '';
                              }))
                      : null),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          // Vendor list
          Expanded(
            child: vendorsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (vendors) {
                final shown = _filter(vendors);
                if (vendors.isEmpty) {
                  return const Center(
                      child: Text('No vendor yet. Tap + to add one.',
                          style: TextStyle(color: Colors.grey)));
                }
                if (shown.isEmpty) {
                  return Center(
                      child: Text('No vendor matches "$_query"',
                          style: const TextStyle(color: Colors.grey)));
                }
                return ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final v = shown[i];
                      return ListTile(
                        leading: CircleAvatar(
                            child: Text(v.name.isNotEmpty
                                ? v.name[0].toUpperCase()
                                : '?')),
                        title: Row(children: [
                          Flexible(
                              child: Text(v.name,
                                  overflow: TextOverflow.ellipsis)),
                          if (v.code != null) ...[
                            const SizedBox(width: 8),
                            MasterCodeChip(v.code!),
                          ],
                        ]),
                        subtitle: Text(
                            v.outstanding > 0
                                ? 'Outstanding: Rs.${(v.outstanding / 100).toStringAsFixed(2)}'
                                : v.phone ?? 'No phone',
                            style: TextStyle(
                                color: v.outstanding > 0 ? Colors.orange : null,
                                fontWeight: v.outstanding > 0
                                    ? FontWeight.w600
                                    : null)),
                        // Only shown when money is actually owed.
                        trailing: v.outstanding > 0
                            ? TextButton(
                                onPressed: () =>
                                    context.push(AppRoutes.payVendor, extra: v),
                                child: const Text('Pay'))
                            : null,
                        onTap: () =>
                            context.push(AppRoutes.editVendor, extra: v),
                        onLongPress: () =>
                            context.push(AppRoutes.vendorLedger, extra: v),
                      );
                    });
              },
            ),
          ),
        ]),
      ),
    );
  }
}
