import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'library/library_scope.dart';
import 'narration/narration_scope.dart';
import 'sync/open_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = await openLibrary();
  final narration = await openNarration();
  final sync = await openSync(library, narration);
  // Окно открывается сразу; звук, экран блокировки, сервер и синхронизация — после.
  runApp(LumenApp(store: library, narration: narration, sync: sync));
  if (sync != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(sync.start()));
  }
  if (narration.startupError == null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(startNarration(narration, library));
    });
  }
}
