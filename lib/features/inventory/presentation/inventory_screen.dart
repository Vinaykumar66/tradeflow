import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import 'package:tradeflow/features/master_codes/presentation/master_code_field.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/product.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../../shared/widgets/barcode_handler.dart';
import '../../../shared/widgets/stock_badge.dart';
import '../application/inventory_providers.dart';
import 'widgets/stock_update_sheet.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Opens the scanner in "update stock" mode (same as the FAB).
  void _scan() => BarcodeHandler.scanAndNavigate(
      isInventoryScreen: true,
      context: context,
      ref: ref,
      title: 'Scan to update stock');

  /// Search inside the already-filtered list: code, name, SKU, barcode.
  List<Product> _applySearch(List<Product> products) {
    if (_searchQuery.isEmpty) return products;
    final q = _searchQuery.toLowerCase();
    return products
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            (p.code?.toLowerCase().contains(q) ?? false) ||
            p.sku.toLowerCase().contains(q) ||
            (p.barcode?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(inventoryFilterProvider);
    final invAsync = ref.watch(filterInventoryProvider);
    final lowStock = ref.watch(lowStockProductsProvider).valueOrNull ?? [];
    final expiring = ref.watch(expiringProductsProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: const CustomAppBar(title: 'Inventory', showBackButton: false),
      body: DraggableFabArea(
        // Scan FAB for quick stock update
        fab: FloatingActionButton(
            onPressed: _scan,
            tooltip: 'Scan barcode',
            child: const Icon(Icons.qr_code_scanner)),
        child: Column(children: [
          // Alert banners
          if (lowStock.isNotEmpty)
            _AlertBanner(
                icon: Icons.warning_amber_rounded,
                color: AppColors.alertAmber,
                message: '${lowStock.length} product(s) running low on stock',
                onTap: () =>
                    ref.read(inventoryFilterProvider.notifier).set('low')),
          if (expiring.isNotEmpty)
            _AlertBanner(
                icon: Icons.schedule_rounded,
                color: AppColors.alertRed,
                message:
                    '${expiring.length} product(s) expiring within 30 days',
                onTap: () =>
                    ref.read(inventoryFilterProvider.notifier).set('expiring')),

          // Search bar + scan button (same look as Catalog)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(children: [
              Expanded(
                  child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                    hintText: 'Search code, name, SKU or barcode...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            })
                        : null),
                onChanged: (v) => setState(() => _searchQuery = v),
              )),
              // const SizedBox(width: 8),
              // IconButton.filled(
              //     tooltip: 'Scan barcode',
              //     onPressed: _scan,
              //     icon: const Icon(Icons.qr_code_scanner)),
            ]),
          ),

          // Filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              for (final (label, value) in [
                ('All', 'all'),
                ('Low Stock', 'low'),
                ('Out of Stock', 'out'),
                ('Expiring', 'expiring')
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                      label: Text(label),
                      selected: filter == value,
                      onSelected: (_) => ref
                          .read(inventoryFilterProvider.notifier)
                          .set(value)),
                ),
            ]),
          ),

          // Product list (filter chips first, then search)
          Expanded(
              child: invAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (products) {
              final shown = _applySearch(products);
              if (shown.isEmpty) {
                return Center(
                    child: Text(_searchQuery.isNotEmpty
                        ? 'No products match "$_searchQuery"'
                        : 'No products match this filter'));
              }
              return ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) => _InventoryTile(product: shown[i]));
            },
          )),
        ]),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String message;
  final VoidCallback onTap;

  const _AlertBanner(
      {required this.icon,
      required this.color,
      required this.message,
      required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: color.withValues(alpha: 0.1),
        child: Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(message,
                  style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w500))),
          Icon(Icons.chevron_right, color: color, size: 18),
        ]),
      ));
}

class _InventoryTile extends StatelessWidget {
  final Product product;
  const _InventoryTile({required this.product});

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (product.stockStatus) {
      StockStatus.inStock => (AppColors.alertGreen, Icons.check_circle_outline),
      StockStatus.lowStock => (
          AppColors.alertAmber,
          Icons.warning_amber_outlined
        ),
      StockStatus.outOfStock => (AppColors.alertRed, Icons.cancel_outlined),
      StockStatus.notTracked => (Colors.grey, Icons.all_inclusive),
    };

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(icon, color: color)),
        // Name + master code chip
        title: Row(children: [
          Flexible(
              child: Text(product.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          if (product.code != null) ...[
            const SizedBox(width: 8),
            MasterCodeChip(product.code!),
          ],
        ]),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // SKU is optional (D-24) – hide the line when blank
          if (product.sku.trim().isNotEmpty)
            Text('SKU: ${product.sku}',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 4),
          Row(children: [
            StockBadge(product: product),
            const SizedBox(width: 6),
            ExpiryBadge(product: product),
          ]),
        ]),
        trailing: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // [kept from before] Text('${product.stockQty}',
                Text(product.stockQtyLabel, // 10 · 10.5 (G-34)
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: color)),
                Text(product.unit ?? 'pcs',
                    style: const TextStyle(fontSize: 12, color: Colors.grey))
              ]),
        ),
        onTap: () => StockUpdateSheet.show(context, product),
      ),
    );
  }
}
