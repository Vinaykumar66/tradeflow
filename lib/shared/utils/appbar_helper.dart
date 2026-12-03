import 'package:flutter/material.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final bool showBackButton;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onBackPressed;

  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBackButton = true,
    this.bottom,
    this.onBackPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xF0FFFFFF),
      iconTheme: const IconThemeData(color: Color(0xFF2F4F4F)),
      title: Text(style: const TextStyle(color: Color(0xFF2F4F4F)), title),
      actions: actions,
      leading: showBackButton
          ? IconButton(
              icon: const Icon(Icons.arrow_back_ios_new,
                  size: 22), // iOS-style arrow
              onPressed: onBackPressed ??
                  () => Navigator.maybePop(context), // Pops safely
            )
          : null,
      automaticallyImplyLeading:
          showBackButton, // Hides/shows back arrow automatically
      bottom: bottom,
      elevation: 0,
      // centerTitle: true,
    );
  }

  // This getter satisfies the PreferredSizeWidget requirement
  @override
  Size get preferredSize => Size.fromHeight(
        kToolbarHeight + (bottom?.preferredSize.height ?? 0.0),
      );
}
