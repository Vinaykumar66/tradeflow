import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/preferences/shell_layout_provider.dart';
import 'package:tradeflow/core/theme/app_colors.dart';
import 'side_nav.dart';

class NavShell extends ConsumerWidget {
  final Widget child;
  final List<NavEntry> entries;
  final String location, bizName, subtitle, userName, userSubtitle;
  final String? bizLogoUrl;
  final void Function(String) onGo;
  final VoidCallback onBusinessTap, onProfile, onHelp, onLogout;
  const NavShell(
      {super.key,
      required this.child,
      required this.entries,
      required this.location,
      required this.bizName,
      required this.bizLogoUrl,
      required this.subtitle,
      required this.userName,
      required this.userSubtitle,
      required this.onGo,
      required this.onBusinessTap,
      required this.onProfile,
      required this.onHelp,
      required this.onLogout});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed = ref.watch(navCollapsedProvider);
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final useSide = kIsWeb || wide;
    final active = activeLeafPath(entries, location);
    final title = navLeaves(entries)
            .where((l) => l.path == active)
            .map((l) => l.label)
            .firstOrNull ??
        bizName;

    SideNav side(
            {required bool collapsed,
            VoidCallback? onToggle,
            required void Function(String) go}) =>
        SideNav(
            entries: entries,
            location: location,
            collapsed: collapsed,
            onToggleCollapse: onToggle,
            onGo: go,
            bizName: bizName,
            bizLogoUrl: bizLogoUrl,
            subtitle: subtitle,
            userName: userName,
            userSubtitle: userSubtitle,
            onHeaderTap: onBusinessTap,
            onProfile: onProfile,
            onLogout: onLogout);

    final actions = <Widget>[
      LayoutSwitchButton(side: useSide),
      IconButton(
          icon: const Icon(Icons.help_outline),
          tooltip: 'Help',
          onPressed: onHelp),
      IconButton(
          icon: const Icon(Icons.account_circle_outlined),
          tooltip: 'My profile',
          onPressed: onProfile),
    ];

    final Widget body;
    if (useSide && wide) {
      // Persistent side menu: expanded or collapsed (images 2 and 1)
      body = Scaffold(
          body: Row(children: [
        side(
            collapsed: collapsed,
            go: onGo,
            onToggle: () => ref.read(navCollapsedProvider.notifier).toggle()),
        Expanded(
            child: Scaffold(
                appBar: AppBar(
                    automaticallyImplyLeading: false,
                    title: Text(bizName),
                    actions: actions),
                body: child)),
      ]));
    } else if (useSide) {
      // Narrow screen: menu icon at the top left opens the drawer
      body = Scaffold(
          appBar: AppBar(title: Text(bizName), actions: actions),
          drawer: Drawer(
              child: Builder(
                  builder: (ctx) => side(
                      collapsed: false,
                      onToggle: null,
                      go: (p) {
                        Navigator.pop(ctx);
                        onGo(p);
                      }))),
          body: child);
    } else {
      // Bottom tabs
      var sel = entries
          .indexWhere((e) => navLeaves([e]).any((l) => l.path == active));
      if (sel < 0) sel = 0;
      body = Scaffold(
        appBar: AppBar(title: Text(bizName), actions: actions),
        body: child,
        bottomNavigationBar: entries.length < 2
            ? null
            : ScrollableBottomNav(
                entries: entries,
                selected: sel,
                onTap: (i) {
                  final p = firstPath(entries[i]);
                  if (p != null) onGo(p);
                }),
      );
    }

    return CallbackShortcuts(bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
          showPageSearch(context, entries, onGo),
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
          showPageSearch(context, entries, onGo),
    }, child: Focus(autofocus: true, child: body));
  }
}

class LayoutSwitchButton extends ConsumerWidget {
  final bool side; // is the side menu showing right now?
  const LayoutSwitchButton({super.key, required this.side});
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
      icon:
          Icon(side ? Icons.table_rows_outlined : Icons.view_sidebar_outlined),
      tooltip: side ? 'Switch to bottom tabs' : 'Switch to side menu',
      onPressed: () => ref.read(navCollapsedProvider.notifier).toggle());
}

class ScrollableBottomNav extends StatelessWidget {
  final List<NavEntry> entries;
  final int selected;
  final void Function(int) onTap;
  const ScrollableBottomNav(
      {super.key,
      required this.entries,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Container(
      height: 64,
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, -2))
          ]),
      child: SafeArea(
          top: false,
          child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                for (var i = 0; i < entries.length; i++)
                  GestureDetector(
                      onTap: () => onTap(i),
                      child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: i == selected ? 100 : 64,
                          height: 52,
                          margin: const EdgeInsets.symmetric(
                              horizontal: 2, vertical: 4),
                          clipBehavior: Clip.hardEdge,
                          decoration: BoxDecoration(
                              color: i == selected
                                  ? AppColors.primary.withValues(alpha: 0.12)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12)),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                    i == selected
                                        ? entries[i].activeIcon
                                        : entries[i].icon,
                                    size: 22,
                                    color: i == selected
                                        ? AppColors.primary
                                        : Colors.grey.shade500),
                                const SizedBox(height: 3),
                                Text(entries[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: i == selected ? 10 : 9,
                                        fontWeight: i == selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: i == selected
                                            ? AppColors.primary
                                            : Colors.grey.shade500)),
                              ]))),
              ]))));
}
