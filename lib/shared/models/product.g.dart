// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'product.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ProductImpl _$$ProductImplFromJson(Map<String, dynamic> json) =>
    _$ProductImpl(
      id: json['id'] as String,
      name: json['name'] as String,
      businessId: json['business_id'] as String,
      sku: json['sku'] as String,
      category: json['category'] as String?,
      barcode: json['barcode'] as String?,
      brand: json['brand'] as String?,
      code: json['code'] as String?,
      description: json['description'] as String,
      imageUrl: json['image_url'] as String?,
      unit: json['unit'] as String?,
      costPrice: (json['cost_price'] as num?)?.toInt() ?? 0,
      sellingPrice: (json['selling_price'] as num?)?.toInt() ?? 0,
      mrp: (json['mrp'] as num?)?.toInt() ?? 0,
      taxCodeId: json['tax_code_id'] as String? ?? '',
      taxRate: (json['tax_rate'] as num?)?.toDouble() ?? 18.0,
      taxType: json['tax_type'] as String? ?? 'GST',
      taxInclusive: json['tax_inclusive'] as bool? ?? false,
      stockQty: (json['stock_qty'] as num?)?.toDouble() ?? 0.0,
      reorderLevel: (json['reorder_level'] as num?)?.toInt() ?? 0,
      reorderQty: (json['reorder_qty'] as num?)?.toInt() ?? 0,
      expiryDate: json['expiry_date'] == null
          ? null
          : DateTime.parse(json['expiry_date'] as String),
      isActive: json['is_active'] as bool? ?? true,
      trackInventory: json['track_inventory'] as bool? ?? true,
      itemType: json['item_type'] as String? ?? 'goods',
      shortCode: json['short_code'] as String?,
      foodType: json['food_type'] as String?,
      isBundle: json['is_bundle'] as bool? ?? false,
      bundleDiscountPct:
          (json['bundle_discount_pct'] as num?)?.toDouble() ?? 0.0,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.parse(json['updated_at'] as String),
      createdBy: json['created_by'] as String?,
      hsnSacCode: json['hsn_sac_code'] as String?,
      commodityCode: json['commodity_code'] as String?,
      batchNo: json['batch_no'] as String?,
      mfr: json['mfr'] as String?,
      drugSchedule: json['drug_schedule'] as String?,
      roundOff: (json['round_off'] as num?)?.toInt() ?? 0,
      extraFields: json['extra_fields'] as Map<String, dynamic>? ??
          const <String, dynamic>{},
      templateSnapshot: json['template_snapshot'] as Map<String, dynamic>?,
    );

Map<String, dynamic> _$$ProductImplToJson(_$ProductImpl instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'business_id': instance.businessId,
      'sku': instance.sku,
      'category': instance.category,
      'barcode': instance.barcode,
      'brand': instance.brand,
      'code': instance.code,
      'description': instance.description,
      'image_url': instance.imageUrl,
      'unit': instance.unit,
      'cost_price': instance.costPrice,
      'selling_price': instance.sellingPrice,
      'mrp': instance.mrp,
      'tax_code_id': instance.taxCodeId,
      'tax_rate': instance.taxRate,
      'tax_type': instance.taxType,
      'tax_inclusive': instance.taxInclusive,
      'stock_qty': instance.stockQty,
      'reorder_level': instance.reorderLevel,
      'reorder_qty': instance.reorderQty,
      'expiry_date': instance.expiryDate?.toIso8601String(),
      'is_active': instance.isActive,
      'track_inventory': instance.trackInventory,
      'item_type': instance.itemType,
      'short_code': instance.shortCode,
      'food_type': instance.foodType,
      'is_bundle': instance.isBundle,
      'bundle_discount_pct': instance.bundleDiscountPct,
      'created_at': instance.createdAt?.toIso8601String(),
      'updated_at': instance.updatedAt?.toIso8601String(),
      'created_by': instance.createdBy,
      'hsn_sac_code': instance.hsnSacCode,
      'commodity_code': instance.commodityCode,
      'batch_no': instance.batchNo,
      'mfr': instance.mfr,
      'drug_schedule': instance.drugSchedule,
      'round_off': instance.roundOff,
      'extra_fields': instance.extraFields,
      'template_snapshot': instance.templateSnapshot,
    };
