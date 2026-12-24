import 'package:flutter/services.dart';

/// Разделы приложения (docs/DESIGN.md). Пять в острове, по порядку = ⌘1…⌘5 (на Windows Ctrl);
/// «Профиль» — кружок в левом верхнем углу, ⌘,. Каталог и отдельная библиотека вернулись
/// вместе с готовыми книгами (Брэд, 23.12.2026).
enum AppTab {
  home(
    'Главная',
    'M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5.5v-6h-5v6H4a1 1 0 0 1-1-1z',
    LogicalKeyboardKey.digit1,
  ),
  catalog(
    'Каталог',
    'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
    LogicalKeyboardKey.digit2,
  ),
  library('Библиотека', 'M5 4v16M9 4v16M13 4v16M16 5l4 14.5', LogicalKeyboardKey.digit3),
  add('Добавить', 'M12 5v14M5 12h14', LogicalKeyboardKey.digit4),
  voices(
    'Голоса',
    'M12 3a3 3 0 0 0-3 3v5a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21',
    LogicalKeyboardKey.digit5,
  ),
  profile(
    'Профиль',
    'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4.5 20.5a7.5 7.5 0 0 1 15 0',
    LogicalKeyboardKey.comma,
  );

  const AppTab(this.label, this.iconPath, this.key);

  final String label;

  /// Контур иконки из макета (viewBox 24×24, линия 1.8).
  final String iconPath;

  /// Клавиша вместе с ⌘ (на Windows Ctrl).
  final LogicalKeyboardKey key;

  /// Разделы в острове, слева направо.
  static const island = [home, catalog, library, add, voices];

  bool get inIsland => this != profile;

  /// Подпись клавиши для подсказки: «1» … «5» или «,».
  String get keyLabel => key == LogicalKeyboardKey.comma ? ',' : '${island.indexOf(this) + 1}';

  String get iconSvg =>
      '<svg viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.8" '
      'stroke-linecap="round" stroke-linejoin="round"><path d="$iconPath"/></svg>';
}
