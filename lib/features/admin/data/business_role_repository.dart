// Roles of one business (table business_roles).
// Owner and admin are system roles: full access (D-28), cannot be changed.
// Every other role (salesperson, accountant, waiter, cashier, …) is created
// by the owner/admin and restricted by Permission Settings (role_permissions).

import '../../../core/permissions/default_permissions.dart';
import '../../../core/supabase/supabase_client.dart';
import 'permission_repository.dart';

class BusinessRole {
  final String businessId;
  final String roleValue; // saved on business_members.role_value, e.g. 'waiter'
  final String label; // shown to users, e.g. 'Waiter / Steward'
  final bool isSystem; // owner / admin
  final int sortOrder;

  const BusinessRole({
    required this.businessId,
    required this.roleValue,
    required this.label,
    required this.isSystem,
    required this.sortOrder,
  });

  factory BusinessRole.fromRow(Map<String, dynamic> r) => BusinessRole(
        businessId: r['business_id'] as String,
        roleValue: r['role_value'] as String,
        label: r['label'] as String? ?? r['role_value'] as String,
        isSystem: r['is_system'] as bool? ?? false,
        sortOrder: r['sort_order'] as int? ?? 0,
      );
}

class RoleException implements Exception {
  final String message;
  RoleException(this.message);
  @override
  String toString() => message;
}

class BusinessRoleRepository {
  // Live list of roles, ordered for display
  Stream<List<BusinessRole>> streamRoles(String businessId) => supabase
      .from('business_roles')
      .stream(primaryKey: ['business_id', 'role_value'])
      .eq('business_id', businessId)
      .map((rows) {
        final list = rows.map(BusinessRole.fromRow).toList();
        list.sort((a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.label.toLowerCase().compareTo(b.label.toLowerCase()));
        return list;
      });

  // 'Head Waiter' -> 'head_waiter' (letters, digits, underscore; max 30)
  static String slugFor(String label) {
    var s = label.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    s = s.replaceAll(RegExp(r'^_+|_+$'), '');
    if (s.isEmpty || !RegExp(r'^[a-z]').hasMatch(s)) s = 'role_$s';
    return s.length > 30 ? s.substring(0, 30) : s;
  }

  // Creates the role AND a starting permission row, so a member with this
  // role is never left with "no permissions at all".
  Future<void> addRole(
      {required String businessId,
      required String label,
      required int sortOrder}) async {
    final value = slugFor(label);
    if (value.length < 2) throw RoleException('Role name is too short.');
    try {
      await supabase.from('business_roles').insert({
        'business_id': businessId,
        'role_value': value,
        'label': label.trim(),
        'is_system': false,
        'sort_order': sortOrder,
      });
    } catch (e) {
      if (e.toString().contains('duplicate key')) {
        throw RoleException('A role called "${label.trim()}" already exists.');
      }
      rethrow;
    }
    await PermissionRepository()
        .savePermissions(DefaultPermissions.forNewRole(businessId, value));
  }

  Future<void> renameRole(BusinessRole role, String newLabel) async {
    await supabase
        .from('business_roles')
        .update({'label': newLabel.trim()})
        .eq('business_id', role.businessId)
        .eq('role_value', role.roleValue);
  }

  // A role in use by any member (active or not) cannot be deleted.
  Future<void> deleteRole(BusinessRole role) async {
    final users = await supabase
        .from('business_members')
        .select('uid')
        .eq('business_id', role.businessId)
        .eq('role_value', role.roleValue)
        .limit(1);
    if (users.isNotEmpty) {
      throw RoleException(
          'Members still have the role "${role.label}". Change their role first.');
    }
    await supabase
        .from('role_permissions')
        .delete()
        .eq('business_id', role.businessId)
        .eq('role_value', role.roleValue);
    await supabase
        .from('business_roles')
        .delete()
        .eq('business_id', role.businessId)
        .eq('role_value', role.roleValue);
  }

}
