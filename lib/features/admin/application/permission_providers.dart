import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/di/repository_providers.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../shared/models/permission.dart';
import '../../../core/permissions/default_permissions.dart';
import '../../business/application/business_providers.dart';

part 'permission_providers.g.dart';

bool isFullAccessRole(String? role) => role == 'owner' || role == 'admin';

/// Settings saved before the "Tables & KOT" switch existed have no 'kot'
/// entry. Until the owner/admin sets it, it follows Invoices → Create
/// (the rule used before), so nobody loses the tab.
RolePermissionSet withKotDefault(RolePermissionSet p) {
  if (p.screen(AppScreenKeys.kot) != null) return p;
  final allowed = p.canCreate(AppScreenKeys.invoices);
  return p.copyWith(screens: [
    ...p.screens,
    ScreenPermission(
        screenKey: AppScreenKeys.kot, canView: allowed, canCreate: allowed),
  ]);
}

/// Permissions to use for a restricted role (salesperson, waiter, …).
/// A role with NO saved row in role_permissions (e.g. the Waiter role made
/// automatically for hotels) gets the starter set: Dashboard + Invoices.
/// Before this, "no row" meant "show every tab", so a waiter saw Admin.
RolePermissionSet? effectivePermissions(
    RolePermissionSet? saved, String? businessId, String? role) {
  // if (saved != null) return saved;
  if (saved != null) return withKotDefault(saved);
  if (businessId == null || role == null || role.isEmpty) return null;
  return switch (role) {
    'salesperson' => DefaultPermissions.salesperson(businessId),
    'accountant' => DefaultPermissions.accountant(businessId),
    _ => DefaultPermissions.forNewRole(businessId, role),
  };
}

@riverpod
Stream<RolePermissionSet?> rolePermissions(
    RolePermissionsRef ref, String businessId, String roleValue) {
  return ref
      .watch(permissionRepositoryProvider)
      .streamPermissions(businessId, roleValue);
}

// Stream the CURRENT logged-in user's permissions
// This is what all guard widgets use

//commented on 24 oct 2026
// @riverpod
// Stream<RolePermissionSet?> currentRolePermissions(
//     CurrentRolePermissionsRef ref) {
//   final member = ref.watch(currentMemberProvider).asData?.value;
//   final businessId = ref.watch(activeBusinessIdProvider);
//   if (member == null || businessId == null) return const Stream.empty();
//   return ref
//       .watch(permissionRepositoryProvider)
//       .streamPermissions(businessId, member.roleValue);
// }
// commented on 24 oct 2025 to fix customer screen FAB

@riverpod
Stream<RolePermissionSet?> currentRolePermissions(
    CurrentRolePermissionsRef ref) async* {
  final member = ref.watch(currentMemberProvider).asData?.value;
  final businessId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (member == null || businessId == null) {
    yield null;
    return;
  } // Stream.empty() never emits
  yield* ref
      .watch(permissionRepositoryProvider)
      .streamPermissions(businessId, member.roleValue);
}

@riverpod
bool hasScreenPermission(
    HasScreenPermissionRef ref, String screenKey, PermissionAction action) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  // ↑↑ [kept from before] end
  // final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value,
      ref.watch(activeBusinessProvider).asData?.value?.id,
      role);
  // if (role == 'owner') return true;
  if (isFullAccessRole(role)) return true;
  if (perms == null) return false;
  return switch (action) {
    PermissionAction.view => perms.canView(screenKey),
    PermissionAction.create => perms.canCreate(screenKey),
    PermissionAction.edit => perms.canEdit(screenKey),
    PermissionAction.delete => perms.canDelete(screenKey),
  };
}

// Quick check: can current user view a sensitive field?
// Usage: ref.watch(canViewFieldProvider(AppFieldKeys.productCostPrice))

@riverpod
bool canViewField(CanViewFieldRef ref, String fieldKey) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;

  // if (role == 'owner') return true;
  if (isFullAccessRole(role)) return true;
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  // ↑↑ [kept from before] end
  // final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value,
      ref.watch(activeBusinessProvider).asData?.value?.id,
      role);
  if (perms == null) return false;
  return perms.canViewField(fieldKey);
}

// Quick check: can current user edit a sensitive field?
@riverpod
bool canEditField(CanEditFieldRef ref, String fieldKey) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
  // if (role == 'owner') return true;
  if (isFullAccessRole(role)) return true;
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  // ↑↑ [kept from before] end
  // final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value,
      ref.watch(activeBusinessProvider).asData?.value?.id,
      role);
  if (perms == null) return false;
  return perms.canEditField(fieldKey);
}

// Quick check: can current user edit a sensitive field?

// Save updated permissions (Admin only)

@riverpod
class SavePermissionsNotifier extends _$SavePermissionsNotifier {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);
  Future<void> save(RolePermissionSet permissions) async {
    state = const AsyncValue.loading();
    final r = await AsyncValue.guard(() =>
        ref.read(permissionRepositoryProvider).savePermissions(permissions));
    state = r;
  }
}
