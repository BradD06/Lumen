import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:flutter/rendering.dart' hide TextRange;
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../theme/graphite.dart';
import '../reading/book_text.dart';
import 'widgets.dart';

/// Кусок главы на экране: абзац текста или иллюстрация.
sealed class ChapterItem {
  const ChapterItem();
}

final class ParagraphItem extends ChapterItem {
  const ParagraphItem(this.index, this.text);

  /// Номер абзаца в `Chapter.paragraphs`.
  final int index;
  final String text;
}

final class ImageItem extends ChapterItem {
  const ImageItem(this.image);

  final ChapterImage image;
}

/// Абзацы и картинки главы по порядку: картинка с `position` N стоит перед абзацем N.
List<ChapterItem> chapterItems(Chapter chapter) {
  final texts = chapter.paragraphTexts;
  final images = [...chapter.images]..sort((a, b) => a.position.compareTo(b.position));
  final items = <ChapterItem>[];
  var next = 0;
  for (var i = 0; i <= texts.length; i++) {
    while (next < images.length && images[next].position <= i) {
      items.add(ImageItem(images[next++]));
    }
    if (i < texts.length) items.add(ParagraphItem(i, texts[i]));
  }
  return items;
}

/// Абзац или картинка в тексте главы. Абзац выглядит как в чтении страницами:
/// шрифт и выравнивание из вида текста, красная строка, без пробелов по краям.
class ChapterItemView extends StatelessWidget {
  const ChapterItemView({
    super.key,
    required this.item,
    this._style,
    this.justify = false,
    this.heading = false,
    this.word,
    this.sentence,
    this.sentenceColor,
  });

  final ChapterItem item;

  /// Цвет плашки под предложением; `null` — по стилю приложения.
  final Color? sentenceColor;
  final TextStyle? _style;
  TextStyle get style => _style ?? textStyle;
  final bool justify;

  /// Абзац — название главы: по центру, без красной строки.
  final bool heading;

  /// Слово под голосом и его предложение — места внутри этого абзаца.
  final TextRange? word;
  final TextRange? sentence;

  static TextStyle get textStyle => TextStyle(fontSize: 17, height: 1.55, color: Graphite.text);

  @override
  Widget build(BuildContext context) => switch (item) {
    ParagraphItem(:final text) => _paragraph(ShownParagraph(text)),
    ImageItem(:final image) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 20),
      child: ChapterImageView(image: image),
    ),
  };

  Widget _paragraph(ShownParagraph shown) {
    if (shown.isEmpty) return const SizedBox.shrink();
    final child = heading
        ? Text.rich(
            TextSpan(text: shown.text, style: style),
            textAlign: TextAlign.center,
          )
        : Text.rich(shown.span(style), textAlign: justify ? TextAlign.justify : TextAlign.left);
    int at(int p) => heading ? (p - shown.lead).clamp(0, shown.text.length) : shown.toShown(p);
    TextRange? local(TextRange? r) =>
        r == null ? null : TextRange(at(r.start), at(r.end) - at(r.start));
    return word == null && sentence == null
        ? child
        : NarrationMarks(
            word: local(word),
            sentence: local(sentence),
            sentenceColor: sentenceColor ?? Graphite.sentenceMark,
            child: child,
          );
  }
}

/// Подсветка голоса под текстом: предложение — серая плашка, слово — в цвет акцента, у каждой
/// строки свои скруглённые углы. Рисуется за абзацем, сам текст не меняется.
class NarrationMarks extends SingleChildRenderObjectWidget {
  const NarrationMarks({
    super.key,
    this.word,
    this.sentence,
    required this.sentenceColor,
    required Text super.child,
  });

  final Color sentenceColor;

  final TextRange? word;
  final TextRange? sentence;

  @override
  RenderNarrationMarks createRenderObject(BuildContext context) =>
      RenderNarrationMarks(word: word, sentence: sentence, sentenceColor: sentenceColor);

  @override
  void updateRenderObject(BuildContext context, RenderNarrationMarks renderObject) => renderObject
    ..word = word
    ..sentence = sentence
    ..sentenceColor = sentenceColor;
}

class RenderNarrationMarks extends RenderProxyBox {
  RenderNarrationMarks({TextRange? word, TextRange? sentence, required this._sentenceColor}) {
    _word = word;
    _sentence = sentence;
  }

  /// Скругление плашек.
  static const radius = Radius.circular(6);

  Color _sentenceColor;
  set sentenceColor(Color value) {
    if (value == _sentenceColor) return;
    _sentenceColor = value;
    markNeedsPaint();
  }

  TextRange? get word => _word;
  TextRange? _word;
  set word(TextRange? value) {
    if (value == _word) return;
    _word = value;
    markNeedsPaint();
  }

  TextRange? get sentence => _sentence;
  TextRange? _sentence;
  set sentence(TextRange? value) {
    if (value == _sentence) return;
    _sentence = value;
    markNeedsPaint();
  }

  RenderParagraph? _paragraph() {
    RenderParagraph? found;
    void visit(RenderObject object) {
      if (found != null) return;
      if (object is RenderParagraph) {
        found = object;
      } else {
        object.visitChildren(visit);
      }
    }

    final c = child;
    if (c != null) visit(c);
    return found;
  }

  /// Плашки по строкам: куски одной строки сливаются в одну, чуть шире самого текста.
  static List<Rect> lines(RenderParagraph paragraph, TextRange range) => merge(
    paragraph.getBoxesForSelection(TextSelection(baseOffset: range.start, extentOffset: range.end)),
  );

  static List<Rect> merge(List<TextBox> boxes) {
    final merged = <Rect>[];
    for (final box in boxes) {
      final rect = box.toRect();
      if (rect.isEmpty) continue;
      final i = merged.indexWhere((r) => (r.center.dy - rect.center.dy).abs() < rect.height / 2);
      if (i < 0) {
        merged.add(rect);
      } else {
        merged[i] = merged[i].expandToInclude(rect);
      }
    }
    return [
      for (final r in merged) Rect.fromLTRB(r.left - 4, r.top - 2, r.right + 4, r.bottom + 2),
    ];
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paragraph = _paragraph();
    if (paragraph == null || (word == null && sentence == null)) {
      return super.paint(context, offset);
    }
    final canvas = context.canvas;
    final shift = offset + paragraph.localToGlobal(Offset.zero, ancestor: this);
    List<RRect> marks(TextRange? range) => [
      if (range != null && range.end > range.start)
        for (final r in lines(paragraph, range)) RRect.fromRectAndRadius(r.shift(shift), radius),
    ];

    for (final mark in marks(sentence)) {
      canvas.drawRRect(mark, Paint()..color = _sentenceColor);
    }
    super.paint(context, offset);
    // Слово: плашка в цвет акцента, а на ней те же буквы поверх. На светлой и тёмной странице
    // читается одинаково.
    for (final mark in marks(word)) {
      canvas
        ..drawRRect(mark, Paint()..color = Graphite.accent)
        ..save()
        ..clipRRect(mark)
        ..saveLayer(
          mark.outerRect,
          Paint()..colorFilter = ColorFilter.mode(Graphite.onAccent, BlendMode.srcIn),
        );
      super.paint(context, offset);
      canvas
        ..restore()
        ..restore();
    }
  }
}

/// Иллюстрация в полном цвете, не выше ⅔ экрана. Нажатие — во весь экран с увеличением.
class ChapterImageView extends StatelessWidget {
  const ChapterImageView({super.key, required this.image});

  final ChapterImage image;

  @override
  Widget build(BuildContext context) {
    final path = image.path;
    if (path == null) return const SizedBox.shrink();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.66;
    return Semantics(
      image: true,
      button: true,
      label: 'Иллюстрация',
      child: GestureDetector(
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          PageRouteBuilder<void>(
            opaque: false,
            barrierColor: const Color(0xF2000000),
            barrierDismissible: true,
            pageBuilder: (_, _, _) => _FullImage(path: path),
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(path),
                fit: BoxFit.contain,
                // Экономим память на больших сканах.
                cacheWidth: 1600,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullImage extends StatelessWidget {
  const _FullImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 5,
            child: Center(child: Image.file(File(path), fit: BoxFit.contain)),
          ),
        ),
        Positioned(
          top: top + 16,
          right: 16,
          child: GlassIconButton(
            icon: Icons24.close,
            label: 'Закрыть',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}
