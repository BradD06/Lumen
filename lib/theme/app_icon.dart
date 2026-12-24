import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Иконка приложения в цветах стиля: системный код лежит в `ios`, `macos`, `android`, `windows`.
/// На Mac и Windows она меняется, пока приложение открыто; на iPhone и Android остаётся.
abstract final class AppIcon {
  static const _channel = MethodChannel('lumen/icon');

  /// [light] — светлая иконка. [chosen] — стиль выбрал человек, а не система.
  static Future<void> follow({required bool light, required bool chosen}) async {
    // iPhone на каждую смену показывает окно «Вы изменили иконку»: за системой, которая темнеет
    // каждый вечер, иконка там не ходит.
    final apple = defaultTargetPlatform == TargetPlatform.iOS;
    try {
      await _channel.invokeMethod<Object?>('set', light && (chosen || !apple));
    } on MissingPluginException {
      // Тесты и системы без своей иконки.
    } on PlatformException {
      // Не получилось — остаётся прежняя.
    }
  }
}
