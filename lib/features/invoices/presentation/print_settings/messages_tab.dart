import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/print_service.dart';
import 'package:tradeflow/features/invoices/templates/print_prefs.dart';
import 'package:tradeflow/features/invoices/templates/print_utils.dart';
import 'package:tradeflow/shared/models/business.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';

class MessagesTab extends ConsumerWidget {
  const MessagesTab({super.key});

  // Every change (add, edit, switch, delete) is saved straight away
  Future<void> _persist(BuildContext context, WidgetRef ref, Business biz,
          List<PrintTextBlock> list) =>
      PrintService.saveBusiness(
          context,
          ref,
          biz.copyWith(
              printPrefs: PrintPrefs(biz.printPrefs).withBlocks(list).raw));

  String _summary(PrintTextBlock b) {
    final parts = <String>[kPositionLabels[b.position] ?? ''];
    if (b.from != null || b.to != null) {
      parts.add(
          '${b.from == null ? 'any date' : fmtDate(b.from!, 'dd MMM yyyy')}'
          ' to ${b.to == null ? 'any date' : fmtDate(b.to!, 'dd MMM yyyy')}');
    }
    if (b.docTypes.isNotEmpty)
      parts.add(b.docTypes.map((d) => kDocTypeLabels[d] ?? d).join(', '));
    return parts.join('  |  ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    if (biz == null) return const Center(child: CircularProgressIndicator());
    final blocks = PrintPrefs(biz.printPrefs).blocks;

    return Scaffold(
      // floatingActionButton:
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('Add message'),
            onPressed: () => _chooseStarter(context, ref, biz, blocks)),
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const Text(
                  'These messages are printed on your bills. Use them for greetings, offers and shop rules. '
                  'A message can be limited to certain dates, such as Deepavali week.',
                  style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 12),
              if (blocks.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                        child: Text('No messages yet. Tap "Add message".'))),
              for (final b in blocks)
                Card(
                    child: ListTile(
                  isThreeLine: true,
                  title: Text(b.title.isEmpty ? 'Message' : b.title),
                  subtitle: Text('${b.text}\n${_summary(b)}',
                      maxLines: 4, overflow: TextOverflow.ellipsis),
                  onTap: () => _edit(context, ref, biz, blocks, b),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Switch(
                        value: b.enabled,
                        onChanged: (on) => _persist(context, ref, biz, [
                              for (final x in blocks)
                                x.id == b.id ? x.copyWith(enabled: on) : x
                            ])),
                    IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Delete',
                        onPressed: () => _persist(context, ref, biz, [
                              for (final x in blocks)
                                if (x.id != b.id) x
                            ])),
                  ]),
                )),
            ]),
      ),
    );
  }

  Future<void> _chooseStarter(BuildContext context, WidgetRef ref, Business biz,
      List<PrintTextBlock> all) async {
    final picked = await showModalBottomSheet<BlockStarter>(
        context: context,
        builder: (ctx) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              const ListTile(
                  title: Text('What would you like to add?',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              for (final s in kBlockStarters)
                ListTile(
                    title: Text(s.title),
                    subtitle: Text(s.text,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(ctx, s)),
              ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Write my own'),
                  onTap: () => Navigator.pop(
                      ctx,
                      const BlockStarter(
                          title: '', text: '', position: kPositionFooter))),
            ])));
    if (picked != null && context.mounted) {
      await _edit(context, ref, biz, all, null, starter: picked);
    }
  }

  /// One form for both "add" and "edit". [existing] is null when adding.
  Future<void> _edit(BuildContext context, WidgetRef ref, Business biz,
      List<PrintTextBlock> all, PrintTextBlock? existing,
      {BlockStarter? starter}) async {
    final titleCtrl =
        TextEditingController(text: existing?.title ?? starter?.title ?? '');
    final textCtrl =
        TextEditingController(text: existing?.text ?? starter?.text ?? '');
    var position = existing?.position ?? starter?.position ?? kPositionFooter;
    var bold = existing?.bold ?? starter?.bold ?? false;
    var center = existing?.center ?? starter?.center ?? true;
    DateTime? from = existing?.from, to = existing?.to;
    final docTypes = <String>{...?existing?.docTypes};

    final saved = await showModalBottomSheet<PrintTextBlock>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
        void insertToken(String token) {
          // puts {customer_name} etc. at the cursor
          final t = textCtrl.text, sel = textCtrl.selection;
          final start = sel.start < 0 ? t.length : sel.start;
          final end = sel.end < 0 ? start : sel.end;
          textCtrl.text = t.replaceRange(start, end, token);
          textCtrl.selection =
              TextSelection.collapsed(offset: start + token.length);
          setState(() {});
        }

        Future<void> pickDate(bool isFrom) async {
          final d = await showDatePicker(
              context: ctx,
              initialDate: (isFrom ? from : to) ?? DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2100));
          if (d != null)
            setState(() {
              if (isFrom) {
                from = d;
              } else {
                to = d;
              }
            });
        }

        final hasSpecialChars = RegExp(r'[^\x00-\x7F]').hasMatch(textCtrl.text);

        return Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(existing == null ? 'New message' : 'Edit message',
                    style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Name (only you see this)',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: textCtrl,
                    maxLines: 4,
                    maxLength: 400,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'What should be printed?',
                        border: OutlineInputBorder())),
                Wrap(spacing: 6, children: [
                  for (final p in kPlaceholders)
                    ActionChip(
                        label: Text(p, style: const TextStyle(fontSize: 11)),
                        onPressed: () => insertToken(p)),
                ]),
                if (hasSpecialChars)
                  const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                          'Only English letters, digits and common symbols print correctly for now. '
                          'Other scripts and symbols need a font that is not set up yet.',
                          style:
                              TextStyle(fontSize: 12, color: Colors.orange))),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                    value: position,
                    decoration: const InputDecoration(
                        labelText: 'Where on the bill?',
                        border: OutlineInputBorder()),
                    items: [
                      for (final e in kPositionLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value))
                    ],
                    onChanged: (v) => setState(() => position = v ?? position)),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bold'),
                    value: bold,
                    onChanged: (v) => setState(() => bold = v)),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Centred'),
                    value: center,
                    onChanged: (v) => setState(() => center = v)),
                const Text('Only on bills dated between (optional)'),
                Row(children: [
                  Expanded(
                      child: OutlinedButton(
                          onPressed: () => pickDate(true),
                          child: Text(from == null
                              ? 'From: any date'
                              : 'From ${fmtDate(from!, 'dd MMM yyyy')}'))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: OutlinedButton(
                          onPressed: () => pickDate(false),
                          child: Text(to == null
                              ? 'To: any date'
                              : 'To ${fmtDate(to!, 'dd MMM yyyy')}'))),
                  if (from != null || to != null)
                    IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() {
                              from = null;
                              to = null;
                            })),
                ]),
                const SizedBox(height: 12),
                const Text(
                    'Only on these documents (none ticked = all of them)'),
                Wrap(spacing: 8, children: [
                  for (final e in kDocTypeLabels.entries)
                    FilterChip(
                        label: Text(e.value),
                        selected: docTypes.contains(e.key),
                        onSelected: (on) => setState(() {
                              on ? docTypes.add(e.key) : docTypes.remove(e.key);
                            })),
                ]),
                const SizedBox(height: 16),
                SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                        child: const Text('Save message'),
                        onPressed: () {
                          if (textCtrl.text.trim().isEmpty) return;
                          if (from != null &&
                              to != null &&
                              to!.isBefore(from!)) {
                            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                                content: Text(
                                    'The "to" date is before the "from" date.')));
                            return;
                          }
                          Navigator.pop(
                              ctx,
                              PrintTextBlock(
                                  id: existing?.id ??
                                      DateTime.now()
                                          .microsecondsSinceEpoch
                                          .toString(),
                                  title: titleCtrl.text.trim(),
                                  text: textCtrl.text.trim(),
                                  position: position,
                                  bold: bold,
                                  center: center,
                                  enabled: existing?.enabled ?? true,
                                  from: from,
                                  to: to,
                                  docTypes: docTypes.toList()));
                        })),
              ])),
        );
      }),
    );

    if (saved == null || !context.mounted) return;
    final updated = existing == null
        ? [...all, saved]
        : [for (final b in all) b.id == saved.id ? saved : b];
    await _persist(context, ref, biz, updated);
  }
}
