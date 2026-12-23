import 'dart:io' show Platform;

import '../sync/sync_config.dart';

/// Общий сервер Lumen и что разрешено в этой сборке.
abstract final class LumenService {
  /// Посредник для всех слушателей. Ключей в адресе нет: каждый получает свой вход сам.
  static final address = Uri.parse(
    const String.fromEnvironment('LUMEN_SERVICE', defaultValue: 'https://lumen-books.pages.dev'),
  );

  /// Поле подарочного ключа. На iPhone его нет: App Store запрещает снимать ограничения своими
  /// ключами (правило 3.1.1), там коды предложений Apple. Свои сборки мимо магазина включают
  /// его так: `--dart-define=LUMEN_GIFT_KEYS=true`.
  static final giftKeys = !Platform.isIOS || const bool.fromEnvironment('LUMEN_GIFT_KEYS');

  /// Соединять устройства через Google. В App Store вход через Google в аккаунт требует рядом
  /// и «Вход с Apple» (правило 4.8), поэтому там — только вместе с ним.
  static final linkGoogle = giftKeys || SyncConfig.appleEnabled;

  static const terms = 'https://github.com/BradD06/Lumen/blob/main/docs/TERMS.md';
  static const privacy = 'https://github.com/BradD06/Lumen/blob/main/docs/PRIVACY.md';
}
