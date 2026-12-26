import 'package:freezed_annotation/freezed_annotation.dart';
part 'vendor.freezed.dart';
part 'vendor.g.dart';

@freezed
abstract class Vendor with _$Vendor {
  const factory Vendor({
    required String id,
    @JsonKey(name: 'business_id') required String businessId,
    required String name,
    String? phone,
    String? email,
    String? gstin,
    String? address,
    String? city,
    String? state,
    String? pincode, // 2026-12-26: PIN code (column vendors.pincode)
    String? code,
    @JsonKey(name: 'is_active') @Default(true) bool? isActive,
    @Default(0) int outstanding,
  }) = _Vendor;

  factory Vendor.fromJson(Map<String, dynamic> json) => _$VendorFromJson(json);
}

extension VendorX on Vendor {
  static Vendor fromMap(Map<String, dynamic> m) => Vendor.fromJson(m);
  Map<String, dynamic> toInsertMap() => {
        'business_id': businessId,
        'name': name,
        'phone': phone,
        'email': email,
        'gstin': gstin,
        'address': address,
        'city': city,
        'state': state,
        'pincode': pincode, // R-31: new column must be here too
        'is_active': isActive,
        'code': code,
      };
}
