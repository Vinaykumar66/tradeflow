// Providers for roles, team members and restaurant tables.
// Plain Riverpod providers (no code generation needed).
// R-16: every stream yields an empty list while there is no business yet,
// never Stream.empty() (which would leave spinners hanging).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../business/application/business_providers.dart';
import '../data/business_role_repository.dart';
import '../data/restaurant_table_repository.dart';

final businessRoleRepositoryProvider =
    Provider<BusinessRoleRepository>((ref) => BusinessRoleRepository());

final restaurantTableRepositoryProvider =
    Provider<RestaurantTableRepository>((ref) => RestaurantTableRepository());

// All roles of the active business (owner, admin, salesperson, waiter, …)
final businessRolesProvider =
    StreamProvider.autoDispose<List<BusinessRole>>((ref) async* {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) {
    yield const [];
    return;
  }
  yield* ref.watch(businessRoleRepositoryProvider).streamRoles(bizId);
});

// Team members of the active business, as raw rows
// (uid, name, email, role_value, staff_code, is_active, joined_at)
final teamMembersProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) async* {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) {
    yield const [];
    return;
  }
  yield* supabase
      .from('business_members')
      .stream(primaryKey: ['uid', 'business_id'])
      .eq('business_id', bizId)
      .map((rows) => rows
        ..sort((a, b) => '${a['name'] ?? ''}'
            .toLowerCase()
            .compareTo('${b['name'] ?? ''}'.toLowerCase())));
});

// Restaurant tables of the active business (active and inactive)
final restaurantTablesProvider =
    StreamProvider.autoDispose<List<RestaurantTable>>((ref) async* {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) {
    yield const [];
    return;
  }
  yield* ref.watch(restaurantTableRepositoryProvider).streamTables(bizId);
});
