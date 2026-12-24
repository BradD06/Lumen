import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'account/account_controller.dart';
import 'account/subscription_sheet.dart';
import 'library/library_scope.dart';
import 'narration/narration_controller.dart';
import 'narration/narration_scope.dart';
import 'profile/avatar.dart';
import 'profile/avatar_controller.dart' show PhotoFetcher;
import 'shell/app_shell.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_scope.dart';
import 'theme/app_style.dart';
import 'theme/graphite.dart';

class LumenApp extends StatelessWidget {
  const LumenApp({
    super.key,
    this.store,
    this.narration,
    this.sync,
    this.account,
    this.photoFetcher,
  });

  /// Библиотека книг; `null` — в памяти (тесты).
  final BookStore? store;

  /// Озвучка; `null` — без звука (тесты).
  final NarrationController? narration;

  /// Синхронизация устройств; `null` — без неё (тесты).
  final SyncController? sync;

  /// Аккаунт слушателя: часы, подписка, ключи; `null` — без него (тесты).
  final AccountController? account;

  /// Чем качать фото профиля Google; `null` — из сети.
  final PhotoFetcher? photoFetcher;

  @override
  Widget build(BuildContext context) {
    return LibraryScope(
      store: store,
      child: NarrationScope(
        controller: narration,
        child: SyncScope(
          controller: sync,
          child: AvatarScope(
            fetch: photoFetcher,
            child: AccountScope(
              controller: account,
              child: StyleScope(
                prefs: narration?.prefs,
                builder: (_) => MaterialApp(
                  title: 'Lumen',
                  debugShowCheckedModeBanner: false,
                  theme: Graphite.theme(),
                  // Системные меню и окна («Вставить», «Лицензии») — тоже по-русски.
                  locale: const Locale('ru'),
                  supportedLocales: const [Locale('ru')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  home: const LimitWatcher(child: AppShell()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
