import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'library/library_scope.dart';
import 'narration/narration_controller.dart';
import 'narration/narration_scope.dart';
import 'shell/app_shell.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_scope.dart';
import 'theme/graphite.dart';

class LumenApp extends StatelessWidget {
  const LumenApp({super.key, this.store, this.narration, this.sync});

  /// Библиотека книг; `null` — в памяти (тесты).
  final BookStore? store;

  /// Озвучка; `null` — без звука (тесты).
  final NarrationController? narration;

  /// Синхронизация устройств; `null` — без неё (тесты).
  final SyncController? sync;

  @override
  Widget build(BuildContext context) {
    return LibraryScope(
      store: store,
      child: NarrationScope(
        controller: narration,
        child: SyncScope(
          controller: sync,
          child: MaterialApp(
            title: 'Lumen',
            debugShowCheckedModeBanner: false,
            theme: Graphite.theme(),
            home: const AppShell(),
          ),
        ),
      ),
    );
  }
}
