import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tradeflow/features/admin/data/change_log_repository.dart';

// Plain providers: no build_runner needed.

final changeLogRepositoryProvider = Provider<ChangeLogRepository>(
  (ref) => ChangeLogRepository(Supabase.instance.client),
);

/// What the screen needs before it can show the list.
class ChangeLogSetup {
  const ChangeLogSetup({
    required this.canRead,
    this.isOn = false,
    this.showRestaurantTabs = false,
    this.members = const {},
  });
  final bool canRead;
  final bool isOn; // the switch in the Admin screen
  final bool showRestaurantTabs;
  final Map<String, String> members; // uid -> name
}

final changeLogSetupProvider = FutureProvider.autoDispose
    .family<ChangeLogSetup, String>((ref, businessId) async {
  final repo = ref.watch(changeLogRepositoryProvider);
  if (!await repo.canRead(businessId)) {
    return const ChangeLogSetup(canRead: false);
  }
  return ChangeLogSetup(
    canRead: true,
    isOn: await repo.isOn(businessId),
    showRestaurantTabs: await repo.hasRestaurantEntries(businessId),
    members: await repo.members(businessId),
  );
});
