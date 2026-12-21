// lib/shared/models/product.dart

import 'package:freezed_annotation/freezed_annotation.dart';

// NO provider import here — models are pure data classes

part 'product.freezed.dart';
part 'product.g.dart';

String? uuidOrNull(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? cleanShortCode(String? value) {
  if (value == null) return null;
  final t = value.trim().toUpperCase();
  return t.isEmpty ? null : t;
}

@freezed
abstract class Product with _$Product {
  const factory Product({
    required String id,
    required String name,
    @JsonKey(name: 'business_id') required String businessId,
    required String sku,
    String? category,
    String? barcode,
    String? brand,
    String? code,
    required String description,
    @JsonKey(name: 'image_url') String? imageUrl,
    String? unit,
    // Prices in paise (integer) — e.g. 99.50 = 9950
    // Currency symbol comes from businesses.currency_symbol
    @JsonKey(name: 'cost_price') @Default(0) int costPrice,
    @JsonKey(name: 'selling_price') @Default(0) int sellingPrice,
    @JsonKey(name: 'mrp') @Default(0) int mrp,
    // Tax
    // @JsonKey(name: 'tax_Id') @Default('GSTIN') String taxCodeId,
    @JsonKey(name: 'tax_code_id') @Default('') String taxCodeId,
    @JsonKey(name: 'tax_rate') @Default(18.0) double taxRate,
    @JsonKey(name: 'tax_type') @Default('GST') String taxType,
    @JsonKey(name: 'tax_inclusive') @Default(false) bool taxInclusive,

    // Inventory
    // [kept from before] @JsonKey(name: 'stock_qty') @Default(0) int stockQty,
    // G-34: decimal stock (0.5 kg, 0.75 m) – column is numeric(14,3)
    @JsonKey(name: 'stock_qty') @Default(0.0) double stockQty,
    @JsonKey(name: 'reorder_level') @Default(0) int reorderLevel,
    @JsonKey(name: 'reorder_qty') @Default(0) int reorderQty,
    @JsonKey(name: 'expiry_date') DateTime? expiryDate,
    @JsonKey(name: 'is_active') @Default(true) bool isActive,
    @JsonKey(name: 'track_inventory') @Default(true) bool trackInventory,
    @JsonKey(name: 'item_type') @Default('goods') String itemType,
    @JsonKey(name: 'short_code') String? shortCode,
    // Menu marker for restaurants: 'veg', 'non_veg', 'egg' or null
    @JsonKey(name: 'food_type') String? foodType,
    // Bundle / combo (BOM): sold as its components; the bundle holds no stock
    @JsonKey(name: 'is_bundle') @Default(false) bool isBundle,
    // % taken off every component's price when sold as this bundle
    @JsonKey(name: 'bundle_discount_pct') @Default(0.0) double bundleDiscountPct,
    @JsonKey(name: 'created_at') required DateTime? createdAt,
    @JsonKey(name: 'updated_at') DateTime? updatedAt,
    @JsonKey(name: 'created_by') String? createdBy,
    @JsonKey(name: 'hsn_sac_code') String? hsnSacCode,
    @JsonKey(name: 'commodity_code') String? commodityCode,
    @JsonKey(name: 'batch_no') String? batchNo,
    String? mfr,
    @JsonKey(name: 'drug_schedule') String? drugSchedule,
    @JsonKey(name: 'round_off') @Default(0) int roundOff,
    @JsonKey(name: 'extra_fields')
    @Default(<String, dynamic>{})
    Map<String, dynamic> extraFields,
    @JsonKey(name: 'template_snapshot') Map<String, dynamic>? templateSnapshot,
  }) = _Product;

  factory Product.fromJson(Map<String, dynamic> json) =>
      _$ProductFromJson(json);
}

/// Quantity for display: whole numbers without decimals, others up to 3
/// decimals without trailing zeros (10 · 10.5 · 0.75 · 1.125)
String formatQty(num q) {
  if (q == q.roundToDouble()) return q.round().toString();
  var s = q.toStringAsFixed(3);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

// ── ENUMS ─────────────────────────────────────────────────────────────────────
enum StockStatus { inStock, lowStock, outOfStock, notTracked }

enum ExpiryStatus { valid, expiringSoon, expired, noExpiryDate }

// ── SINGLE EXTENSION ──────────────────────────────────────────────────────────
// Merged ProductX + ProdutX into one. Typo fixed (ProdutX → ProductX).
extension ProductX on Product {
  // ── Serialisation ───────────────────────────────────────────────────────────
  static Product fromMap(Map<String, dynamic> m) => Product.fromJson(m);

  Map<String, dynamic> toInsertMap() => {
        'business_id': businessId,
        'name': name,
        'sku': sku,
        'category': category,
        'barcode': barcode,
        'brand': brand,
        'description': description,
        'image_url': imageUrl,
        'unit': unit,
        'cost_price': costPrice,
        'selling_price': sellingPrice,
        'mrp': mrp,
        'tax_rate': taxRate,
        'tax_type': taxType,
        'tax_inclusive': taxInclusive,
        // 'tax_code_id': taxCodeId,
        'tax_code_id': uuidOrNull(taxCodeId),
        'stock_qty': stockQty,
        'reorder_level': reorderLevel,
        'reorder_qty': reorderQty,
        'expiry_date': expiryDate?.toIso8601String(),
        'is_active': isActive,
        // 'track_inventory': trackInventory,
        // 'track_inventory': itemType == 'service' ? false : trackInventory,
        // Services and bundles never track stock (database rules)
        'track_inventory':
            (itemType == 'service' || isBundle) ? false : trackInventory,
        'is_bundle': isBundle,
        'bundle_discount_pct': bundleDiscountPct,
        'item_type': itemType,
        'short_code': cleanShortCode(shortCode),
        'food_type': foodType,
        'created_at': createdAt?.toIso8601String(),
        'created_by': createdBy,
        'hsn_sac_code': hsnSacCode,
        'commodity_code': commodityCode,
        'batch_no': batchNo,
        'drug_schedule': drugSchedule,
        'round_off': roundOff,
        'extra_fields': extraFields,
        'template_snapshot': templateSnapshot,
        'code': code,
      };

  // ── Price formatters ────────────────────────────────────────────────────────
  // Accept sym as a parameter — caller reads it from activeBusinessProvider
  // Usage in any ConsumerWidget build():
  //   final sym = ref.watch(activeBusinessProvider)
  //       .asData?.value?.currencySymbol ?? '';
  //   Text(product.formattedSellingPrice(sym))
  String formattedSellingPrice(String sym) =>
      '$sym ${(sellingPrice / 100).toStringAsFixed(2)}';

  String formattedCostPrice(String sym) =>
      '$sym ${(costPrice / 100).toStringAsFixed(2)}';

  String formattedMrp(String sym) => '$sym ${(mrp / 100).toStringAsFixed(2)}';

  // ── Profit margin ───────────────────────────────────────────────────────────
  double get marginPercent {
    if (costPrice == 0) return 0;
    return ((sellingPrice - costPrice) / costPrice) * 100;
  }

  bool get isService => itemType == 'service';

  /// Stock for display: 10, 10.5, 0.75 (no trailing zeros)
  String get stockQtyLabel => formatQty(stockQty);

  // ── Stock status ────────────────────────────────────────────────────────────
  StockStatus get stockStatus {
    if (!trackInventory) return StockStatus.notTracked;
    if (stockQty <= 0) return StockStatus.outOfStock;
    if (reorderLevel > 0 && stockQty <= reorderLevel)
      return StockStatus.lowStock;
    return StockStatus.inStock;
  }

  // ── Expiry status ───────────────────────────────────────────────────────────
  ExpiryStatus get expiryStatus {
    if (expiryDate == null) return ExpiryStatus.noExpiryDate;
    final diff = expiryDate!.difference(DateTime.now()).inDays;
    if (diff < 0) return ExpiryStatus.expired;
    if (diff <= 30) return ExpiryStatus.expiringSoon;
    return ExpiryStatus.valid;
  }
}

// import 'package:freezed_annotation/freezed_annotation.dart';

// import '../../features/business/application/business_providers.dart';

// part 'product.freezed.dart';
// part 'product.g.dart';

// extension ProductX on Product {
//   static Product fromMap(Map<String, dynamic> m) => Product.fromJson(m);
// }

// @freezed
// abstract class Product with _$Product {
//   const factory Product({
//     required String id,
//     required String name,
//     @JsonKey(name: 'business_id') required String businessId,
//     required String sku,
//     String? category,
//     String? barcode,
//     String? brand,
//     required String description,
//     @JsonKey(name: 'image_url') String? imageUrl,
//     String? unit,
//     //Prices in Paise(integer) - Rs. 99.50 = 9950
//     @JsonKey(name: 'cost_price') @Default(0) int costPrice,
//     @JsonKey(name: 'selling_price') @Default(0) int sellingPrice,
//     @JsonKey(name: 'mrp') @Default(0) int mrp,
//     //Tax
//     @JsonKey(name: 'tax_rate') @Default(18.0) double taxRate,
//     @JsonKey(name: 'tax_type') @Default('GST') String TaxType,
//     @JsonKey(name: 'tax_inclusive') @Default(false) bool taxInclusive,
//     //Inventory
//     @JsonKey(name: 'stock_qty') @Default(0) int stockQty,
//     @JsonKey(name: 'reorder_level') @Default(0) int reorderLevel,
//     @JsonKey(name: 'reorder_qty') @Default(0) int reorderQty,
//     @JsonKey(name: 'expiry_date') DateTime? expiryDate,
//     @JsonKey(name: 'is_active') @Default(true) bool isActive,
//     @JsonKey(name: 'track_inventory') @Default(true) bool trackInventory,
//     @JsonKey(name: 'created_at') required DateTime? createdAt,
//     @JsonKey(name: 'updated_at') DateTime? updatedAt,
//     @JsonKey(name: 'created_by') String? createdBy,
//   }) = _Product;

//   factory Product.fromJson(Map<String, dynamic> json) =>
//       _$ProductFromJson(json);
// }

// enum StockStatus { inStock, lowStock, outOfStock, notTracked }

// enum ExpiryStatus { valid, expiringSoon, expired, noExpiryDate }

// extension ProdutX on Product {
//   static Product fromMap(Map<String, dynamic> m) => Product.fromJson(m);
//   Map<String, dynamic> toInsertMap() => {
//         'business_id': businessId,
//         'name': name,
//         'sku': sku,
//         'category': category,
//         'barcode': barcode,
//         'brand': brand,
//         'description': description,
//         'image_url': imageUrl,
//         'unit': unit,
//         'cost_price': costPrice,
//         'selling_price': sellingPrice,
//         'mrp': mrp,
//         'tax_rate': taxRate,
//         'tax_type': TaxType,
//         'tax_inclusive': taxInclusive,
//         'stock_qty': stockQty,
//         'reorder_level': reorderLevel,
//         'reorder_qty': reorderQty,
//         'expiry_date': expiryDate?.toIso8601String(),
//         'is_active': isActive,
//         'track_inventory': trackInventory,
//         'created_at': createdAt?.toIso8601String(),
//         'created_by': createdBy,
//       };
// //Formatted price helpers to convert non decimal format to decimal format
//   final sym =
//       ref.watch(activeBusinessProvider).asData?.value?.currencySymbol ?? '';
//   String get formatterSellingPrice =>
//       '$sym.${(sellingPrice / 100).toStringAsFixed(2)}';
//   String get formattedCostPrice =>
//       '$sym.${(costPrice / 100).toStringAsFixed(2)}';
//   String get formattedMrp => '$sym.${(mrp / 100).toStringAsFixed(2)}';

// //profit margin percentage
//   double get marginPercent {
//     if (costPrice == 0) return 0;
//     return ((sellingPrice - costPrice) / costPrice) * 100;
//   }

//   StockStatus get stockStatus {
//     if (!trackInventory) return StockStatus.notTracked;
//     if (stockQty <= 0) return StockStatus.outOfStock;
//     if (reorderLevel > 0 && stockQty <= reorderLevel)
//       return StockStatus.lowStock;
//     return StockStatus.inStock;
//   }

//   ExpiryStatus get expiryStatus {
//     if (expiryDate == null) return ExpiryStatus.noExpiryDate;
//     final diff = expiryDate!.difference(DateTime.now()).inDays;
//     if (diff < 0) return ExpiryStatus.expired;
//     if (diff <= 30) return ExpiryStatus.expiringSoon;
//     return ExpiryStatus.valid;
//   }
// }
