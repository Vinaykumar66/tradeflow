import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Remembers where the FAB is, shared by ALL screens.
/// Stored as fractions (0..1) of the free space, not pixels,
/// so it stays on screen when the window is resized (desktop/web)
/// or the keyboard opens.
///   dx: 0 = left edge,  1 = right edge
///   dy: 0 = top edge,   1 = bottom edge
class FabPositionNotifier extends Notifier<Offset> {
  @override
  Offset build() {
    // Start at bottom-right, same place as a normal FAB.
    return const Offset(1, 1);
  }

  void moveTo(Offset fraction) {
    state = Offset(
      fraction.dx.clamp(0.0, 1.0),
      fraction.dy.clamp(0.0, 1.0),
    );
  }
}

final fabPositionProvider =
    NotifierProvider<FabPositionNotifier, Offset>(FabPositionNotifier.new);

/// Wrap a screen's body with this and pass the FAB in [fab].
/// Remove the Scaffold's `floatingActionButton:` on that screen.
class DraggableFabArea extends ConsumerStatefulWidget {
  const DraggableFabArea({
    super.key,
    required this.child,
    required this.fab,
    this.margin = 16,
    this.snapToSide = true,
  });

  /// The screen's normal body.
  final Widget child;

  /// The existing FAB widget (keep its PermissionGuard around it).
  /// If null, only [child] is shown.
  final Widget? fab;

  /// Gap between the FAB and the edges.
  final double margin;

  /// After dragging, slide to the nearest left/right edge.
  final bool snapToSide;

  @override
  ConsumerState<DraggableFabArea> createState() => _DraggableFabAreaState();
}

class _DraggableFabAreaState extends ConsumerState<DraggableFabArea> {
  // Used to measure the FAB (normal = 56x56, extended FABs are wider).
  final GlobalKey _fabKey = GlobalKey();
  Size _fabSize = const Size(56, 56);

  // While dragging, follow the finger with no animation.
  bool _isDragging = false;

  void _measureFab() {
    if (!mounted) return;
    final Size? measured = _fabKey.currentContext?.size;
    if (measured != null && measured != _fabSize) {
      setState(() => _fabSize = measured);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget? fab = widget.fab;
    if (fab == null) return widget.child;

    // Measure the FAB after this frame is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureFab());

    final Offset fraction = ref.watch(fabPositionProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Space the FAB can move in (screen area minus FAB size and margins).
        final double freeWidth = math.max(
            0.0, constraints.maxWidth - _fabSize.width - widget.margin * 2);
        final double freeHeight = math.max(
            0.0, constraints.maxHeight - _fabSize.height - widget.margin * 2);

        final double left = widget.margin + fraction.dx * freeWidth;
        final double top = widget.margin + fraction.dy * freeHeight;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. The normal screen content.
            widget.child,

            // 2. The FAB on top, at the remembered position.
            AnimatedPositioned(
              duration: _isDragging
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              left: left,
              top: top,
              child: GestureDetector(
                onPanStart: (_) => setState(() => _isDragging = true),
                onPanUpdate: (details) {
                  // Turn the finger movement (pixels) into fractions.
                  final double moveX =
                      freeWidth == 0 ? 0 : details.delta.dx / freeWidth;
                  final double moveY =
                      freeHeight == 0 ? 0 : details.delta.dy / freeHeight;
                  final Offset current = ref.read(fabPositionProvider);
                  ref
                      .read(fabPositionProvider.notifier)
                      .moveTo(current + Offset(moveX, moveY));
                },
                onPanEnd: (_) {
                  setState(() => _isDragging = false);
                  if (widget.snapToSide) {
                    final Offset current = ref.read(fabPositionProvider);
                    final double nearestSide = current.dx < 0.5 ? 0 : 1;
                    ref
                        .read(fabPositionProvider.notifier)
                        .moveTo(Offset(nearestSide, current.dy));
                  }
                },
                child: KeyedSubtree(key: _fabKey, child: fab),
              ),
            ),
          ],
        );
      },
    );
  }
}
