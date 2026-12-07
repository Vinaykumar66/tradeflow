import '../../../core/utils/master_code.dart';

/// Which master a number range belongs to.
/// dbValue = value stored in master_number_ranges.entity_type
/// tableName = the Supabase table that holds the `code` column
enum MasterEntityType {
  customer('customer', 'Customers', 'customers', 'CUST'),
  vendor('vendor', 'Vendors', 'vendors', 'VEN'),
  product('product', 'Products', 'products', 'ITM');

  const MasterEntityType(
      this.dbValue, this.label, this.tableName, this.defaultPrefix);

  final String dbValue;
  final String label;
  final String tableName;
  final String defaultPrefix;

  static MasterEntityType fromDb(String value) {
    return MasterEntityType.values.firstWhere((type) => type.dbValue == value);
  }
}

/// auto = app gives the next number; manual = user types the code.
/// The enum name matches the DB value ('auto' / 'manual').
enum MasterCodeMode { auto, manual }

/// One row of master_number_ranges.
class MasterNumberRange {
  const MasterNumberRange({
    required this.businessId,
    required this.entityType,
    required this.mode,
    required this.prefix,
    required this.padLength,
    required this.nextNumber,
    this.lockedAt,
  });

  final String businessId;
  final MasterEntityType entityType;
  final MasterCodeMode mode;
  final String prefix;
  final int padLength;
  final int nextNumber;

  /// Set by the database when the first code is saved. After that the mode is fixed.
  final DateTime? lockedAt;

  bool get isLocked => lockedAt != null;

  /// Example of the next auto code, e.g. CUST00043.
  String get previewCode =>
      MasterCode.buildAutoCode(prefix, nextNumber, padLength);

  /// Starting values for a master that has no range yet.
  factory MasterNumberRange.defaults(String businessId, MasterEntityType type) {
    return MasterNumberRange(
      businessId: businessId,
      entityType: type,
      mode: MasterCodeMode.auto,
      prefix: type.defaultPrefix,
      padLength: 5,
      nextNumber: 1,
    );
  }

  factory MasterNumberRange.fromJson(Map<String, dynamic> json) {
    final lockedText = json['locked_at'] as String?;
    return MasterNumberRange(
      businessId: json['business_id'] as String,
      entityType: MasterEntityType.fromDb(json['entity_type'] as String),
      mode: MasterCodeMode.values.byName(json['mode'] as String),
      prefix: (json['prefix'] as String?) ?? '',
      padLength: json['pad_length'] as int,
      nextNumber: json['next_number'] as int,
      lockedAt: lockedText == null ? null : DateTime.parse(lockedText),
    );
  }

  /// Only the columns the app is allowed to write.
  /// locked_at / created_at / updated_at are handled by the database.
  Map<String, dynamic> toJson() {
    return {
      'business_id': businessId,
      'entity_type': entityType.dbValue,
      'mode': mode.name,
      'prefix': MasterCode.normalize(prefix),
      'pad_length': padLength,
      'next_number': nextNumber,
    };
  }

  MasterNumberRange copyWith({
    MasterCodeMode? mode,
    String? prefix,
    int? padLength,
    int? nextNumber,
  }) {
    return MasterNumberRange(
      businessId: businessId,
      entityType: entityType,
      mode: mode ?? this.mode,
      prefix: prefix ?? this.prefix,
      padLength: padLength ?? this.padLength,
      nextNumber: nextNumber ?? this.nextNumber,
      lockedAt: lockedAt,
    );
  }
}

/// Friendly error to show in a SnackBar.
class MasterCodeException implements Exception {
  MasterCodeException(this.message);
  final String message;

  @override
  String toString() => message;
}
