// "My saved designs" for one layout (A4, Receipt, Dot matrix):
// pick a saved design (it becomes the one used for printing), save the
// current design under a new name, rename or delete a design.
// Used at the top of the Design tab and in the Receipt designer.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import 'package:tradeflow/features/invoices/templates/template_repository.dart';

// Saved designs of the active business for one layout
final savedDesignsProvider = FutureProvider.autoDispose
    .family<List<DesignInfo>, String>((ref, layout) async {
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;
  if (bizId == null) return const [];
  return TemplateRepository().listDesigns(bizId, layout);
});

class SavedDesignsBar extends ConsumerWidget {
  final String layout;
  const SavedDesignsBar({super.key, required this.layout});

  Future<String?> _askName(BuildContext context, String title,
      {String initial = ''}) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 40,
            decoration:
                const InputDecoration(hintText: 'e.g. Restaurant bill')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(templateEditorProvider(layout));
    final notifier = ref.read(templateEditorProvider(layout).notifier);
    // final designs =
    //     ref.watch(savedDesignsProvider(layout)).asData?.value ?? const [];
    final designsAsync = ref.watch(savedDesignsProvider(layout));
    if (designsAsync.hasError) {
      // show the real reason instead of "None saved yet"
      debugPrint('My saved designs failed: ${designsAsync.error}');
    }
    var designs = designsAsync.asData?.value ?? const <DesignInfo>[];
    // The design open in the editor is always in the list, even if the list
    // query returned nothing (e.g. it is still loading)
    if (editor.rowId != null && !designs.any((d) => d.id == editor.rowId)) {
      designs = [
        ...designs,
        DesignInfo(editor.rowId!, editor.name ?? 'Default', true)
      ];
    }
    final current = designs.any((d) => d.id == editor.rowId) ? editor.rowId : null;

    Future<void> saveAsNew() async {
      final name = await _askName(context, 'Save as a new design',
          initial: editor.name == null ? '' : '${editor.name} copy');
      if (name == null || name.isEmpty) return;
      final ok = await notifier.saveAs(name);
      ref.invalidate(savedDesignsProvider(layout));
      if (context.mounted) {
        _snack(context,
            ok ? '"$name" saved and in use' : 'Could not save: ${editor.error}');
      }
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
          child: DropdownButtonFormField<String>(
            key: ValueKey('designs-$layout-$current-${designs.length}'),
            initialValue: current,
            isExpanded: true,
            isDense: true,
            decoration: InputDecoration(
                labelText: 'My saved designs',
                border: const OutlineInputBorder(),
                isDense: true,
                errorText: designsAsync.hasError
                    ? 'Could not load: ${designsAsync.error}'
                    : null,
                errorMaxLines: 3),
            hint: Text(designs.isEmpty ? 'None saved yet' : 'Choose a design'),
            items: [
              for (final d in designs)
                DropdownMenuItem(
                    value: d.id,
                    child: Text(d.isDefault ? '${d.name}  (in use)' : d.name,
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (id) async {
              if (id == null || id == editor.rowId) return;
              if (editor.dirty) {
                final go = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Unsaved changes'),
                    content: const Text(
                        'Open the other design and lose the changes not saved yet?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Stay')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Open')),
                    ],
                  ),
                );
                if (go != true) return;
              }
              final ok = await notifier.openDesign(id);
              ref.invalidate(savedDesignsProvider(layout));
              if (context.mounted && ok) {
                _snack(context, 'Design opened – it is now used for printing');
              }
            },
          ),
        ),
        OutlinedButton.icon(
            icon: const Icon(Icons.save_as_outlined, size: 18),
            label: const Text('Save as new'),
            onPressed: editor.saving ? null : saveAsNew),
        if (current != null)
          PopupMenuButton<String>(
            tooltip: 'Rename or delete',
            onSelected: (v) async {
              final repo = TemplateRepository();
              if (v == 'rename') {
                final name = await _askName(context, 'Rename design',
                    initial: editor.name ?? '');
                if (name == null || name.isEmpty) return;
                await repo.renameDesign(current, name);
                await notifier.openDesign(current); // reload name
              } else {
                if (designs.length <= 1) {
                  if (context.mounted) {
                    _snack(context, 'Keep at least one design.');
                  }
                  return;
                }
                await repo.deleteDesign(current);
                // use another saved design so printing always has one
                final next = designs.firstWhere((d) => d.id != current);
                await notifier.openDesign(next.id);
              }
              ref.invalidate(savedDesignsProvider(layout));
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
      ],
    );
  }
}
