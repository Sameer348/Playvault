import 'package:flutter/widgets.dart';

import '../core/game_registry.dart';
import '../core/local_store.dart';

/// Gives every screen access to the store and registry without globals.
class AppScope extends InheritedNotifier<LocalStore> {
  const AppScope({
    super.key,
    required LocalStore store,
    required this.registry,
    required super.child,
  }) : super(notifier: store);

  final GameRegistry registry;

  static AppScope _of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()!;

  static LocalStore storeOf(BuildContext c) => _of(c).notifier!;
  static GameRegistry registryOf(BuildContext c) => _of(c).registry;
}
