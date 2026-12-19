// Purchase Orders providers – plain Riverpod (no codegen, no build_runner).
// R-16: async* and yield an empty value when there is no business.
// R-17: business comes from activeBusinessProvider.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../business/application/business_providers.dart';
import '../data/gl_account_repository.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';

final purchaseOrderRepositoryProvider =
    Provider<PurchaseOrderRepository>((ref) => PurchaseOrderRepository());

final glAccountRepositoryProvider =
    Provider<GlAccountRepository>((ref) => GlAccountRepository());

/// All POs of the active business, newest first (live)
final purchaseOrderListProvider =
    StreamProvider.autoDispose<List<PurchaseOrder>>((ref) async* {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) {
    yield const [];
    return;
  }
  yield* ref.watch(purchaseOrderRepositoryProvider).streamList(bizId);
});

/// GL accounts of the active business (call ref.invalidate after a save)
final glAccountsProvider =
    FutureProvider.autoDispose<List<GlAccount>>((ref) async {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) return const [];
  return ref.watch(glAccountRepositoryProvider).list(bizId);
});

/// Non-deductible input tax for a GST period (GSTR-3B / ITC screens, D-46)
final itcBlockedProvider = FutureProvider.autoDispose
    .family<ItcBlocked, ({String bizId, DateTime start, DateTime end})>(
        (ref, k) => ref
            .watch(purchaseOrderRepositoryProvider)
            .itcBlocked(k.bizId, k.start, k.end));
