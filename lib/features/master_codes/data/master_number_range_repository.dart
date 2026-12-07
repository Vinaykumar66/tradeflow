import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/master_code.dart';
import 'master_number_range.dart';

class MasterNumberRangeRepository {
  MasterNumberRangeRepository(this._client);

  final SupabaseClient _client;

  /// All ranges of one business, keyed by master type.
  /// A type missing from the map = not set up yet.
  Future<Map<MasterEntityType, MasterNumberRange>> fetchRanges(
      String businessId) async {
    final rows = await _client
        .from('master_number_ranges')
        .select()
        .eq('business_id', businessId);

    final result = <MasterEntityType, MasterNumberRange>{};
    for (final row in rows) {
      final range = MasterNumberRange.fromJson(row);
      result[range.entityType] = range;
    }
    return result;
  }

  /// Create or update a range. The DB blocks a mode change after lock
  /// and a next_number lower than before (master_range_guard).
  Future<void> saveRange(MasterNumberRange range) async {
    await _client
        .from('master_number_ranges')
        .upsert(range.toJson(), onConflict: 'business_id,entity_type');
  }

  /// Takes the next number from the DB (atomic) and builds the code in Dart.
  Future<String> nextAutoCode(String businessId, MasterEntityType type) async {
    final result = await _client.rpc(
      'next_master_number',
      params: {
        'p_business_id': businessId,
        'p_entity_type': type.dbValue,
      },
    );

    // A function that "returns table" comes back as a list with one row.
    final row =
        (result is List ? result.first : result) as Map<String, dynamic>;

    return MasterCode.buildAutoCode(
      row['out_prefix'] as String,
      row['out_number'] as int,
      row['out_pad_length'] as int,
    );
  }

  /// True if another row of this master already uses the code.
  /// excludeId = the row being edited (so it does not match itself).
  Future<bool> isCodeTaken({
    required String businessId,
    required MasterEntityType type,
    required String code,
    String? excludeId,
  }) async {
    var query = _client
        .from(type.tableName)
        .select('id')
        .eq('business_id', businessId)
        .eq('code', MasterCode.normalize(code));

    if (excludeId != null) {
      query = query.neq('id', excludeId);
    }

    final rows = await query.limit(1);
    return rows.isNotEmpty;
  }

  /// Call this just before saving a record that has NO code yet
  /// (a new record, or an old one created before codes existed).
  /// - Auto mode: returns the next auto code.
  /// - Manual mode: checks the typed code and returns it cleaned.
  /// Throws MasterCodeException with a message for the user.
  Future<String> resolveCodeForSave({
    required String businessId,
    required MasterEntityType type,
    String? manualInput,
    String? excludeId,
  }) async {
    final ranges = await fetchRanges(businessId);
    var range = ranges[type];

    // if no range exists yet (e.g. a new business), create the
    // default Auto range (CUST / VEN / ITM, 5 digits) so saving never gets blocked.
    // The first saved code then locks this master to Auto.
    if (range == null) {
      range = MasterNumberRange.defaults(businessId, type);
      await saveRange(range);
    }

    if (range.mode == MasterCodeMode.auto) {
      return nextAutoCode(businessId, type);
    }

    // Manual mode
    final error = MasterCode.validate(manualInput);
    if (error != null) {
      throw MasterCodeException(error);
    }

    final code = MasterCode.normalize(manualInput!);
    final taken = await isCodeTaken(
      businessId: businessId,
      type: type,
      code: code,
      excludeId: excludeId,
    );
    if (taken) {
      throw MasterCodeException('Code $code is already used');
    }
    return code;
  }
}
