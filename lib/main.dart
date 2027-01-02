import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'account/account_client.dart';
import 'account/account_controller.dart';
import 'account/lumen_service.dart';
import 'account/purchases.dart';
import 'app.dart';
import 'library/library_scope.dart';
import 'narration/narration_scope.dart';
import 'narration/ready_notice.dart';
import 'screens/about_group.dart';
import 'narration/secure_secret_store.dart';
import 'sync/open_sync.dart';
import 'widget/widget_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
  final library = await openLibrary();
  final narration = await openNarration();
  final sync = await openSync(library, narration);
  final account = narration.startupError != null
      ? null
      : AccountController(
          client: AccountClient(LumenService.address),
          secrets: SecureSecretStore(),
          narration: narration,
          purchases: AppStorePurchases(),
          linkGoogle: LumenService.linkGoogle,
          giftKeys: LumenService.giftKeys,
        );
  if (WidgetBridge.supported) WidgetBridge.instance = WidgetBridge();
  // Окно открывается сразу; звук, экран блокировки, сервер и синхронизация — после.
  runApp(LumenApp(store: library, narration: narration, sync: sync, account: account));
  if (sync != null) {
    // Почта входа через Google — своему серверу голоса: его панель показывает людей по почте.
    // Общему серверу Lumen она не уходит (`VoiceServer`, вход слушателя).
    void tellServer() {
      final user = sync.user;
      final email = user?.email;
      VoiceServer.account = email == null ? null : (email: email, name: user?.name ?? '');
      account?.googleChanged(user?.id, sync.idToken);
    }

    sync.addListener(tellServer);
    tellServer();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(sync.start()));
  }
  if (narration.startupError == null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ReadyNotice.ask());
      unawaited(startNarration(narration, library));
      if (account != null) unawaited(account.start());
    });
  }
}
