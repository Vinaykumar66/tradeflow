// Bundles / combos (like a BOM): a product made of other products.
// Table product_components (bundle_product_id, component_product_id, qty,
// is_free, sort_order). Works for goods and services alike, e.g.
//   Breakfast combo = Idli x2 + Vada + Coffee, 10 % off
//   TV + Installation (installation free)
//
// When a bundle is billed it is EXPANDED into its component lines:
//   • each line keeps its own price, HSN/SAC and GST rate
//   • the bundle discount % is applied to every line (100 % for "free")
//   • components that track stock go down as usual (stock trigger)

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/models/product.dart';

class BundleComponent {
  final Product product;
  final double qty;
  final bool isFree;
  const BundleComponent(
      {required this.product, this.qty = 1, this.isFree = false});

  BundleComponent copyWith({double? qty, bool? isFree}) => BundleComponent(
      product: product, qty: qty ?? this.qty, isFree: isFree ?? this.isFree);
}

class BundleRepository {
  // Components of one bundle, in order
  Future<List<BundleComponent>> getComponents(String bundleId) async {
    final rows = await supabase
        .from('product_components')
        .select('qty, is_free, sort_order, component:products!component_product_id(*)')
        .eq('bundle_product_id', bundleId)
        .order('sort_order');
    return [
      for (final r in rows)
        if (r['component'] != null)
          BundleComponent(
            product: Product.fromJson(
                Map<String, dynamic>.from(r['component'] as Map)),
            qty: (r['qty'] as num?)?.toDouble() ?? 1,
            isFree: r['is_free'] as bool? ?? false,
          )
    ];
  }

  // Replace the whole component list of a bundle
  Future<void> saveComponents(
      String businessId, String bundleId, List<BundleComponent> list) async {
    await supabase
        .from('product_components')
        .delete()
        .eq('bundle_product_id', bundleId);
    if (list.isEmpty) return;
    await supabase.from('product_components').insert([
      for (var i = 0; i < list.length; i++)
        {
          'business_id': businessId,
          'bundle_product_id': bundleId,
          'component_product_id': list[i].product.id,
          'qty': list[i].qty,
          'is_free': list[i].isFree,
          'sort_order': i,
        }
    ]);
  }

  // Bundle price shown to the user: sum of components minus the discount
  static int bundlePrice(List<BundleComponent> list, double discountPct) {
    var total = 0.0;
    for (final c in list) {
      if (c.isFree) continue;
      total += c.product.sellingPrice * c.qty * (1 - discountPct / 100);
    }
    return total.round();
  }

  // Invoice / KOT lines for one bundle (times [bundleQty])
  Future<List<InvoiceItem>> expand(Product bundle,
      {double bundleQty = 1}) async {
    final comps = await getComponents(bundle.id);
    return [
      for (final c in comps)
        InvoiceItem(
          id: '',
          invoiceId: '',
          businessId: bundle.businessId,
          productId: c.product.id,
          name: c.product.name,
          description: c.isFree ? 'Free with ${bundle.name}' : bundle.name,
          unit: c.product.unit ?? 'pcs',
          unitPrice: c.product.sellingPrice,
          mrp: c.product.mrp,
          taxRate: c.product.taxRate,
          taxInclusive: c.product.taxInclusive,
          quantity: c.qty * bundleQty,
          discountPct: c.isFree ? 100 : bundle.bundleDiscountPct,
          hsnSacCode: c.product.hsnSacCode,
          commodityCode: c.product.commodityCode,
          bundleProductId: bundle.id,
          bundleName: bundle.name,
        )
    ];
  }
}
