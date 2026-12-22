// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:freezed_annotation/freezed_annotation.dart';
// import '../../../core/constants/permission_keys.dart';
// import '../../../core/di/repository_providers.dart';
// import '../../../core/permissions/default_permissions.dart';
// import '../../../core/theme/app_colors.dart';
// import '../../../features/auth/application/auth_providers.dart';
// import '../../../shared/models/permission.dart';
// import '../application/permission_providers.dart';

// class PermissionConfigScreen extends ConsumerStatefulWidget {
//   const PermissionConfigScreen({super.key});
//   @override
//   ConsumerState<PermissionConfigScreen> createState() =>
//       _PermissionConfigScreenState();
// }

// class _PermissionConfigScreenState extends ConsumerState<PermissionConfigScreen>
//     with SingleTickerProviderStateMixin {
//   late TabController _tabs;
//   final _roles = ['admin', 'salesperson', 'accountant'];

//   @override
//   void initState() {
//     super.initState();
//     _tabs = TabController(length: 3, vsync: this);
//   }

//   @override
//   void dispose() {
//     _tabs.dispose();
//     super.dispose();
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Permission Settings'),
//         bottom: TabBar(
//           controller: _tabs,
//           tabs: const [
//             Tab(text: 'Admin'),
//             Tab(text: 'Salesperson'),
//             Tab(text: 'Accountant'),
//           ],
//         ),
//       ),
//       body: TabBarView(
//         children:
//             _roles.map((role) => _RolePermissionTab(roleValue: role)).toList(),
//       ),
//     );
//   }
// }

// class _RolePermissionTab extends ConsumerStatefulWidget {
//   final String roleValue;
//   const _RolePermissionTab({required this.roleValue});
//   @override
//   ConsumerState<_RolePermissionTab> createState() => _RolePermissionTabState();
// }

// class _RolePermissionTabState extends ConsumerState<_RolePermissionTab> {
//   RolePermissionSet? _editing;
//   @override
//   Widget build(BuildContext context) {
//     final bizId = ref.watch(activeBusinessIdProvider) ?? '';
//     final permAsync =
//         ref.watch(rolePermissionsProvider(bizId, widget.roleValue));
//     return permAsync.when(
//       loading: () => const Center(
//         child: CircularProgressIndicator(),
//       ),
//       error: (e, _) => Center(child: Text('Error: $e')),
//       data: (perms) {
//         _editing ??= perms ?? _defaultFor(bizId);
//         return _buildForm();
//       },
//     );
//   }

//   RolePermissionSet _defaultFor(String bizId) => switch (widget.roleValue) {
//         'admin' => DefaultPermissions.admin(bizId),
//         'salesperson' => DefaultPermissions.salesperson(bizId),
//         _ => DefaultPermissions.accountant(bizId),
//       };

//   Widget _buildForm() {
//     if (_editing == null) return const SizedBox.shrink();
//     final saving = ref.watch(savePermissionsNotifierProvider) is AsyncLoading;

//     return ListView(
//       padding: const EdgeInsets.all(16),
//       children: [
// //screen permissions
//         Text(
//           'Screen Access',
//           style: Theme.of(context)
//               .textTheme
//               .titleMedium
//               ?.copyWith(color: AppColors.primary, fontWeight: FontWeight.bold),
//         ),
//         const SizedBox(height: 8),
//         ..._editing!.screens.map((screen) => _ScreenPermissionTile(
//               permission: screen,
//               readOnly: widget.roleValue == 'admin',
//               onChanged: (updated) => setState(() {
//                 final screens = _editing!.screens.toList();
//                 final idx =
//                     screens.indexWhere((s) => s.screenKey == updated.screenKey);
//                 if (idx >= 0) screens[idx] = updated;
//                 _editing = _editing!.copyWith(screens: screens);
//               }),
//             )),
//         const Divider(height: 32),

// //Field permissions

//         Text('Sensitive Field Access',
//             style: Theme.of(context).textTheme.titleMedium?.copyWith(
//                 color: AppColors.primary, fontWeight: FontWeight.bold)),
//         const SizedBox(height: 8),
//         ..._editing!.fields.map((field) => _FieldPermissionTile(
//               permission: field,
//               readOnly: widget.roleValue == 'admin',
//               onChanged: (updated) => setState(() {
//                 final fields = _editing!.fields.toList();
//                 final idx =
//                     fields.indexWhere((f) => f.fieldKey == updated.fieldKey);
//                 if (idx >= 0) fields[idx] = updated;
//                 _editing = _editing!.copyWith(fields: fields);
//               }),
//             )),
//         const SizedBox(height: 32),
//       ],
//     );
//   }

//   Future<void> _save() async {
//     if (_editing == null) return;
//     await ref.read(savePermissionsNotifierProvider.notifier).save(_editing!);
//     if (mounted)
//       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
//         content: Text('Permissions saved'),
//         backgroundColor: AppColors.success,
//       ));
//   }
// }

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/di/repository_providers.dart';
import '../../../core/permissions/default_permissions.dart';
import '../../../core/theme/app_colors.dart';
// R-17: business comes from activeBusinessProvider (was auth_providers' activeBusinessIdProvider)
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/permission.dart';
import '../application/permission_providers.dart';
import '../application/team_setup_providers.dart';
import '../data/business_role_repository.dart';

// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] class PermissionConfigScreen extends ConsumerStatefulWidget {
// ↑↑ [kept from before] end
class PermissionConfigScreen extends ConsumerWidget {
  const PermissionConfigScreen({super.key});
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] @override
  // [kept from before] ConsumerState<PermissionConfigScreen> createState() =>
  // [kept from before] _PermissionConfigScreenState();
  // [kept from before] }

  // [kept from before] class _PermissionConfigScreenState extends ConsumerState<PermissionConfigScreen>
  // [kept from before] with SingleTickerProviderStateMixin {
  // [kept from before] late TabController _tabs;
  // [kept from before] // final _roles = ['admin', 'salesperson', 'accountant'];
  // [kept from before] final _roles = ['salesperson', 'accountant'];
  // [kept from before] String _roleLabel(String r) => r[0].toUpperCase() + r.substring(1);
  // [kept from before] @override
  // [kept from before] void initState() {
  // [kept from before] super.initState();
  // [kept from before] // Length follows the roles list, so adding a role can't break it
  // [kept from before] _tabs = TabController(length: _roles.length, vsync: this);
  // [kept from before] }
  // ↑↑ [kept from before] end

  @override
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] void dispose() {
  // [kept from before] _tabs.dispose();
  // [kept from before] super.dispose();
  // [kept from before] }
  // ↑↑ [kept from before] end
  Widget build(BuildContext context, WidgetRef ref) {
    final rolesAsync = ref.watch(businessRolesProvider);
    // Owner and admin always have full access (D-28), so they get no tab.
    final roles = (rolesAsync.asData?.value ?? const <BusinessRole>[])
        .where((r) => !r.isSystem)
        .toList();

    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] @override
    // [kept from before] Widget build(BuildContext context) {
    // [kept from before] return Scaffold(
    // [kept from before] appBar: CustomAppBar(
    // [kept from before] title: 'Permission Settings',
    // [kept from before] bottom: TabBar(
    // [kept from before] controller: _tabs,
    // [kept from before] tabs: _roles.map((r) => Tab(text: _roleLabel(r))).toList(),
    // [kept from before] // controller: _tabs,
    // [kept from before] // tabs: const [
    // [kept from before] //   Tab(text: 'Admin'),
    // [kept from before] //   Tab(text: 'Salesperson'),
    // [kept from before] //   Tab(text: 'Accountant'),
    // [kept from before] // ],
    // ↑↑ [kept from before] end
    if (rolesAsync.isLoading && roles.isEmpty) {
      return const Scaffold(
          appBar: CustomAppBar(title: 'Permission Settings'),
          body: Center(child: CircularProgressIndicator()));
    }
    if (roles.isEmpty) {
      return const Scaffold(
          appBar: CustomAppBar(title: 'Permission Settings'),
          body: Center(
              child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'No roles to configure yet. Add a role in Admin → Roles.',
                      textAlign: TextAlign.center))));
    }

    // One tab per role. The key makes Flutter build a new tab controller
    // whenever roles are added or removed.
    return DefaultTabController(
      key: ValueKey(roles.map((r) => r.roleValue).join(',')),
      length: roles.length,
      child: Scaffold(
        appBar: CustomAppBar(
          title: 'Permission Settings',
          bottom: TabBar(
            isScrollable: true,
            tabs: roles.map((r) => Tab(text: r.label)).toList(),
          ),
        ),
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] ),
        // [kept from before] body: TabBarView(
        // [kept from before] // FIX: TabBarView must use the same controller as TabBar,
        // [kept from before] // otherwise it throws "No TabController for TabBarView".
        // [kept from before] controller: _tabs,
        // [kept from before] children:
        // [kept from before] _roles.map((role) => _RolePermissionTab(roleValue: role)).toList(),
        // ↑↑ [kept from before] end
        body: TabBarView(
          children: roles
              .map((r) => _RolePermissionTab(
                  key: ValueKey(r.roleValue), roleValue: r.roleValue))
              .toList(),
        ),
      ),
    );
  }
}

class _RolePermissionTab extends ConsumerStatefulWidget {
  final String roleValue;
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] const _RolePermissionTab({required this.roleValue});
  // ↑↑ [kept from before] end
  const _RolePermissionTab({super.key, required this.roleValue});
  @override
  ConsumerState<_RolePermissionTab> createState() => _RolePermissionTabState();
}

class _RolePermissionTabState extends ConsumerState<_RolePermissionTab> {
  RolePermissionSet? _editing;

  // bool get _readOnly => widget.roleValue == 'admin';
  bool get _readOnly => false;

  @override
  Widget build(BuildContext context) {
    // FIX: wait for the business instead of querying with an empty id ('')
    final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final permAsync =
        ref.watch(rolePermissionsProvider(bizId, widget.roleValue));
    return permAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Could not load permissions: $e',
                  textAlign: TextAlign.center))),
      data: (perms) {
        // _editing ??= perms ?? _defaultFor(bizId);
        // Every screen is listed, also ones added after the role was saved
        // (e.g. Tables & KOT)
        _editing ??= _withAllScreens(perms ?? _defaultFor(bizId), bizId);
        return _buildForm();
      },
    );
  }

  RolePermissionSet _withAllScreens(RolePermissionSet p, String bizId) {
    final withKot = withKotDefault(p); // old rows: follow Invoices → Create
    final have = withKot.screens.map((s) => s.screenKey).toSet();
    final missing = DefaultPermissions.admin(bizId)
        .screens
        .where((s) => !have.contains(s.screenKey))
        .map((s) => ScreenPermission(screenKey: s.screenKey, canView: false));
    return withKot.copyWith(screens: [...withKot.screens, ...missing]);
  }

  // Used only when a role has no saved permissions yet
  RolePermissionSet _defaultFor(String bizId) => switch (widget.roleValue) {
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] 'admin' => DefaultPermissions.admin(bizId),
        // ↑↑ [kept from before] end
        'salesperson' => DefaultPermissions.salesperson(bizId),
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] _ => DefaultPermissions.accountant(bizId),
        // ↑↑ [kept from before] end
        'accountant' => DefaultPermissions.accountant(bizId),
        // Any role created by the owner/admin (waiter, cashier, …)
        _ => DefaultPermissions.forNewRole(bizId, widget.roleValue),
      };

  Widget _buildForm() {
    if (_editing == null) return const SizedBox.shrink();
    final saving = ref.watch(savePermissionsNotifierProvider) is AsyncLoading;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Screen permissions
        Text('Screen Access',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.primary, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._editing!.screens.map((screen) => _ScreenPermissionTile(
              permission: screen,
              readOnly: _readOnly,
              onChanged: (updated) => setState(() {
                final screens = _editing!.screens.toList();
                final idx =
                    screens.indexWhere((s) => s.screenKey == updated.screenKey);
                if (idx >= 0) screens[idx] = updated;
                _editing = _editing!.copyWith(screens: screens);
              }),
            )),
        const Divider(height: 32),

        // Field permissions
        Text('Sensitive Field Access',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.primary, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._editing!.fields.map((field) => _FieldPermissionTile(
              permission: field,
              readOnly: _readOnly,
              onChanged: (updated) => setState(() {
                final fields = _editing!.fields.toList();
                final idx =
                    fields.indexWhere((f) => f.fieldKey == updated.fieldKey);
                if (idx >= 0) fields[idx] = updated;
                _editing = _editing!.copyWith(fields: fields);
              }),
            )),
        const SizedBox(height: 24),

        // FIX: there was no Save button, so _save() was never called
        if (!_readOnly)
          FilledButton.icon(
            icon: saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: const Text('Save'),
            onPressed: saving ? null : _save,
          ),
        const SizedBox(height: 32),
      ],
    );
  }

  Future<void> _save() async {
    if (_editing == null) return;
    await ref.read(savePermissionsNotifierProvider.notifier).save(_editing!);
    if (!mounted) return;

    // FIX: show the real result, not "saved" every time
    final result = ref.read(savePermissionsNotifierProvider);
    final failed = result is AsyncError;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(failed
          ? 'Save failed: ${(result as AsyncError).error}'
          : 'Permissions saved'),
      backgroundColor: failed ? Colors.red : AppColors.success,
    ));
  }
}

class _ScreenPermissionTile extends StatelessWidget {
  final ScreenPermission permission;
  final bool readOnly;
  final ValueChanged<ScreenPermission> onChanged;
  const _ScreenPermissionTile(
      {required this.permission,
      required this.readOnly,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                // permission.screenKey.toUpperCase(),
                // permission.screenKey == AppScreenKeys.kot
                //     ? 'TABLES & KOT (hotels)'
                //     : permission.screenKey.toUpperCase(),
                switch (permission.screenKey) {
                  AppScreenKeys.kot => 'TABLES & KOT (hotels)',
                  AppScreenKeys.reports => 'REPORTS (opens the Reports tab)',
                  AppScreenKeys.reportsGst =>
                    'GST REPORTS (GSTR-1, HSN, GSTR-3B)',
                  AppScreenKeys.reportsStaff => 'STAFF ORDERS REPORT (hotels)',
                  // Purchasing / sales order module (D-42 … D-54)
                  AppScreenKeys.purchaseOrders => 'PURCHASE ORDERS',
                  AppScreenKeys.goodsReceipts =>
                    'GOODS RECEIPT (goods / service acceptance, no prices)',
                  AppScreenKeys.purchases =>
                    'PURCHASE BILLS (incl. Bill against PO)',
                  AppScreenKeys.salesOrders => 'SALES ORDERS',
                  AppScreenKeys.reportsPoOpen => 'PO REPORT – OPEN POS',
                  AppScreenKeys.reportsPoPending =>
                    'PO REPORT – PENDING DELIVERIES',
                  AppScreenKeys.reportsPoUnbilled =>
                    'PO REPORT – RECEIVED NOT BILLED',
                  AppScreenKeys.reportsPoVendor => 'PO REPORT – BY VENDOR',
                  // Sales order reports (Reports → Sales)
                  AppScreenKeys.reportsSoOpen => 'SO REPORT – OPEN SALES ORDERS',
                  AppScreenKeys.reportsSoPendingInvoice =>
                    'SO REPORT – PENDING INVOICING',
                  AppScreenKeys.reportsSoPendingOrder =>
                    'SO REPORT – PENDING ORDERING (not on a PO)',
                  AppScreenKeys.reportsSoCustomer => 'SO REPORT – BY CUSTOMER',
                  _ => permission.screenKey.toUpperCase(),
                },
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final (label, value, update) in [
                  (
                    'View',
                    permission.canView,
                    (bool v) => onChanged(permission.copyWith(canView: v))
                  ),
                  (
                    'Create',
                    permission.canCreate,
                    (bool v) => onChanged(permission.copyWith(canCreate: v))
                  ),
                  (
                    'Edit',
                    permission.canEdit,
                    (bool v) => onChanged(permission.copyWith(canEdit: v))
                  ),
                  (
                    'Delete',
                    permission.canDelete,
                    (bool v) => onChanged(permission.copyWith(canDelete: v))
                  ),
                ])
                  FilterChip(
                    label: Text(label),
                    selected: value,
                    onSelected: readOnly ? null : update,
                  ),
              ]),
            ],
          )),
    );
  }
}

// Single field permission toggle row

class _FieldPermissionTile extends StatelessWidget {
  final FieldPermission permission;
  final bool readOnly;
  final ValueChanged<FieldPermission> onChanged;
  const _FieldPermissionTile(
      {required this.permission,
      required this.readOnly,
      required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Card(
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        Expanded(
            child: Text(
          permission.fieldKey.replaceAll('_', ' ').toUpperCase(),
          style: const TextStyle(fontSize: 13),
        )),
        FilterChip(
            label: const Text('Can View'),
            selected: permission.canView,
            onSelected: readOnly
                ? null
                : (v) => onChanged(permission.copyWith(canView: v))),
        const SizedBox(width: 8),
        FilterChip(
            label: const Text('Can Edit'),
            selected: permission.canEdit,
            onSelected: readOnly || !permission.canView
                ? null
                : (v) => onChanged(permission.copyWith(canEdit: v))),
      ]),
    ));
  }
}
