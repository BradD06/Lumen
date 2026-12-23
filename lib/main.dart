import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'app.dart';
import 'library/library_scope.dart';
import 'narration/narration_scope.dart';
import 'screens/about_group.dart';
import 'sync/open_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final library = await openLibrary();
  final narration = await openNarration();
  final sync = await openSync(library, narration);
  // Окно открывается сразу; звук, экран блокировки, сервер и синхронизация — после.
  runApp(LumenApp(store: library, narration: narration, sync: sync));
  if (sync != null) {
    // Почта входа через Google — серверу голоса: его панель показывает людей по почте.
    void tellServer() {
      final user = sync.user;
      final email = user?.email;
      VoiceServer.account = email == null ? null : (email: email, name: user?.name ?? '');
    }

    sync.addListener(tellServer);
    tellServer();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(sync.start()));
  }
  if (narration.startupError == null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(startNarration(narration, library));
    });
  }
}
