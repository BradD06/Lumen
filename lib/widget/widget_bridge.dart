import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Что нажали на виджете.
enum WidgetCommand {
  /// Слушать или пауза.
  toggle,

  /// Открыть книгу.
  open,

  /// Книга дочитана: выбрать следующую.
  next,

  /// Книг нет: «Добавить книгу».
  add;

  static WidgetCommand? byName(Object? name) => values.where((c) => c.name == name).firstOrNull;
}

/// Связь с виджетом рабочего стола: iPhone и Mac — `apple/`, Android — `LumenWidget.kt`.
/// На Windows виджета нет (Брэд, 28.12.2026).
class WidgetBridge {
  WidgetBridge([this._channel = const MethodChannel('lumen/widget')]);

  /// `null` — без виджета (тесты, Windows); создаётся в `main.dart`.
  static WidgetBridge? instance;

  static bool get supported => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS || TargetPlatform.android => true,
    _ => false,
  };

  final MethodChannel _channel;

  /// Начать получать нажатия; первым придёт то, которым открыли приложение.
  Future<void> listen(void Function(WidgetCommand command) onCommand) async {
    void got(Object? name) {
      if (WidgetCommand.byName(name) case final command?) onCommand(command);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'command') got(call.arguments);
    });
    try {
      got(await _channel.invokeMethod<String>('ready'));
    } on MissingPluginException {
      // Система без виджетов.
    } on PlatformException catch (error) {
      debugPrint('Виджет: $error');
    }
  }

  void stop() => _channel.setMethodCallHandler(null);

  /// Показать на виджете [state]; [cover] и [back] — только когда сменилась обложка.
  Future<void> show(Map<String, Object?> state, {Uint8List? cover, Uint8List? back}) async {
    try {
      await _channel.invokeMethod<void>('show', {
        'state': jsonEncode(state),
        'cover': ?cover,
        'back': ?back,
      });
    } on MissingPluginException {
      // Система без виджетов.
    } on PlatformException catch (error) {
      debugPrint('Виджет: $error');
    }
  }
}
