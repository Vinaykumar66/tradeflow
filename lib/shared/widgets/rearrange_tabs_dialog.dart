// Profile → Display → Rearrange tabs: drag the tabs into your own order.
// Every move is saved at once and shows in the menu behind the dialog.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/preferences/shell_layout_provider.dart';
import 'nav_entries.dart';
import 'nav_tabs_provider.dart';
import 'side_nav.dart';

Future<void> showRearrangeTabsDialog(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const _RearrangeTabsDialog());

class _RearrangeTabsDialog extends ConsumerWidget {
  const _RearrangeTabsDialog();

  void _move(WidgetRef ref, List<NavEntry> visible, int from, int to) {
    // Flutter counts the target before the dragged row is taken out
    if (to > from) to--;
    final moved = [for (final t in visible) t.path!];
    moved.insert(to, moved.removeAt(from));

    // Tabs this user can't see now (e.g. Tables & KOT in a shop) keep
    // their place; only the visible ones change position.
    final all = sortTabs(kNavEntries, ref.read(navOrderProvider));
    final next = moved.iterator;
    final order = <String>[];
    for (final tab in all) {
      final path = tab.path!;
      if (moved.contains(path)) {
        next.moveNext();
        order.add(next.current);
      } else {
        order.add(path);
      }
    }
    ref.read(navOrderProvider.notifier).save(order);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = ref.watch(visibleTabsProvider);
    final isCustom = ref.watch(navOrderProvider).isNotEmpty;
    return AlertDialog(
      title: const Text('Rearrange tabs'),
      content: SizedBox(
        width: 360,
        height: 420,
        // no text selection here, it would fight with dragging (R-33)
        child: SelectionContainer.disabled(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false, // own handle, same on all devices
            itemCount: tabs.length,
            onReorder: (from, to) => _move(ref, tabs, from, to),
            itemBuilder: (_, i) => ListTile(
              key: ValueKey(tabs[i].path),
              contentPadding: EdgeInsets.zero,
              leading: Icon(tabs[i].icon),
              title: Text(tabs[i].label),
              trailing: ReorderableDragStartListener(
                index: i,
                child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.drag_handle)),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: isCustom
                ? () => ref.read(navOrderProvider.notifier).reset()
                : null,
            child: const Text('Reset')),
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    );
  }
}
