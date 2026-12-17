import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

/// Как абзац книги выглядит на экране: и страницами, и под голосом (Брэд, 17.12.2026:
/// прослушивание выглядит так же, как чтение).
///
/// Пробелы по краям абзаца из файла книги не показываем: ими в файлах «центрируют»
/// строки, и такие абзацы съезжали вправо. Красная строка — не символ, а пустое место
/// ([WidgetSpan]): пробел в начале строки при выравнивании по ширине пропадал.
/// На экране буква абзаца `p` стоит на месте `p - lead + 1` (+1 — красная строка).
class ShownParagraph {
  ShownParagraph(String text) : lead = text.length - text.trimLeft().length, text = text.trim();

  /// Текст без пробелов по краям.
  final String text;

  /// Сколько пробелов было в начале.
  final int lead;

  bool get isEmpty => text.isEmpty;

  /// Место на экране (с красной строкой) → буква абзаца.
  int toParagraph(int shown) => (shown - 1).clamp(0, text.length) + lead;

  /// Буква абзаца → место на экране.
  int toShown(int paragraph) => (paragraph - lead).clamp(0, text.length) + 1;

  /// Абзац с красной строкой.
  TextSpan span(TextStyle style) => TextSpan(
    style: style,
    children: [
      WidgetSpan(child: SizedBox(width: indentOf(style))),
      TextSpan(text: text),
    ],
  );

  /// Ширина красной строки.
  static double indentOf(TextStyle style) => (style.fontSize ?? 18) * 1.5;

  /// Размеры красной строки для [TextPainter.setPlaceholderDimensions].
  static PlaceholderDimensions indentDimensions(TextStyle style) => PlaceholderDimensions(
    size: Size(indentOf(style), 0),
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    baselineOffset: 0,
  );
}

/// Заголовок главы над текстом: крупнее текста, по центру.
TextStyle chapterTitleStyle(TextStyle style) => style.copyWith(
  fontSize: (style.fontSize ?? 18) * 1.35,
  height: 1.25,
  fontWeight: FontWeight.w600,
  fontVariations: const [FontVariation('wght', 600)],
);

/// Первый абзац главы повторяет её название («9» над «9»): его не показываем,
/// название и так стоит заголовком.
bool repeatsTitle(Chapter chapter, int paragraph) {
  if (paragraph != 0 || chapter.paragraphs.isEmpty) return false;
  String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s.:·—–-]+'), ' ').trim();
  final title = plain(chapter.title);
  return title.isNotEmpty && plain(chapter.paragraphs.first.of(chapter.text)) == title;
}
