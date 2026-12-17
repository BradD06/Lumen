/// Ключи входа для синхронизации. Это не секреты: Google и Apple сами считают
/// их открытыми данными приложения (защищает подпись приложения, PKCE и вход пользователя).
///
/// Client ID проекта Google Cloud `Lumen` вписаны по умолчанию (Брэд, 17.12.2026), сборочный
/// файл может их заменить. Пока строка пустая, вход этим способом показан как «ещё не настроен».
/// Как получить значения — docs/SYNC.md.
abstract final class SyncConfig {
  /// Google Cloud → «Credentials» → клиент «Desktop app» (Mac и Windows).
  static const googleDesktopClientId = String.fromEnvironment(
    'LUMEN_GOOGLE_DESKTOP_ID',
    defaultValue: '258567665005-nsfubiknqd752d1c9cj8e004b6jilsnk.apps.googleusercontent.com',
  );

  /// «Client secret» того же клиента «Desktop app». Google: у программ на устройстве
  /// он секретом не считается. В репозиторий его не кладём, чтобы GitHub не ругался:
  /// он приходит при сборке (`--dart-define-from-file=google_sync.json`, docs/SYNC.md).
  static const googleDesktopSecret = String.fromEnvironment('LUMEN_GOOGLE_DESKTOP_SECRET');

  /// Клиент «iOS» (для iPhone и iPad). Его «перевёрнутый» вид ещё нужен в ios/Runner/Info.plist.
  static const googleIosClientId = String.fromEnvironment(
    'LUMEN_GOOGLE_IOS_ID',
    defaultValue: '258567665005-h4o0ea9ndggkupsadgln7nod1if8jcap.apps.googleusercontent.com',
  );

  /// Клиент «Web application»: Android входит через него (`serverClientId`).
  /// Для Android ещё нужен клиент «Android» с отпечатком SHA-1, в приложение он не вписывается.
  static const googleWebClientId = String.fromEnvironment(
    'LUMEN_GOOGLE_WEB_ID',
    defaultValue: '258567665005-4k8o3mg560rqbaiefmrvdn53socg1oo8.apps.googleusercontent.com',
  );

  /// Вход с Apple ID и iCloud: включится, когда будет платный аккаунт разработчика Apple
  /// (Брэд, 14.12.2026). Что сделать для включения — docs/SYNC.md, раздел «Apple».
  static const appleEnabled = false;
}
