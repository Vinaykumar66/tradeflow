import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/preferences/shell_layout_provider.dart';
import 'package:tradeflow/core/theme/app_colors.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'side_nav.dart';
import 'side_menu_layout.dart';

const kNewNavBarColor = AppColors.primaryDark;

class NavShell extends ConsumerWidget {
  final Widget child;
  final List<NavEntry> entries;
  final List<NavEntry> searchEntries; // tabs + other pages
  final String location, bizName, subtitle, userName, userSubtitle;
  final String? bizLogoUrl;
  final void Function(String) onGo;
  final VoidCallback onBusinessTap, onProfile, onHelp, onLogout;
  const NavShell(
      {super.key,
      required this.child,
      required this.entries,
      required this.searchEntries,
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
    // final useSide = kIsWeb || wide; // [kept from before]
    // Profile → Display, or the switch button in the app bar
    final useSide = switch (ref.watch(shellLayoutProvider)) {
      ShellLayoutMode.sidebar => true,
      ShellLayoutMode.bottomTabs => false,
      ShellLayoutMode.auto => kIsWeb || wide,
    };
    final active = activeLeafPath(entries, location);
    // [kept from before] was not used
    // final title = navLeaves(entries)
    //         .where((l) => l.path == active)
    //         .map((l) => l.label)
    //         .firstOrNull ??
    //     bizName;

    SideNav side(
            {required bool collapsed,
            VoidCallback? onToggle,
            required void Function(String) go}) =>
        SideNav(
            entries: entries,
            searchEntries: searchEntries,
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
    final businesses = ref.watch(userBusinessListProvider).asData?.value ?? [];
    final canSwitchBusiness = businesses.length > 1;
    final actions = <Widget>[
      // The side menu has its own search; bottom tabs need it up here
      if (!useSide)
        IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search pages',
            onPressed: () => showPageSearch(context, searchEntries, onGo)),
      if (!useSide && canSwitchBusiness)
        IconButton(
            icon: const Icon(Icons.switch_access_shortcut),
            tooltip: 'Switch business',
            onPressed: onBusinessTap),
      LayoutSwitchButton(side: useSide),
      IconButton(
          icon: const Icon(Icons.account_circle_outlined),
          tooltip: 'My profile',
          onPressed: onProfile),
      IconButton(
          icon: const Icon(Icons.auto_awesome),
          tooltip: 'Assistant',
          onPressed: onHelp),
    ];

    final Widget body;
    if (useSide && wide) {
      // Persistent side menu: expanded or collapsed (images 2 and 1)
      body = Scaffold(
          body: SideMenuLayout(
        collapsed: collapsed,
        onToggle: () => ref.read(navCollapsedProvider.notifier).toggle(),
        menu: side(
            collapsed: collapsed,
            go: onGo,
            onToggle: () => ref.read(navCollapsedProvider.notifier).toggle()),
        page: Scaffold(
            appBar: AppBar(
                backgroundColor: kNewNavBarColor,
                automaticallyImplyLeading: false,
                title: Text(bizName),
                actions: actions),
            body: child),
        arrow: _CollapseHandle(
            collapsed: collapsed,
            onTap: () => ref.read(navCollapsedProvider.notifier).toggle()),
      ));
      //old
      //   body =
      //   Scaffold(
      //       body: Stack(fit: StackFit.expand, children: [
      //     Row(children: [
      //       side(
      //           collapsed: collapsed,
      //           go: onGo,
      //           onToggle: () => ref.read(navCollapsedProvider.notifier).toggle()),
      //       Expanded(
      //           child: Scaffold(
      //               appBar: AppBar(
      //                 backgroundColor: AppColors.primaryDark,
      //                 // iconTheme: IconThemeData(color: AppColors.primary),
      //                 automaticallyImplyLeading: false,
      //                 title: Text(
      //                   bizName,
      //                   style: TextStyle(color: AppColors.background),
      //                 ),
      //                 actions: actions,
      //                 iconTheme: IconThemeData(color: AppColors.background),
      //               ),
      //               body: child)),
      //     ]),
      //     // Dark arrow on the line between the menu and the page.
      //     // 18 = half the arrow (12) + its invisible tap area (6)
      //     Positioned(
      //         left: (collapsed ? kSideNavRailWidth : kSideNavWidth) - 18,
      //         top: MediaQuery.paddingOf(context).top + 22,
      //         child: _CollapseHandle(
      //             collapsed: collapsed,
      //             onTap: () => ref.read(navCollapsedProvider.notifier).toggle())),
      //   ]));
    } else if (useSide) {
      // Narrow screen: menu icon at the top left opens the drawer
      body = Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.background,
            title: Text(
              bizName,
              style: TextStyle(color: AppColors.primaryDark),
            ),
            actions: actions,
            iconTheme: IconThemeData(color: AppColors.primaryDark),
          ),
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
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: Text(
            bizName,
            style: TextStyle(color: AppColors.primaryDark),
          ),
          actions: actions,
          iconTheme: IconThemeData(color: AppColors.primaryDark),
        ),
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
          showPageSearch(context, searchEntries, onGo),
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
          showPageSearch(context, searchEntries, onGo),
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
      // [kept from before] bug: this only collapsed the side menu
      // onPressed: () => ref.read(navCollapsedProvider.notifier).toggle());
      onPressed: () => ref
          .read(shellLayoutProvider.notifier)
          .set(side ? ShellLayoutMode.bottomTabs : ShellLayoutMode.sidebar));
}

/// Small dark tab with an arrow: opens or collapses the side menu
class _CollapseHandle extends StatelessWidget {
  final bool collapsed;
  final VoidCallback onTap;
  const _CollapseHandle({required this.collapsed, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
      message: collapsed ? 'Expand menu' : 'Collapse menu',
      child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                  padding: const EdgeInsets.all(6), // easier to tap
                  child: Container(
                      width: 24,
                      height: 26,
                      decoration: BoxDecoration(
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 4)
                          ],
                          color:
                              AppColors.background, //const Color(0xFF45484D),
                          borderRadius: BorderRadius.circular(20)),
                      child: Icon(
                          collapsed ? Icons.chevron_right : Icons.chevron_left,
                          size: 20,
                          color: AppColors.primaryDark // Colors.white
                          ))))));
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

  // Grows with the content instead of a fixed height, so nothing overflows
  // on phones with large fonts or navigation buttons (R-30)
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: DecoratedBox(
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
              // The bar can also be dragged with a mouse (web, desktop)
              child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                  child: LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ConstrainedBox(
                              // full width, so few tabs are centred
                              constraints:
                                  BoxConstraints(minWidth: box.maxWidth - 8),
                              child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (var i = 0; i < entries.length; i++)
                                      _tab(i),
                                  ]))))))));

  Widget _tab(int i) {
    final isSelected = i == selected;
    final color = isSelected ? AppColors.primary : Colors.grey.shade600;
    return GestureDetector(
        onTap: () => onTap(i),
        behavior: HitTestBehavior.opaque, // the whole tab is tappable
        child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: isSelected ? 100 : 68,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12)),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(isSelected ? entries[i].activeIcon : entries[i].icon,
                      size: 22, color: color),
                  const SizedBox(height: 3),
                  Text(entries[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: isSelected ? 10 : 9,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          color: color)),
                ])));
  }

  // ↓↓ [kept from before] fixed height version
  //   @override
  //   Widget build(BuildContext context) => Container(
  //       height: 64,
  //       decoration: BoxDecoration(
  //           color: Theme.of(context).colorScheme.surface,
  //           boxShadow: [
  //             BoxShadow(
  //                 color: Colors.black.withValues(alpha: 0.08),
  //                 blurRadius: 8,
  //                 offset: const Offset(0, -2))
  //           ]),
  //       child: SafeArea(
  //           top: false,
  //           child: SingleChildScrollView(
  //               scrollDirection: Axis.horizontal,
  //               padding: const EdgeInsets.symmetric(horizontal: 4),
  //               child: Row(children: [
  //                 for (var i = 0; i < entries.length; i++)
  //                   GestureDetector(
  //                       onTap: () => onTap(i),
  //                       child: AnimatedContainer(
  //                           duration: const Duration(milliseconds: 200),
  //                           width: i == selected ? 100 : 64,
  //                           height: 52,
  //                           margin: const EdgeInsets.symmetric(
  //                               horizontal: 2, vertical: 4),
  //                           clipBehavior: Clip.hardEdge,
  //                           decoration: BoxDecoration(
  //                               color: i == selected
  //                                   ? AppColors.primary.withValues(alpha: 0.12)
  //                                   : Colors.transparent,
  //                               borderRadius: BorderRadius.circular(12)),
  //                           child: Column(
  //                               mainAxisAlignment: MainAxisAlignment.center,
  //                               children: [
  //                                 Icon(
  //                                     i == selected
  //                                         ? entries[i].activeIcon
  //                                         : entries[i].icon,
  //                                     size: 22,
  //                                     color: i == selected
  //                                         ? AppColors.primary
  //                                         : Colors.grey.shade500),
  //                                 const SizedBox(height: 3),
  //                                 Text(entries[i].label,
  //                                     maxLines: 1,
  //                                     overflow: TextOverflow.ellipsis,
  //                                     style: TextStyle(
  //                                         fontSize: i == selected ? 10 : 9,
  //                                         fontWeight: i == selected
  //                                             ? FontWeight.bold
  //                                             : FontWeight.normal,
  //                                         color: i == selected
  //                                             ? AppColors.primary
  //                                             : Colors.grey.shade500)),
  //                               ]))),
  //               ]))));
  // ↑↑ end
}
