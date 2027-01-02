import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'book_voicing.dart' show VoicingJob;

/// Уведомление «книга готова к прослушиванию» (Брэд, 18.12.2026): книгу
/// открыли впервые, сервер размечает её целиком; как закончит — приходит уведомление.
/// Своего сервера уведомлений у Lumen нет, их показывает само приложение: пока оно работает
/// (открыто или свёрнуто недавно) или когда система будит его в фоне (`voicing_background.dart`).
final class ReadyNotice {
  ReadyNotice._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static Future<bool>? _started;
  static var _asked = false;

  /// Уведомление из фона приходит от другого запуска: номер по времени их не путает.
  static int _id() => DateTime.now().millisecondsSinceEpoch ~/ 100 % 0x7fffffff;

  static const _apple = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );

  static Future<bool> _start() => _started ??= () async {
    if (kIsWeb || Platform.isLinux) return false;
    try {
      return await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              iOS: _apple,
              macOS: _apple,
              windows: WindowsInitializationSettings(
                appName: 'Lumen',
                appUserModelId: 'BradD06.Lumen.App',
                guid: '6af832a2-d0ca-4efc-9f39-83d2edd337f1',
              ),
            ),
          ) ??
          true;
    } catch (_) {
      return false; // нет плагина (тесты) или система не дала: книга просто станет доступна
    }
  }();

  /// Спросить разрешение на уведомления — при первом запуске (Брэд, 02.01.2027). Система
  /// показывает вопрос один раз, дальше помнит ответ сама.
  static Future<void> ask() async {
    if (_asked) return;
    _asked = true;
    if (!await _start()) return;
    try {
      if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, sound: true);
      } else if (Platform.isMacOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, sound: true);
      } else if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }
    } catch (_) {}
  }

  /// Книга [title] готова к прослушиванию.
  static Future<void> bookReady(String title) =>
      _show('Книга готова к прослушиванию', '«$title»: интонации расставлены, можно слушать.');

  /// Главы, которые просили озвучить заранее, скачаны на устройство.
  static Future<void> bookVoiced(VoicingJob job) => _show(
    job.whole ? 'Книга озвучена' : 'Главы озвучены',
    '«${job.title}» уже на устройстве, можно слушать без интернета.',
  );

  /// Дочитали или дослушали книгу, за которую дают фигурку.
  static Future<void> figureGiven(String figure, String book) =>
      _show('Новая фигурка на полке', '«$figure» — за книгу «$book».');

  static Future<void> _show(String title, String body) async {
    if (!await _start()) return;
    try {
      await _plugin.show(
        id: _id(),
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'book_ready',
            'Книга готова',
            channelDescription: 'Когда книгу можно слушать',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {}
  }
}
