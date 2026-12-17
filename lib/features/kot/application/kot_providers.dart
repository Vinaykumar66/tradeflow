// KOT providers (plain Riverpod, no code generation).
// R-16: streams yield an empty list while there is no business.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/models/invoice.dart';
import '../../admin/application/team_setup_providers.dart';
import '../../admin/data/restaurant_table_repository.dart';
import '../../business/application/business_providers.dart';
import '../data/kot_repository.dart';

final kotRepositoryProvider = Provider<KotRepository>((ref) => KotRepository());

// All open (not yet billed) KOTs of the active business
final openKotsProvider =
    StreamProvider.autoDispose<List<Invoice>>((ref) async* {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) {
    yield const [];
    return;
  }
  yield* ref.watch(kotRepositoryProvider).streamOpenKots(bizId);
});

// Tables that are switched on (the ones waiters can pick)
final activeTablesProvider =
    Provider.autoDispose<AsyncValue<List<RestaurantTable>>>((ref) => ref
        .watch(restaurantTablesProvider)
        .whenData((list) => list.where((t) => t.isActive).toList()));
