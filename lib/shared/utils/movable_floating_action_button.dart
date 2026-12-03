import 'package:flutter/material.dart';

class DraggableFab extends StatefulWidget {
  final VoidCallback? onPressed;
  final String? label;
  final Widget? child;
  final IconData? icon;
  final double initialLeft;
  final double initialTop;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const DraggableFab({
    super.key,
    required this.onPressed,
    this.label,
    this.child,
    this.icon,
    this.initialLeft = 24,
    this.initialTop = 500,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  State<DraggableFab> createState() => _DraggableFabState();
}

class _DraggableFabState extends State<DraggableFab> {
  late double _left;
  late double _top;

  @override
  void initState() {
    super.initState();
    _left = widget.initialLeft;
    _top = widget.initialTop;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);

    // Keep the button inside visible screen bounds
    final maxLeft = (size.width - 140).clamp(0.0, double.infinity);
    final minTop = padding.top + kToolbarHeight + 8;
    final maxTop =
        (size.height - padding.bottom - 80).clamp(minTop, double.infinity);

    final clampedLeft = _left.clamp(8.0, maxLeft);
    final clampedTop = _top.clamp(minTop, maxTop);

    return Positioned(
      left: clampedLeft,
      top: clampedTop,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _left += details.delta.dx;
            _top += details.delta.dy;
          });
        },
        child: widget.child ??
            (widget.label != null
                ? FloatingActionButton.extended(
                    onPressed: widget.onPressed,
                    backgroundColor: widget.backgroundColor,
                    foregroundColor: widget.foregroundColor,
                    icon: widget.icon != null ? Icon(widget.icon) : null,
                    label: Text(widget.label!),
                  )
                : FloatingActionButton(
                    onPressed: widget.onPressed,
                    backgroundColor: widget.backgroundColor,
                    foregroundColor: widget.foregroundColor,
                    child: widget.icon != null
                        ? Icon(widget.icon)
                        : const Icon(Icons.add),
                  )),
      ),
    );
  }
}
