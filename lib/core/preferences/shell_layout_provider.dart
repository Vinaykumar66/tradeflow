import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ShellLayoutMode { auto, sidebar, bottomTabs }

class ShellLayoutNotifier extends Notifier<ShellLayoutMode> {
  static const _key = 'shell_layout_mode';
  @override
  ShellLayoutMode build() {
    _load();
    return ShellLayoutMode.auto;
  }

  Future<void> _load() async {
    final v = (await SharedPreferences.getInstance()).getString(_key);
    state = ShellLayoutMode.values
        .firstWhere((m) => m.name == v, orElse: () => ShellLayoutMode.auto);
  }

  Future<void> set(ShellLayoutMode m) async {
    state = m;
    await (await SharedPreferences.getInstance()).setString(_key, m.name);
  }
}

final shellLayoutProvider =
    NotifierProvider<ShellLayoutNotifier, ShellLayoutMode>(
        ShellLayoutNotifier.new);

class NavCollapsedNotifier extends Notifier<bool> {
  static const _key = 'nav_collapsed';
  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    state = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  }

  Future<void> toggle() async {
    state = !state;
    await (await SharedPreferences.getInstance()).setBool(_key, state);
  }
}

final navCollapsedProvider =
    NotifierProvider<NavCollapsedNotifier, bool>(NavCollapsedNotifier.new);

/// Navigation design: true = new menu, false = classic look.
/// Chosen in Profile → Display (was kUseNewNav in app_shell.dart).
class NewNavNotifier extends Notifier<bool> {
  static const _key = 'use_new_nav';
  @override
  bool build() {
    _load();
    // return true;
    return false;
  }

  Future<void> _load() async {
    // state = (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    state = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  }

  Future<void> set(bool useNew) async {
    state = useNew;
    await (await SharedPreferences.getInstance()).setBool(_key, useNew);
  }
}

final useNewNavProvider =
    NotifierProvider<NewNavNotifier, bool>(NewNavNotifier.new);

/// The user's own tab order (tab paths), saved on this device.
/// Empty = standard order.
class NavOrderNotifier extends Notifier<List<String>> {
  static const _key = 'nav_tab_order';
  @override
  List<String> build() {
    _load();
    return const [];
  }

  Future<void> _load() async {
    final saved = (await SharedPreferences.getInstance()).getStringList(_key);
    if (saved != null) state = saved;
  }

  Future<void> save(List<String> order) async {
    state = order;
    await (await SharedPreferences.getInstance()).setStringList(_key, order);
  }

  Future<void> reset() async {
    state = const [];
    await (await SharedPreferences.getInstance()).remove(_key);
  }
}

final navOrderProvider =
    NotifierProvider<NavOrderNotifier, List<String>>(NavOrderNotifier.new);

// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:shared_preferences/shared_preferences.dart';

// class NavCollapsedNotifier extends Notifier<bool> {
//   static const _key = 'nav_collapsed';
//   @override
//   bool build() {
//     _load();
//     return false;
//   }

//   Future<void> _load() async {
//     state = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
//   }

//   Future<void> toggle() async {
//     state = !state;
//     await (await SharedPreferences.getInstance()).setBool(_key, state);
//   }
// }

// final navCollapsedProvider =
//     NotifierProvider<NavCollapsedNotifier, bool>(NavCollapsedNotifier.new);
