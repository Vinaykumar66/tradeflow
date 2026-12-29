import 'package:flutter/material.dart';
import 'package:tradeflow/core/theme/app_colors.dart';
import 'nav_shell.dart' show kNewNavBarColor;

class NavEntry {
  final String label, screenKey, section;
  final IconData icon, activeIcon;
  final String? path; // null = a group header with no page of its own
  final List<NavEntry> children;
  final int badge; // 0 = none
  final bool restaurantOnly; // hotels / restaurants only
  final bool ownerAdminOnly; // search pages inside Settings
  final String? reportKey; // report group that needs its own switch (R-40)
  const NavEntry({
    required this.label,
    required this.icon,
    IconData? activeIcon,
    this.path,
    required this.screenKey,
    this.children = const [],
    this.section = 'MAIN',
    this.badge = 0,
    this.restaurantOnly = false,
    this.ownerAdminOnly = false,
    this.reportKey,
  }) : activeIcon = activeIcon ?? icon;

  // NavEntry withChildren(List<NavEntry> c) => NavEntry( ... ) // [kept from before]
  NavEntry withChildren(List<NavEntry> c) => _copy(children: c);
  NavEntry withSection(String s) => _copy(section: s);

  NavEntry _copy({List<NavEntry>? children, String? section}) => NavEntry(
      label: label,
      icon: icon,
      activeIcon: activeIcon,
      path: path,
      screenKey: screenKey,
      children: children ?? this.children,
      section: section ?? this.section,
      badge: badge,
      restaurantOnly: restaurantOnly,
      ownerAdminOnly: ownerAdminOnly,
      reportKey: reportKey);
}

List<NavEntry> navLeaves(List<NavEntry> entries) => [
      for (final e in entries)
        if (e.children.isEmpty)
          ...(e.path == null ? const <NavEntry>[] : [e])
        else
          ...e.children.where((c) => c.path != null),
    ];

// The most specific page that matches the current location
String? activeLeafPath(List<NavEntry> entries, String location) {
  String? best;
  for (final l in navLeaves(entries)) {
    final p = l.path!;
    if ((location == p || location.startsWith('$p/')) &&
        (best == null || p.length > best.length)) best = p;
  }
  return best;
}

List<NavEntry> filterNav(
    List<NavEntry> all, bool Function(String key) canView) {
  final out = <NavEntry>[];
  for (final e in all) {
    if (e.children.isEmpty) {
      if (canView(e.screenKey)) out.add(e);
    } else {
      final kids = e.children.where((c) => canView(c.screenKey)).toList();
      if (kids.isNotEmpty) out.add(e.withChildren(kids));
    }
  }
  return out;
}

String? firstPath(NavEntry e) =>
    e.path ?? e.children.map((c) => c.path).whereType<String>().firstOrNull;

Future<void> showPageSearch(BuildContext context, List<NavEntry> entries,
    void Function(String) onGo) async {
  final all = navLeaves(entries);
  final picked = await showDialog<String>(
      context: context,
      builder: (ctx) {
        var q = '';
        return StatefulBuilder(builder: (ctx, setState) {
          final hits = all
              .where((e) => e.label.toLowerCase().contains(q.toLowerCase()))
              .toList();
          return AlertDialog(
              title: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                      hintText: 'Search pages', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => q = v),
                  onSubmitted: (_) {
                    if (hits.isNotEmpty) Navigator.pop(ctx, hits.first.path);
                  }),
              content: SizedBox(
                  width: 360,
                  height: 280,
                  child: ListView(children: [
                    for (final e in hits)
                      ListTile(
                          leading: Icon(e.icon),
                          title: Text(e.label),
                          onTap: () => Navigator.pop(ctx, e.path)),
                  ])));
        });
      });
  if (picked != null) onGo(picked);
}

// ── Colours of the new design: change them here ─────────────────────────────
/// Side bar. Same as the top bar; for its own colour write e.g.
/// Color(0xFF004D40). It was white before: Color(0xFFFFFFFF).
const Color kSideNavColor = AppColors.primaryDark;

/// The small arrow that opens and closes the side bar (was 0xFF45484D)
const Color kNavArrowColor = Color(0xFFFFFFFF);

// The colours below follow from the side bar colour, so text and icons stay
// readable on a dark and on a light side bar.
final bool _darkBar =
    ThemeData.estimateBrightnessForColor(kSideNavColor) == Brightness.dark;
final Color _navText = _darkBar ? Colors.white : Colors.black87;
final Color _navFaint = _darkBar ? Colors.white70 : Colors.grey.shade600;
final Color _navLine = _darkBar ? Colors.white24 : Colors.grey.shade300;
final Color _navSelected = _darkBar ? Colors.white : AppColors.primary;
final Color _navSelectedFill = _darkBar
    ? Colors.white.withValues(alpha: 0.18)
    : AppColors.primary.withValues(alpha: 0.12);

/// Arrow icon: dark on a light arrow, white on a dark one
final Color kNavArrowIconColor =
    ThemeData.estimateBrightnessForColor(kNavArrowColor) == Brightness.dark
        ? Colors.white
        : Colors.black87;

// Menu widths: open, and icons only
const kSideNavWidth = 264.0;
const kSideNavRailWidth = 72.0;

String _initial(String s) => s.trim().isEmpty ? '?' : s.trim()[0].toUpperCase();

class SideNav extends StatefulWidget {
  final List<NavEntry> entries;
  final List<NavEntry> searchEntries; // tabs + other pages
  final String location, bizName, subtitle, userName, userSubtitle;
  final String? bizLogoUrl;
  final bool collapsed;
  final VoidCallback? onToggleCollapse; // null inside the mobile drawer
  final void Function(String path) onGo;
  final VoidCallback onHeaderTap, onProfile, onLogout;
  const SideNav(
      {super.key,
      required this.entries,
      required this.searchEntries,
      required this.location,
      required this.collapsed,
      required this.onToggleCollapse,
      required this.onGo,
      required this.bizName,
      required this.bizLogoUrl,
      required this.subtitle,
      required this.userName,
      required this.userSubtitle,
      required this.onHeaderTap,
      required this.onProfile,
      required this.onLogout});
  @override
  State<SideNav> createState() => _SideNavState();
}

class _SideNavState extends State<SideNav> {
  final Set<String> _open = {};
  String? get _active => activeLeafPath(widget.entries, widget.location);

  @override
  void initState() {
    super.initState();
    _openActiveGroup();
  }

  @override
  void didUpdateWidget(SideNav old) {
    super.didUpdateWidget(old);
    if (old.location != widget.location) _openActiveGroup();
  }

  void _openActiveGroup() {
    for (final e in widget.entries) {
      if (e.children.any((c) => c.path == _active)) _open.add(e.label);
    }
  }

  Map<String, List<NavEntry>> get _sections {
    final m = <String, List<NavEntry>>{};
    for (final e in widget.entries) {
      m.putIfAbsent(e.section, () => []).add(e);
    }
    return m;
  }

  Widget _logo(double size) => CircleAvatar(
      radius: size / 2,
      // white circle on a dark side bar, so it stands out
      backgroundColor: _darkBar ? Colors.white : AppColors.primary,
      backgroundImage:
          widget.bizLogoUrl == null ? null : NetworkImage(widget.bizLogoUrl!),
      onBackgroundImageError: widget.bizLogoUrl == null ? null : (_, __) {},
      child: widget.bizLogoUrl == null
          ? Text(_initial(widget.bizName),
              style: TextStyle(
                  color: _darkBar ? kSideNavColor : Colors.white,
                  fontWeight: FontWeight.bold))
          : null);

  Widget _badge(int n) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
          color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
      child: Text('$n',
          style: const TextStyle(color: Colors.white, fontSize: 10)));

  // ── expanded menu (image 2) ──
  Widget _tile(NavEntry e, {bool child = false}) {
    final selected = e.path != null && e.path == _active;
    final color = selected ? _navSelected : _navText;
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
            color: selected ? _navSelectedFill : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: e.path == null ? null : () => widget.onGo(e.path!),
                child: Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: 12, vertical: child ? 8 : 10),
                    child: Row(children: [
                      if (!child) ...[
                        Icon(selected ? e.activeIcon : e.icon,
                            size: 20, color: color),
                        const SizedBox(width: 12)
                      ],
                      Expanded(
                          child: Text(e.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: child ? 13 : 14,
                                  color: color,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal))),
                      if (e.badge > 0) _badge(e.badge),
                    ])))));
  }

  Widget _group(NavEntry g) {
    final open = _open.contains(g.label);
    final anyActive = g.children.any((c) => c.path == _active);
    final color = anyActive ? _navSelected : _navText;
    return Column(children: [
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() {
                    open ? _open.remove(g.label) : _open.add(g.label);
                  }),
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Icon(anyActive ? g.activeIcon : g.icon,
                        size: 20, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(g.label,
                            style: TextStyle(
                                fontSize: 14,
                                color: color,
                                fontWeight: anyActive
                                    ? FontWeight.w600
                                    : FontWeight.normal))),
                    Icon(open ? Icons.expand_less : Icons.expand_more,
                        size: 18, color: _navFaint),
                  ])))),
      AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: open
              ? Padding(
                  padding: const EdgeInsets.only(left: 22),
                  child: Container(
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                          border: Border(left: BorderSide(color: _navLine))),
                      child: Column(children: [
                        for (final c in g.children) _tile(c, child: true)
                      ])))
              : const SizedBox(width: double.infinity)),
    ]);
  }

  Widget _full(BuildContext context) {
    final inDrawer = widget.onToggleCollapse == null;
    return Container(
        width: inDrawer ? double.infinity : kSideNavWidth,
        decoration: const BoxDecoration(
          // color: kSideNavColor,
          // border:
          color: kSideNavColor,
          // inDrawer ? null : Border(right: BorderSide(color: _navLine))
        ),
        child: SafeArea(
            child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
              child: Row(children: [
                Expanded(
                    child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: widget.onHeaderTap,
                        child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Row(children: [
                              _logo(36),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    Text(widget.bizName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: _navText,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14)),
                                    Text(widget.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11, color: _navFaint)),
                                  ])),
                            ])))),
                // [kept from before] now the dark arrow on the edge (nav_shell.dart)
                // if (!inDrawer)
                //   IconButton(
                //       icon: const Icon(Icons.chevron_left),
                //       tooltip: 'Collapse',
                //       onPressed: widget.onToggleCollapse),
              ])),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => showPageSearch(
                      context, widget.searchEntries, widget.onGo),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                          color: _darkBar
                              ? Colors.white.withValues(alpha: 0.14)
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        Icon(Icons.search, size: 18, color: _navFaint),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text('Search pages',
                                style:
                                    TextStyle(color: _navFaint, fontSize: 13))),
                        if (!inDrawer)
                          Text('',
                              style: TextStyle(color: _navFaint, fontSize: 10)),
                      ])))),
          Expanded(
              child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                for (final s in _sections.entries) ...[
                  Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                      child: Text(s.key,
                          style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1,
                              color: _navFaint,
                              fontWeight: FontWeight.w600))),
                  for (final e in s.value)
                    e.children.isEmpty ? _tile(e) : _group(e),
                ],
              ])),
          // Divider(height: 1, color: _navLine),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(children: [
                CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.grey.shade300,
                    child: Text(_initial(widget.userName),
                        style: const TextStyle(color: Colors.black87))),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(widget.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: _navText,
                              fontWeight: FontWeight.w600,
                              fontSize: 13)),
                      Text(widget.userSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: _navFaint)),
                    ])),
                _userMenu(Icon(Icons.unfold_more, size: 18, color: _navText)),
              ])),
        ])));
  }

  Widget _userMenu(Widget child) => PopupMenuButton<String>(
      onSelected: (v) =>
          v == 'profile' ? widget.onProfile() : widget.onLogout(),
      itemBuilder: (_) => const [
            PopupMenuItem(value: 'profile', child: Text('My profile')),
            PopupMenuItem(value: 'logout', child: Text('Sign out'))
          ],
      child: child);

  // ── collapsed rail (image 1) ──
  Widget _railIcon(NavEntry e) {
    final leaves = e.children.isEmpty ? [e] : e.children;
    final selected = leaves.any((l) => l.path != null && l.path == _active);
    final target = firstPath(e);
    return Tooltip(
        message: e.label,
        child: Center(
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Material(
                    color: selected ? _navSelectedFill : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap:
                            target == null ? null : () => widget.onGo(target),
                        child: SizedBox(
                            width: 44,
                            height: 44,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              Icon(selected ? e.activeIcon : e.icon,
                                  size: 22,
                                  color: selected ? _navSelected : _navText),
                              if (e.badge > 0)
                                Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                            color: Colors.red,
                                            shape: BoxShape.circle))),
                            ])))))));
  }

  Widget _rail(BuildContext context) {
    final secs = _sections.values.toList();
    return Container(
        width: kSideNavRailWidth,
        decoration: const BoxDecoration(
          // color: kSideNavColor,
          color: kSideNavColor,
          // border: Border(right: BorderSide(color: _navLine))
        ),
        child: SafeArea(
            child: Column(children: [
          const SizedBox(height: 12),
          InkWell(onTap: widget.onHeaderTap, child: _logo(40)),
          // [kept from before] now the dark arrow on the edge (nav_shell.dart)
          // IconButton(
          //     icon: const Icon(Icons.chevron_right),
          //     tooltip: 'Expand',
          //     onPressed: widget.onToggleCollapse),
          const SizedBox(height: 8),
          IconButton(
              icon: Icon(Icons.search, color: _navText),
              tooltip: 'Search pages',
              onPressed: () =>
                  showPageSearch(context, widget.searchEntries, widget.onGo)),
          Expanded(
              child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: [
                for (var i = 0; i < secs.length; i++) ...[
                  if (i > 0)
                    Divider(
                        indent: 20, endIndent: 20, height: 20, color: _navLine),
                  for (final e in secs[i]) _railIcon(e),
                ],
              ])),
          Divider(height: 1, color: _navLine),
          Padding(
              padding: const EdgeInsets.all(12),
              child: _userMenu(CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.grey.shade300,
                  child: Text(_initial(widget.userName),
                      style: const TextStyle(color: Colors.black87))))),
        ])));
  }

  @override
  Widget build(BuildContext context) =>
      widget.collapsed ? _rail(context) : _full(context);
}

// import 'package:flutter/material.dart';
// import 'package:tradeflow/core/theme/app_colors.dart';
// import 'nav_shell.dart' show kNewNavBarColor;

// class NavEntry {
//   final String label, screenKey, section;
//   final IconData icon, activeIcon;
//   final String? path; // null = a group header with no page of its own
//   final List<NavEntry> children;
//   final int badge; // 0 = none
//   final bool restaurantOnly; // hotels / restaurants only
//   final bool ownerAdminOnly; // search pages inside Settings
//   final String? reportKey; // report group that needs its own switch (R-40)
//   const NavEntry({
//     required this.label,
//     required this.icon,
//     IconData? activeIcon,
//     this.path,
//     required this.screenKey,
//     this.children = const [],
//     this.section = 'MAIN',
//     this.badge = 0,
//     this.restaurantOnly = false,
//     this.ownerAdminOnly = false,
//     this.reportKey,
//   }) : activeIcon = activeIcon ?? icon;

//   // NavEntry withChildren(List<NavEntry> c) => NavEntry( ... ) // [kept from before]
//   NavEntry withChildren(List<NavEntry> c) => _copy(children: c);
//   NavEntry withSection(String s) => _copy(section: s);

//   NavEntry _copy({List<NavEntry>? children, String? section}) => NavEntry(
//       label: label,
//       icon: icon,
//       activeIcon: activeIcon,
//       path: path,
//       screenKey: screenKey,
//       children: children ?? this.children,
//       section: section ?? this.section,
//       badge: badge,
//       restaurantOnly: restaurantOnly,
//       ownerAdminOnly: ownerAdminOnly,
//       reportKey: reportKey);
// }

// List<NavEntry> navLeaves(List<NavEntry> entries) => [
//       for (final e in entries)
//         if (e.children.isEmpty)
//           ...(e.path == null ? const <NavEntry>[] : [e])
//         else
//           ...e.children.where((c) => c.path != null),
//     ];

// // The most specific page that matches the current location
// String? activeLeafPath(List<NavEntry> entries, String location) {
//   String? best;
//   for (final l in navLeaves(entries)) {
//     final p = l.path!;
//     if ((location == p || location.startsWith('$p/')) &&
//         (best == null || p.length > best.length)) best = p;
//   }
//   return best;
// }

// List<NavEntry> filterNav(
//     List<NavEntry> all, bool Function(String key) canView) {
//   final out = <NavEntry>[];
//   for (final e in all) {
//     if (e.children.isEmpty) {
//       if (canView(e.screenKey)) out.add(e);
//     } else {
//       final kids = e.children.where((c) => canView(c.screenKey)).toList();
//       if (kids.isNotEmpty) out.add(e.withChildren(kids));
//     }
//   }
//   return out;
// }

// String? firstPath(NavEntry e) =>
//     e.path ?? e.children.map((c) => c.path).whereType<String>().firstOrNull;

// Future<void> showPageSearch(BuildContext context, List<NavEntry> entries,
//     void Function(String) onGo) async {
//   final all = navLeaves(entries);
//   final picked = await showDialog<String>(
//       context: context,
//       builder: (ctx) {
//         var q = '';
//         return StatefulBuilder(builder: (ctx, setState) {
//           final hits = all
//               .where((e) => e.label.toLowerCase().contains(q.toLowerCase()))
//               .toList();
//           return AlertDialog(
//               title: TextField(
//                   autofocus: true,
//                   decoration: const InputDecoration(
//                       hintText: 'Search pages', prefixIcon: Icon(Icons.search)),
//                   onChanged: (v) => setState(() => q = v),
//                   onSubmitted: (_) {
//                     if (hits.isNotEmpty) Navigator.pop(ctx, hits.first.path);
//                   }),
//               content: SizedBox(
//                   width: 360,
//                   height: 280,
//                   child: ListView(children: [
//                     for (final e in hits)
//                       ListTile(
//                           leading: Icon(e.icon),
//                           title: Text(e.label),
//                           onTap: () => Navigator.pop(ctx, e.path)),
//                   ])));
//         });
//       });
//   if (picked != null) onGo(picked);
// }

// // Menu widths: open, and icons only
// // const kSideNavWidth = 264.0;
// // const kSideNavRailWidth = 72.0;

// final Color kSideNavColor = kNewNavBarColor;

// /// The small arrow that opens and closes the side bar (was 0xFF45484D)
// const Color kNavArrowColor = Color(0xFFFFFFFF);

// // The colours below follow from the side bar colour, so text and icons stay
// // readable on a dark and on a light side bar.
// final bool _darkBar =
//     ThemeData.estimateBrightnessForColor(kSideNavColor) == Brightness.dark;
// final Color _navText = _darkBar ? Colors.white : Colors.black87;
// final Color _navFaint = _darkBar ? Colors.white70 : Colors.grey.shade600;
// final Color _navLine = _darkBar ? Colors.white24 : Colors.grey.shade300;
// final Color _navSelected = _darkBar ? Colors.white : AppColors.primary;
// final Color _navSelectedFill = _darkBar
//     ? Colors.white.withValues(alpha: 0.18)
//     : AppColors.primary.withValues(alpha: 0.12);

// /// Arrow icon: dark on a light arrow, white on a dark one
// final Color kNavArrowIconColor =
//     ThemeData.estimateBrightnessForColor(kNavArrowColor) == Brightness.dark
//         ? Colors.white
//         : Colors.black87;

// // Menu widths: open, and icons only
// const kSideNavWidth = 264.0;
// const kSideNavRailWidth = 72.0;

// String _initial(String s) => s.trim().isEmpty ? '?' : s.trim()[0].toUpperCase();

// class SideNav extends StatefulWidget {
//   final List<NavEntry> entries;
//   final List<NavEntry> searchEntries; // tabs + other pages
//   final String location, bizName, subtitle, userName, userSubtitle;
//   final String? bizLogoUrl;
//   final bool collapsed;
//   final VoidCallback? onToggleCollapse; // null inside the mobile drawer
//   final void Function(String path) onGo;
//   final VoidCallback onHeaderTap, onProfile, onLogout;
//   const SideNav(
//       {super.key,
//       required this.entries,
//       required this.searchEntries,
//       required this.location,
//       required this.collapsed,
//       required this.onToggleCollapse,
//       required this.onGo,
//       required this.bizName,
//       required this.bizLogoUrl,
//       required this.subtitle,
//       required this.userName,
//       required this.userSubtitle,
//       required this.onHeaderTap,
//       required this.onProfile,
//       required this.onLogout});
//   @override
//   State<SideNav> createState() => _SideNavState();
// }

// class _SideNavState extends State<SideNav> {
//   final Set<String> _open = {};
//   String? get _active => activeLeafPath(widget.entries, widget.location);

//   @override
//   void initState() {
//     super.initState();
//     _openActiveGroup();
//   }

//   @override
//   void didUpdateWidget(SideNav old) {
//     super.didUpdateWidget(old);
//     if (old.location != widget.location) _openActiveGroup();
//   }

//   void _openActiveGroup() {
//     for (final e in widget.entries) {
//       if (e.children.any((c) => c.path == _active)) _open.add(e.label);
//     }
//   }

//   Map<String, List<NavEntry>> get _sections {
//     final m = <String, List<NavEntry>>{};
//     for (final e in widget.entries) {
//       m.putIfAbsent(e.section, () => []).add(e);
//     }
//     return m;
//   }

//   Widget _logo(double size) => CircleAvatar(
//       radius: size / 2,
//       backgroundColor: AppColors.primary,
//       backgroundImage:
//           widget.bizLogoUrl == null ? null : NetworkImage(widget.bizLogoUrl!),
//       onBackgroundImageError: widget.bizLogoUrl == null ? null : (_, __) {},
//       child: widget.bizLogoUrl == null
//           ? Text(_initial(widget.bizName),
//               style: const TextStyle(
//                   color: Colors.white, fontWeight: FontWeight.bold))
//           : null);

//   Widget _badge(int n) => Container(
//       padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
//       decoration: BoxDecoration(
//           color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
//       child: Text('$n',
//           style: const TextStyle(color: Colors.white, fontSize: 10)));

//   // ── expanded menu (image 2) ──
//   Widget _tile(NavEntry e, {bool child = false}) {
//     final selected = e.path != null && e.path == _active;
//     // final color = selected ? AppColors.primary : Colors.black87;
//     final color = selected ? _navSelected : _navText;
//     return Padding(
//         padding: const EdgeInsets.symmetric(vertical: 2),
//         child: Material(
//             color: selected
//                 ? _navSelectedFill //AppColors.primary.withValues(alpha: 0.10)
//                 : Colors.transparent,
//             borderRadius: BorderRadius.circular(10),
//             child: InkWell(
//                 borderRadius: BorderRadius.circular(10),
//                 onTap: e.path == null ? null : () => widget.onGo(e.path!),
//                 child: Padding(
//                     padding: EdgeInsets.symmetric(
//                         horizontal: 12, vertical: child ? 8 : 10),
//                     child: Row(children: [
//                       if (!child) ...[
//                         Icon(selected ? e.activeIcon : e.icon,
//                             size: 20, color: color),
//                         const SizedBox(width: 12)
//                       ],
//                       Expanded(
//                           child: Text(e.label,
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                               style: TextStyle(
//                                   fontSize: child ? 13 : 14,
//                                   color: color,
//                                   fontWeight: selected
//                                       ? FontWeight.w600
//                                       : FontWeight.normal))),
//                       if (e.badge > 0) _badge(e.badge),
//                     ])))));
//   }

//   Widget _group(NavEntry g) {
//     final open = _open.contains(g.label);
//     final anyActive = g.children.any((c) => c.path == _active);
//     final color = anyActive ? AppColors.primary : Colors.black87;
//     return Column(children: [
//       Padding(
//           padding: const EdgeInsets.symmetric(vertical: 2),
//           child: InkWell(
//               borderRadius: BorderRadius.circular(10),
//               onTap: () => setState(() {
//                     open ? _open.remove(g.label) : _open.add(g.label);
//                   }),
//               child: Padding(
//                   padding:
//                       const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//                   child: Row(children: [
//                     Icon(anyActive ? g.activeIcon : g.icon,
//                         size: 20, color: color),
//                     const SizedBox(width: 12),
//                     Expanded(
//                         child: Text(g.label,
//                             style: TextStyle(
//                                 fontSize: 14,
//                                 color: color,
//                                 fontWeight: anyActive
//                                     ? FontWeight.w600
//                                     : FontWeight.normal))),
//                     Icon(open ? Icons.expand_less : Icons.expand_more,
//                         size: 18, color: _navFaint),
//                   ])))),
//       AnimatedSize(
//           duration: const Duration(milliseconds: 180),
//           alignment: Alignment.topCenter,
//           child: open
//               ? Padding(
//                   padding: const EdgeInsets.only(left: 22),
//                   child: Container(
//                       padding: const EdgeInsets.only(left: 8),
//                       decoration: BoxDecoration(
//                           border: Border(left: BorderSide(color: _navLine))),
//                       child: Column(children: [
//                         for (final c in g.children) _tile(c, child: true)
//                       ])))
//               : const SizedBox(width: double.infinity)),
//     ]);
//   }

//   Widget _full(BuildContext context) {
//     final inDrawer = widget.onToggleCollapse == null;
//     return Container(
//         width: inDrawer ? double.infinity : kSideNavWidth,
//         decoration: BoxDecoration(
//             color: Theme.of(context).colorScheme.surface,
//             border:
//                 inDrawer ? null : Border(right: BorderSide(color: _navLine))),
//         child: SafeArea(
//             child: Column(children: [
//           Padding(
//               padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
//               child: Row(children: [
//                 Expanded(
//                     child: InkWell(
//                         borderRadius: BorderRadius.circular(10),
//                         onTap: widget.onHeaderTap,
//                         child: Padding(
//                             padding: const EdgeInsets.all(4),
//                             child: Row(children: [
//                               _logo(36),
//                               const SizedBox(width: 10),
//                               Expanded(
//                                   child: Column(
//                                       crossAxisAlignment:
//                                           CrossAxisAlignment.start,
//                                       mainAxisSize: MainAxisSize.min,
//                                       children: [
//                                     Text(widget.bizName,
//                                         maxLines: 1,
//                                         overflow: TextOverflow.ellipsis,
//                                         style: const TextStyle(
//                                             fontWeight: FontWeight.bold,
//                                             fontSize: 14)),
//                                     Text(widget.subtitle,
//                                         maxLines: 1,
//                                         overflow: TextOverflow.ellipsis,
//                                         style: TextStyle(
//                                             fontSize: 11, color: _navFaint)),
//                                   ])),
//                             ])))),
//                 // [kept from before] now the dark arrow on the edge (nav_shell.dart)
//                 // if (!inDrawer)
//                 //   IconButton(
//                 //       icon: const Icon(Icons.chevron_left),
//                 //       tooltip: 'Collapse',
//                 //       onPressed: widget.onToggleCollapse),
//               ])),
//           Padding(
//               padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
//               child: InkWell(
//                   borderRadius: BorderRadius.circular(10),
//                   onTap: () => showPageSearch(
//                       context, widget.searchEntries, widget.onGo),
//                   child: Container(
//                       padding: const EdgeInsets.symmetric(
//                           horizontal: 12, vertical: 10),
//                       decoration: BoxDecoration(
//                           color: Colors.grey.shade100,
//                           borderRadius: BorderRadius.circular(10)),
//                       child: Row(children: [
//                         const Icon(Icons.search, size: 18, color: Colors.grey),
//                         const SizedBox(width: 8),
//                         Expanded(
//                             child: Text('Search pages',
//                                 style:
//                                     TextStyle(color: _navFaint, fontSize: 13))),
//                         if (!inDrawer)
//                           Text('',
//                               style: TextStyle(color: _navFaint, fontSize: 10)),
//                       ])))),
//           Expanded(
//               child: ListView(
//                   padding: const EdgeInsets.symmetric(horizontal: 12),
//                   children: [
//                 for (final s in _sections.entries) ...[
//                   Padding(
//                       padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
//                       child: Text(s.key,
//                           style: TextStyle(
//                               fontSize: 11,
//                               letterSpacing: 1,
//                               color: _navFaint,
//                               fontWeight: FontWeight.w600))),
//                   for (final e in s.value)
//                     e.children.isEmpty ? _tile(e) : _group(e),
//                 ],
//               ])),
//           Divider(height: 1, color: _navLine),
//           Padding(
//               padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
//               child: Row(children: [
//                 CircleAvatar(
//                     radius: 16,
//                     backgroundColor: Colors.grey.shade300,
//                     child: Text(_initial(widget.userName))),
//                 const SizedBox(width: 10),
//                 Expanded(
//                     child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                       Text(widget.userName,
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           style: const TextStyle(
//                               fontWeight: FontWeight.w600, fontSize: 13)),
//                       Text(widget.userSubtitle,
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           style: TextStyle(fontSize: 11, color: _navFaint)),
//                     ])),
//                 _userMenu(const Icon(Icons.unfold_more, size: 18)),
//               ])),
//         ])));
//   }

//   Widget _userMenu(Widget child) => PopupMenuButton<String>(
//       onSelected: (v) =>
//           v == 'profile' ? widget.onProfile() : widget.onLogout(),
//       itemBuilder: (_) => const [
//             PopupMenuItem(value: 'profile', child: Text('My profile')),
//             PopupMenuItem(value: 'logout', child: Text('Sign out'))
//           ],
//       child: child);

//   // ── collapsed rail (image 1) ──
//   Widget _railIcon(NavEntry e) {
//     final leaves = e.children.isEmpty ? [e] : e.children;
//     final selected = leaves.any((l) => l.path != null && l.path == _active);
//     final target = firstPath(e);
//     return Tooltip(
//         message: e.label,
//         child: Center(
//             child: Padding(
//                 padding: const EdgeInsets.symmetric(vertical: 3),
//                 child: Material(
//                     color: selected
//                         ? _navSelectedFill // AppColors.primary.withValues(alpha: 0.12)
//                         : Colors.transparent,
//                     borderRadius: BorderRadius.circular(14),
//                     child: InkWell(
//                         borderRadius: BorderRadius.circular(14),
//                         onTap:
//                             target == null ? null : () => widget.onGo(target),
//                         child: SizedBox(
//                             width: 44,
//                             height: 44,
//                             child:
//                                 Stack(alignment: Alignment.center, children: [
//                               Icon(selected ? e.activeIcon : e.icon,
//                                   size: 22,
//                                   color: selected
//                                       ? AppColors.primary
//                                       : Colors.black87),
//                               if (e.badge > 0)
//                                 Positioned(
//                                     top: 8,
//                                     right: 8,
//                                     child: Container(
//                                         width: 8,
//                                         height: 8,
//                                         decoration: const BoxDecoration(
//                                             color: Colors.red,
//                                             shape: BoxShape.circle))),
//                             ])))))));
//   }

//   Widget _rail(BuildContext context) {
//     final secs = _sections.values.toList();
//     return Container(
//         width: kSideNavRailWidth,
//         decoration: BoxDecoration(
//             color: AppColors.primaryDark,
//             border: Border(right: BorderSide(color: _navLine))),
//         child: SafeArea(
//             child: Column(children: [
//           const SizedBox(height: 12),
//           InkWell(onTap: widget.onHeaderTap, child: _logo(40)),
//           // [kept from before] now the dark arrow on the edge (nav_shell.dart)
//           // IconButton(
//           //     icon: const Icon(Icons.chevron_right),
//           //     tooltip: 'Expand',
//           //     onPressed: widget.onToggleCollapse),
//           const SizedBox(height: 8),
//           IconButton(
//               icon: const Icon(Icons.search),
//               tooltip: 'Search pages',
//               onPressed: () =>
//                   showPageSearch(context, widget.searchEntries, widget.onGo)),
//           Expanded(
//               child: ListView(
//                   padding: const EdgeInsets.symmetric(vertical: 4),
//                   children: [
//                 for (var i = 0; i < secs.length; i++) ...[
//                   if (i > 0)
//                     Divider(
//                         indent: 20, endIndent: 20, height: 20, color: _navLine),
//                   for (final e in secs[i]) _railIcon(e),
//                 ],
//               ])),
//           Divider(height: 1, color: _navLine),
//           Padding(
//               padding: const EdgeInsets.all(12),
//               child: _userMenu(CircleAvatar(
//                   radius: 18,
//                   backgroundColor: kSideNavColor, // Colors.grey.shade300,
//                   child: Text(_initial(widget.userName))))),
//         ])));
//   }

//   @override
//   Widget build(BuildContext context) =>
//       widget.collapsed ? _rail(context) : _full(context);
// }
