import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/master_number_range.dart';
import '../data/master_number_range_repository.dart';

/// Repository (one instance for the app).
final masterNumberRangeRepositoryProvider =
    Provider<MasterNumberRangeRepository>((ref) {
  return MasterNumberRangeRepository(Supabase.instance.client);
});

/// Ranges of one business. Refresh after saving with:
///   ref.invalidate(masterNumberRangesProvider(businessId));
final masterNumberRangesProvider = FutureProvider.autoDispose
    .family<Map<MasterEntityType, MasterNumberRange>, String>(
        (ref, businessId) {
  return ref.watch(masterNumberRangeRepositoryProvider).fetchRanges(businessId);
});
