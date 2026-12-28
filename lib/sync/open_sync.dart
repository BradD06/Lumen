import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../narration/narration_controller.dart';
import '../reading/reader_look.dart';
import 'sync_controller.dart';

/// Синхронизация на устройстве; `null` — не поднялась (тогда приложение работает без неё).
Future<SyncController?> openSync(BookStore store, NarrationController narration) async {
  try {
    final support = await getApplicationSupportDirectory();
    final prefs = narration.prefs;
    return SyncController(
      store: store,
      prefs: prefs,
      folder: support.path,
      cloudVoice: narration.cloudVoice,
      onSettingsChanged: () {
        narration.reloadPrefs();
        ReaderLook.existing(prefs)?.reload();
      },
    );
  } catch (error) {
    debugPrint('Синхронизация не поднялась: $error');
    return null;
  }
}
