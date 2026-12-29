// New design, wide screens: side menu on the left, page on the right, and
// the round arrow in the middle of the line between them.
//  • tap the arrow, or drag it right / left: opens / collapses the menu
//  • tap the page while the menu is open: the menu collapses

import 'package:flutter/material.dart';

import 'side_nav.dart' show kSideNavRailWidth, kSideNavWidth;

class SideMenuLayout extends StatefulWidget {
  final bool collapsed;
  final VoidCallback onToggle; // opens or collapses the menu
  final Widget menu, page, arrow;
  const SideMenuLayout({
    super.key,
    required this.collapsed,
    required this.onToggle,
    required this.menu,
    required this.page,
    required this.arrow,
  });

  @override
  State<SideMenuLayout> createState() => _SideMenuLayoutState();
}

class _SideMenuLayoutState extends State<SideMenuLayout> {
  static const _arrowArea = 80.0; // the arrow is centred in this width
  static const _dragToToggle = 40.0; // drag at least this far
  static const _tapTolerance = 18.0; // moved further = scroll, not a tap

  double _drag = 0; // how far the arrow is dragged right now
  Offset? _touchDown;

  void _onDrag(DragUpdateDetails d) {
    const most = kSideNavWidth - kSideNavRailWidth;
    setState(() {
      // collapsed: only to the right, open: only to the left
      _drag = widget.collapsed
          ? (_drag + d.delta.dx).clamp(0.0, most)
          : (_drag + d.delta.dx).clamp(-most, 0.0);
    });
  }

  void _onDragEnd() {
    final farEnough = _drag.abs() >= _dragToToggle;
    setState(() => _drag = 0);
    if (farEnough) widget.onToggle();
  }

  // The tap still does its normal work on the page (button, field, …)
  void _onPageTouchUp(PointerUpEvent e) {
    final down = _touchDown;
    _touchDown = null;
    if (widget.collapsed || down == null) return;
    if ((e.position - down).distance <= _tapTolerance) widget.onToggle();
  }

  @override
  Widget build(BuildContext context) {
    final edge = widget.collapsed ? kSideNavRailWidth : kSideNavWidth;
    return Stack(fit: StackFit.expand, children: [
      Row(children: [
        widget.menu,
        Expanded(
          child: Listener(
            onPointerDown: (e) => _touchDown = e.position,
            onPointerUp: _onPageTouchUp,
            onPointerCancel: (_) => _touchDown = null,
            child: widget.page,
          ),
        ),
      ]),
      Positioned(
        left: edge + _drag - _arrowArea / 2,
        width: _arrowArea,
        top: 0,
        bottom: 0,
        child: Center(
          child: GestureDetector(
            onHorizontalDragUpdate: _onDrag,
            onHorizontalDragEnd: (_) => _onDragEnd(),
            onHorizontalDragCancel: () => setState(() => _drag = 0),
            child: widget.arrow,
          ),
        ),
      ),
    ]);
  }
}
