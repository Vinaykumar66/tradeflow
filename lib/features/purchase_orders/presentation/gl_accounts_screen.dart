// Settings → GL accounts (D-44): simple chart of accounts for PO lines
// and charges. Owner/admin only (like Roles and Billing options).
// Accounts are deactivated, never deleted (old POs and bills point to them).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../admin/application/permission_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../business/application/business_providers.dart';
import '../application/purchase_order_providers.dart';
import '../domain/purchase_order_models.dart';
import 'po_line_sheets.dart' show kPoButtonStyle;

// Same format as master codes (R-28): A–Z, 0–9, '-' or '/' between characters
final _codeFormat = RegExp(r'^[A-Z0-9]+([-/][A-Z0-9]+)*$');

class GlAccountsScreen extends ConsumerWidget {
  const GlAccountsScreen({super.key});

  void _toast(BuildContext context, String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));

  Future<void> _edit(BuildContext context, WidgetRef ref, String bizId,
      GlAccount? existing) async {
    final code = TextEditingController(text: existing?.code ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    var type = existing?.accountType ?? 'expense';
    var active = existing?.isActive ?? true;
    String? error;

    final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setD) => AlertDialog(
                  title: Text(
                      existing == null ? 'New GL account' : 'Edit GL account'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: code,
                        // a used code should not change (old bills show it)
                        readOnly: existing != null,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                            labelText: 'Code *', hintText: 'e.g. 5100')),
                    TextField(
                        controller: name,
                        decoration: const InputDecoration(
                            labelText: 'Name *',
                            hintText: 'e.g. Freight inward')),
                    DropdownButtonFormField<String>(
                        value: type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: [
                          for (final e in kGlTypes.entries)
                            DropdownMenuItem(
                                value: e.key, child: Text(e.value)),
                        ],
                        onChanged: (v) => setD(() => type = v ?? 'expense')),
                    SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Active'),
                        value: active,
                        onChanged: (v) => setD(() => active = v)),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    ElevatedButton(
                        style: kPoButtonStyle,
                        onPressed: () async {
                          final c = code.text.trim().toUpperCase();
                          if (c.isEmpty ||
                              c.length > 15 ||
                              !_codeFormat.hasMatch(c)) {
                            setD(() => error =
                                'Code: up to 15 letters/digits, "-" or "/" only between them.');
                            return;
                          }
                          if (name.text.trim().isEmpty) {
                            setD(() => error = 'Enter a name.');
                            return;
                          }
                          try {
                            await ref.read(glAccountRepositoryProvider).save(
                                GlAccount(
                                    id: existing?.id ?? '',
                                    businessId: bizId,
                                    code: c,
                                    name: name.text.trim(),
                                    accountType: type,
                                    isActive: active));
                            if (ctx.mounted) Navigator.pop(ctx, true);
                          } catch (e) {
                            setD(() => error = '$e'.contains('duplicate')
                                ? 'Code $c is already used.'
                                : 'Could not save: $e');
                          }
                        },
                        child: const Text('Save')),
                  ],
                )));
    // (controllers are not disposed here: the dialog may still be closing)
    if (saved == true) ref.invalidate(glAccountsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fullAccess = isFullAccessRole(
        ref.watch(currentMemberProvider).asData?.value?.roleValue);
    final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
    final async = ref.watch(glAccountsProvider);

    if (!fullAccess || bizId == null) {
      return Scaffold(
          appBar: CustomAppBar(title: 'GL accounts'),
          body: const Center(
              child: Text('Only the owner or admin can manage GL accounts.')));
    }

    return Scaffold(
      appBar: CustomAppBar(title: 'GL accounts', actions: [
        IconButton(
            tooltip: 'Add starter accounts',
            icon: const Icon(Icons.playlist_add),
            onPressed: () async {
              try {
                final n = await ref
                    .read(glAccountRepositoryProvider)
                    .addStarterAccounts(bizId);
                ref.invalidate(glAccountsProvider);
                if (context.mounted) {
                  _toast(
                      context,
                      n == 0
                          ? 'Starter accounts already added'
                          : 'Added $n accounts');
                }
              } catch (e) {
                if (context.mounted)
                  _toast(context, 'Could not add: $e', error: true);
              }
            }),
      ]),
      floatingActionButton: FloatingActionButton(
          heroTag: 'new_gl',
          tooltip: 'New GL account',
          onPressed: () => _edit(context, ref, bizId, null),
          child: const Icon(Icons.add)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load: $e')),
        data: (list) => list.isEmpty
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text(
                          'No GL accounts yet. PO lines and charges that are not stock need one.',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                          icon: const Icon(Icons.playlist_add),
                          label: const Text('Add starter accounts'),
                          onPressed: () async {
                            await ref
                                .read(glAccountRepositoryProvider)
                                .addStarterAccounts(bizId);
                            ref.invalidate(glAccountsProvider);
                          }),
                    ])))
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final a = list[i];
                  return ListTile(
                      title: Text(a.label,
                          style: TextStyle(
                              color: a.isActive ? null : Colors.grey)),
                      subtitle: Text(
                          '${kGlTypes[a.accountType] ?? a.accountType}${a.isActive ? '' : ' · inactive'}'),
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                      onTap: () => _edit(context, ref, bizId, a));
                }),
      ),
    );
  }
}
