import 'package:flutter/widgets.dart';

import 'sync_controller.dart';

/// Даёт экранам синхронизацию; в тестах её нет (`null`).
class SyncScope extends InheritedNotifier<SyncController> {
  const SyncScope({super.key, required SyncController? controller, required super.child})
    : super(notifier: controller);

  static SyncController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SyncScope>()?.notifier;
}
