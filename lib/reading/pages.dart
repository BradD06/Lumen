import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/chapter_content.dart';
import 'book_text.dart';

/// Кусок страницы: заголовок главы, часть абзаца или иллюстрация.
sealed class PageBlock {
  const PageBlock(this.height);

  /// Высота на странице.
  final double height;
}

/// Заголовок главы в начале её первой страницы.
final class TitleBlock extends PageBlock {
  const TitleBlock(this.painter, super.height);

  final TextPainter painter;
}

/// Строки абзаца [item] от [top] (в его собственной раскладке) высотой [height].
/// Абзац рисуется целиком своей раскладкой и обрезается: перенос строк и выравнивание
/// по ширине на странице ровно такие же, как у всего абзаца.
final class LinesBlock extends PageBlock {
  const LinesBlock({
    required this.item,
    required this.paragraph,
    required this.painter,
    required this.shown,
    required this.top,
    required double height,
    required this.start,
    required this.end,
  }) : super(height);

  /// Номер абзаца среди абзацев и картинок главы (`chapterItems`).
  final int item;

  /// Номер абзаца в `Chapter.paragraphs`.
  final int paragraph;
  final TextPainter painter;

  /// Абзац, как он показан: без пробелов по краям, с красной строкой.
  final ShownParagraph shown;
  final double top;

  /// Какие буквы абзаца на этой странице (места в тексте абзаца).
  final int start;
  final int end;
}

/// Иллюстрация на своей странице.
final class PictureBlock extends PageBlock {
  const PictureBlock({required this.item, required this.image, required double height})
    : super(height);

  final int item;
  final ChapterImage image;
}

/// Одна страница главы.
final class ReaderPage {
  const ReaderPage(this.blocks);

  final List<PageBlock> blocks;

  /// Место начала страницы, как его пишет и экран текста (`ChapterPlace`).
  ChapterPlace? get place {
    for (final b in blocks) {
      switch (b) {
        case LinesBlock(:final item, :final top, :final painter):
          final h = painter.height;
          return ChapterPlace(item: item, within: h > 0 ? top / h : 0);
        case PictureBlock(:final item):
          return ChapterPlace(item: item);
        case TitleBlock():
          continue;
      }
    }
    return null;
  }
}

/// Раскладывает главу по страницам размером [size].
///
/// Строки не рвутся между страницами: страница заканчивается на целой строке,
/// и её низ ровно по сетке строк. Иллюстрация — на отдельной странице.
List<ReaderPage> paginate({
  required Chapter chapter,
  required List<ChapterItem> items,
  required TextStyle style,
  required Size size,
  required bool justify,
  required TextScaler scaler,
}) {
  final width = size.width;
  final height = size.height;
  if (width <= 0 || height <= 0) return const [ReaderPage([])];
  final pages = <ReaderPage>[];
  var blocks = <PageBlock>[];
  var used = 0.0;

  void flush() {
    if (blocks.isEmpty) return;
    pages.add(ReaderPage(blocks));
    blocks = [];
    used = 0;
  }

  // Заголовок главы: крупнее, с воздухом снизу.
  final fontSize = style.fontSize ?? 18;
  final title = TextPainter(
    text: TextSpan(text: chapter.title, style: chapterTitleStyle(style)),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 4,
    ellipsis: '…',
  )..layout(minWidth: width, maxWidth: width); // во всю ширину: по центру страницы
  final titleHeight = title.height + fontSize * 2.2;
  if (titleHeight < height * .5) {
    blocks.add(TitleBlock(title, titleHeight));
    used = titleHeight;
  }

  for (final (itemIndex, item) in items.indexed) {
    switch (item) {
      case ImageItem(:final image):
        if (image.path == null) continue;
        flush();
        blocks.add(PictureBlock(item: itemIndex, image: image, height: height));
        flush();
      case ParagraphItem(index: final paragraph, :final text):
        final shown = ShownParagraph(text);
        if (shown.isEmpty || repeatsTitle(chapter, paragraph)) continue;
        final painter =
            TextPainter(
                text: shown.span(style),
                textAlign: justify ? TextAlign.justify : TextAlign.left,
                textDirection: TextDirection.ltr,
                textScaler: scaler,
              )
              ..setPlaceholderDimensions([ShownParagraph.indentDimensions(style)])
              ..layout(maxWidth: width);
        final lines = painter.computeLineMetrics();
        if (lines.isEmpty) continue;
        var from = 0; // первая строка куска
        var top = 0.0; // её верх в раскладке абзаца
        while (from < lines.length) {
          var bottom = top;
          var to = from;
          while (to < lines.length && used + (bottom + lines[to].height - top) <= height + .5) {
            bottom += lines[to].height;
            to++;
          }
          if (to == from) {
            // На странице не осталось места даже для одной строки.
            if (blocks.isEmpty) {
              // Строка выше страницы (огромный шрифт): всё равно ставим.
              bottom += lines[to].height;
              to++;
            } else {
              flush();
              continue;
            }
          }
          blocks.add(
            LinesBlock(
              item: itemIndex,
              paragraph: paragraph,
              painter: painter,
              shown: shown,
              top: top,
              height: bottom - top,
              start: _offsetAt(painter, shown, top),
              end: to >= lines.length ? text.length : _offsetAt(painter, shown, bottom),
            ),
          );
          used += bottom - top;
          top = bottom;
          from = to;
          if (from < lines.length) flush();
        }
    }
  }
  flush();
  if (pages.isEmpty) pages.add(const ReaderPage([]));
  return pages;
}

/// Текст абзаца куска [block] (без пробелов по краям) и буква под точкой [local] куска.
({String text, int at}) letterAt(LinesBlock block, Offset local) {
  final text = block.shown.text;
  final at = block.painter.getPositionForOffset(Offset(local.dx, local.dy + block.top)).offset - 1;
  return (text: text, at: at.clamp(0, text.length));
}

/// Буква абзаца в начале строки на высоте [y].
int _offsetAt(TextPainter painter, ShownParagraph shown, double y) =>
    shown.toParagraph(painter.getPositionForOffset(Offset(0, y + 1)).offset);

/// Страница, где начинается место [place]; `null` — такого места в главе нет.
int? pageOfPlace(List<ReaderPage> pages, ChapterPlace place) {
  for (var p = pages.length - 1; p >= 0; p--) {
    for (final b in pages[p].blocks) {
      switch (b) {
        case LinesBlock(:final item, :final top, :final painter):
          if (item < place.item) return p;
          if (item == place.item && top <= place.within * painter.height + 1) return p;
        case PictureBlock(:final item):
          if (item <= place.item) return p;
        case TitleBlock():
          break;
      }
    }
  }
  return pages.isEmpty ? null : 0;
}

/// Место в тексте главы (буква), с которого начинается страница: отсюда читает голос.
int offsetOfPage(Chapter chapter, ReaderPage page) {
  for (final b in page.blocks) {
    if (b is LinesBlock) {
      final p = chapter.paragraphs[b.paragraph];
      return p.start + b.start.clamp(0, p.length);
    }
  }
  return 0;
}

/// Страница, на которой стоит буква [offset] главы.
int pageOfOffset(Chapter chapter, List<ReaderPage> pages, int offset) {
  var found = 0;
  for (final (i, page) in pages.indexed) {
    for (final b in page.blocks) {
      if (b is LinesBlock) {
        final start = chapter.paragraphs[b.paragraph].start + b.start;
        if (start <= offset) found = i;
      }
    }
  }
  return found;
}

/// Рисует часть абзаца: раскладка целого абзаца, сдвинутая и обрезанная.
class LinesPainter extends CustomPainter {
  const LinesPainter(this.block);

  final LinesBlock block;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & Size(size.width, block.height));
    block.painter.paint(canvas, Offset(0, -block.top));
    canvas.restore();
  }

  @override
  bool shouldRepaint(LinesPainter old) =>
      !identical(old.block.painter, block.painter) || old.block.top != block.top;
}

/// Заголовок главы.
class TitlePainter extends CustomPainter {
  const TitlePainter(this.painter);

  final TextPainter painter;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, Offset(0, size.height * .18));

  @override
  bool shouldRepaint(TitlePainter old) => !identical(old.painter, painter);
}
