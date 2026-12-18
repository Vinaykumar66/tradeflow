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
  // ↓↓ [kept from before] old expand: items with their own GST + discount
  // Future<List<InvoiceItem>> expand(Product bundle,
  //     {double bundleQty = 1}) async {
  //   final comps = await getComponents(bundle.id);
  //   return [
  //     for (final c in comps)
  //       InvoiceItem(
  //         id: '',
  //         invoiceId: '',
  //         businessId: bundle.businessId,
  //         productId: c.product.id,
  //         name: c.product.name,
  //         description: c.isFree ? 'Free with ${bundle.name}' : bundle.name,
  //         unit: c.product.unit ?? 'pcs',
  //         unitPrice: c.product.sellingPrice,
  //         mrp: c.product.mrp,
  //         taxRate: c.product.taxRate,
  //         taxInclusive: c.product.taxInclusive,
  //         quantity: c.qty * bundleQty,
  //         discountPct: c.isFree ? 100 : bundle.bundleDiscountPct,
  //         hsnSacCode: c.product.hsnSacCode,
  //         commodityCode: c.product.commodityCode,
  //         bundleProductId: bundle.id,
  //         bundleName: bundle.name,
  //       )
  //   ];
  // }
  // ↑↑ [kept from before] end

  // ── Bundle GST settings (one row in products) ─────────────────────────
  Future<BundleSettings> getSettings(String bundleId) async {
    final r = await supabase
        .from('products')
        .select('bundle_tax_method, bundle_main_product_id, '
            'bundle_tax_rate, bundle_hsn')
        .eq('id', bundleId)
        .single();
    return BundleSettings(
      method: (r['bundle_tax_method'] as String?) ?? kBundleMethodPrincipal,
      mainProductId: r['bundle_main_product_id'] as String?,
      customRate: (r['bundle_tax_rate'] as num?)?.toDouble(),
      customHsn: r['bundle_hsn'] as String?,
    );
  }

  Future<void> saveSettings(String bundleId, BundleSettings s) async {
    await supabase.from('products').update({
      'bundle_tax_method': s.method,
      'bundle_main_product_id': s.mainProductId, // null = highest-priced item
      'bundle_tax_rate': s.method == kBundleMethodCustom ? s.customRate : null,
      'bundle_hsn': s.method == kBundleMethodCustom &&
              (s.customHsn ?? '').trim().isNotEmpty
          ? s.customHsn!.trim()
          : null,
    }).eq('id', bundleId);
  }

  /// A bundle on the bill (and on a KOT):
  ///  1. one line for the bundle: price = items' total minus bundle discount,
  ///     GST rate + HSN from the bundle's GST method (see kBundleTaxMethods)
  ///  2. its items at Rs 0 (for the kitchen, stock and HSN quantity).
  ///     Printing can hide them: Printer settings → "Show bundle items".
  Future<List<InvoiceItem>> expand(Product bundle,
      {double bundleQty = 1}) async {
    final comps = await getComponents(bundle.id);
    if (comps.isEmpty) return const [];
    final s = await getSettings(bundle.id);
    final tax = s.resolve(bundle, comps);
    final price = bundlePrice(comps, bundle.bundleDiscountPct);

    return [
      // 1. The bundle itself carries the whole value and the GST
      InvoiceItem(
        id: '',
        invoiceId: '',
        businessId: bundle.businessId,
        productId: bundle.id,
        name: tax.lineName,
        description: tax.note,
        unit: bundle.unit ?? 'pcs',
        unitPrice: price,
        taxRate: tax.rate,
        // the bundle's own "price includes tax" switch decides
        taxInclusive: bundle.taxInclusive,
        quantity: bundleQty,
        discountPct: 0,
        hsnSacCode: tax.hsn,
        commodityCode: bundle.commodityCode,
      ),
      // 2. Its items at Rs 0 (bundle_product_id marks them)
      for (final c in comps)
        InvoiceItem(
          id: '',
          invoiceId: '',
          businessId: bundle.businessId,
          productId: c.product.id,
          name: c.product.name,
          description: c.isFree
              ? 'Free with ${bundle.name}'
              : 'Part of ${bundle.name}',
          unit: c.product.unit ?? 'pcs',
          unitPrice: 0,
          mrp: 0,
          taxRate: tax.rate, // same rate as the bundle, value is 0
          taxInclusive: bundle.taxInclusive,
          quantity: c.qty * bundleQty,
          discountPct: 0,
          hsnSacCode: c.product.hsnSacCode,
          commodityCode: c.product.commodityCode,
          bundleProductId: bundle.id,
          bundleName: bundle.name,
        ),
    ];
  }
}

// ── Bundle GST methods ──────────────────────────────────────────────────
// To add a method later: add one entry here and one `case` in
// BundleSettings.resolve(). No database change is needed.
const kBundleMethodPrincipal = 'principal';
const kBundleMethodHighest = 'highest';
const kBundleMethodCharged = 'charged_item';
const kBundleMethodCustom = 'custom';

class BundleTaxMethod {
  final String key;
  final String label;
  final String help;
  final bool needsMainItem; // shows the "principal / charged item" picker
  const BundleTaxMethod(this.key, this.label, this.help,
      {this.needsMainItem = false});
}

const kBundleTaxMethods = <BundleTaxMethod>[
  BundleTaxMethod(
      kBundleMethodPrincipal,
      'GST of the principal item',
      'Composite supply: the GST rate of the main item applies to the whole combo.',
      needsMainItem: true),
  BundleTaxMethod(
      kBundleMethodHighest,
      'Highest GST rate in the combo',
      'Mixed supply: the highest rate among the items applies to the whole bundle value.'),
  BundleTaxMethod(
      kBundleMethodCharged,
      'Buy one get one (charged item)',
      'The charged item carries the whole bundle value at its GST rate; the other items are free.',
      needsMainItem: true),
  BundleTaxMethod(
      kBundleMethodCustom,
      'Custom GST rate',
      'Type the GST rate (and HSN/SAC) for this bundle.'),
];

BundleTaxMethod bundleTaxMethodFor(String key) => kBundleTaxMethods.firstWhere(
    (m) => m.key == key,
    orElse: () => kBundleTaxMethods.first);

/// What the bundle line gets on the bill
class BundleTax {
  final double rate;
  final String? hsn;
  final String lineName;
  final String note; // short text under the line, e.g. "GST of Biryani"
  const BundleTax(this.rate, this.hsn, this.lineName, this.note);
}

class BundleSettings {
  final String method;
  final String? mainProductId; // null = highest-priced item
  final double? customRate;
  final String? customHsn;
  const BundleSettings({
    this.method = kBundleMethodPrincipal,
    this.mainProductId,
    this.customRate,
    this.customHsn,
  });

  BundleSettings copyWith({
    String? method,
    String? mainProductId,
    bool clearMain = false,
    double? customRate,
    String? customHsn,
  }) =>
      BundleSettings(
        method: method ?? this.method,
        mainProductId: clearMain ? null : (mainProductId ?? this.mainProductId),
        customRate: customRate ?? this.customRate,
        customHsn: customHsn ?? this.customHsn,
      );

  /// Main item = the picked one, else the highest-priced item
  Product mainItem(List<BundleComponent> comps) {
    for (final c in comps) {
      if (c.product.id == mainProductId) return c.product;
    }
    var best = comps.first.product;
    for (final c in comps) {
      if (c.product.sellingPrice > best.sellingPrice) best = c.product;
    }
    return best;
  }

  BundleTax resolve(Product bundle, List<BundleComponent> comps) {
    switch (method) {
      case kBundleMethodHighest:
        var top = comps.first.product;
        for (final c in comps) {
          final p = c.product;
          if (p.taxRate > top.taxRate ||
              (p.taxRate == top.taxRate && p.sellingPrice > top.sellingPrice)) {
            top = p;
          }
        }
        return BundleTax(top.taxRate, top.hsnSacCode, bundle.name,
            'Highest GST in combo (${top.name})');
      case kBundleMethodCharged:
        final m = mainItem(comps);
        return BundleTax(m.taxRate, m.hsnSacCode,
            '${m.name} (${bundle.name})', 'Offer: other items free');
      case kBundleMethodCustom:
        return BundleTax(customRate ?? bundle.taxRate,
            (customHsn ?? '').trim().isEmpty ? bundle.hsnSacCode : customHsn,
            bundle.name, 'Combo');
      case kBundleMethodPrincipal:
      default: // unknown (newer) method → principal item
        final m = mainItem(comps);
        return BundleTax(m.taxRate, m.hsnSacCode, bundle.name,
            'GST of principal item (${m.name})');
    }
  }
}
