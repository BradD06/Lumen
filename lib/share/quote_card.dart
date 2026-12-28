import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../theme/graphite.dart';

/// Вид картинки с цитатой (Брэд, 28.12.2026).
enum QuoteStyle {
  /// Страница книги, цитата выделена маркером в цвет обложки.
  page('Страница'),

  /// Цитата на обложке.
  cover('Обложка'),

  /// Крупно на ровном цвете обложки.
  color('Цвет');

  const QuoteStyle(this.title);

  final String title;
}

/// Размер картинки: ширина всегда [PictureFormat.width], на выходе втрое больше.
enum PictureFormat {
  story('Сторис', 640),
  post('Пост', 450),
  square('Квадрат', 360);

  const PictureFormat(this.title, this.height);

  final String title;
  final double height;

  static const width = 360.0;

  Size get size => Size(width, height);
}

/// Картинка с цитатой в своём размере: на экране её уменьшает `FittedBox`, в файл она
/// рисуется крупнее. Крупный шрифт системы её не меняет.
class QuoteCard extends StatelessWidget {
  const QuoteCard({
    super.key,
    required this.book,
    required this.text,
    required this.around,
    required this.style,
    required this.format,
    required this.color,
    this.signed = true,
  });

  final Book book;
  final String text;

  /// Что стоит вокруг цитаты в книге.
  final QuoteContext around;
  final QuoteStyle style;
  final PictureFormat format;

  /// Главный цвет обложки.
  final Color color;

  /// Подпись «Lumen» в углу.
  final bool signed;

  static const ink = Color(0xFF14181C);

  /// Один процент ширины: все размеры картинки в них.
  static const u = PictureFormat.width / 100;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: SizedBox.fromSize(
      size: format.size,
      child: ClipRect(
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: Graphite.font, fontSize: 3.7 * u, height: 1.35),
          child: switch (style) {
            QuoteStyle.page => _page(),
            QuoteStyle.cover => format == PictureFormat.square ? _coverSquare() : _cover(),
            QuoteStyle.color => _color(),
          },
        ),
      ),
    ),
  );

  Widget _lumen(Color color) => signed
      ? Text(
          'Lumen',
          style: TextStyle(
            fontSize: 4 * u,
            fontWeight: FontWeight.w700,
            color: color,
            decoration: TextDecoration.none,
          ),
        )
      : const SizedBox.shrink();

  Widget _names({required Color title, required Color author}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        book.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: FontWeight.w700, color: title),
      ),
      if (book.author case final name?)
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: author),
        ),
    ],
  );

  Widget _art(double width, {double radius = 0}) => SizedBox(
    width: width,
    child: BookCover(book: book, radius: radius, titleSize: width * .11, sharp: true, done: 0),
  );

  // --- «Страница» ---------------------------------------------------------------

  Widget _page() {
    final (size, top) = switch (format) {
      PictureFormat.story => (6.1, 17.0),
      PictureFormat.post => (4.9, 9.0),
      PictureFormat.square => (4.35, 7.5),
    };
    // Тёмный цвет обложки светлеет, чтобы буквы на нём читались.
    var mark = color;
    while (contrastOf(mark, ink) < 6) {
      mark = Color.lerp(mark, Colors.white, .08)!;
    }
    return ColoredBox(
      color: const Color(0xFFF7F8F8),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8.5 * u, top * u, 8.5 * u, 7 * u),
        child: Column(
          children: [
            Expanded(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, .84, 1],
                ).createShader(rect),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _MarkedPage(
                    before: around.before,
                    quote: text,
                    after: around.after,
                    size: size * u,
                    mark: mark,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4 * u),
            Row(
              spacing: 3.4 * u,
              children: [
                _art(11 * u, radius: 1.4 * u),
                Expanded(
                  child: _names(title: ink, author: const Color(0xFF4F5962)),
                ),
                _lumen(ink),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- «Обложка» ----------------------------------------------------------------

  /// Тёмный тон в цвет обложки: плашка и всё, что под ней.
  Color get _dark {
    final hsl = HSLColor.fromColor(color);
    return HSLColor.fromAHSL(1, hsl.hue, math.min(hsl.saturation, .25), .1).toColor();
  }

  Widget _blurred() => Positioned.fill(
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16, tileMode: TileMode.clamp),
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              maxWidth: format.height,
              maxHeight: double.infinity,
              child: _art(math.max(format.height / 1.5, PictureFormat.width) * 1.1),
            ),
          ),
        ),
        ColoredBox(color: _dark.withValues(alpha: .62)),
      ],
    ),
  );

  Widget _cover() {
    final story = format == PictureFormat.story;
    const width = PictureFormat.width - 22 * u;
    final (size, lines) = _Fit.text(
      text,
      _serif,
      width: width,
      height: format.height * (story ? .52 : .56),
      base: (story ? 6 : 4.9) * u,
    );
    return ColoredBox(
      color: _dark,
      child: Stack(
        children: [
          _blurred(),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Colors.white, Colors.white, Colors.transparent],
                stops: const [0, .86, 1],
              ).createShader(rect),
              child: _art(PictureFormat.width),
            ),
          ),
          Positioned(
            left: 5 * u,
            right: 5 * u,
            bottom: 5 * u,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7 * u),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _dark.withValues(alpha: .76),
                    borderRadius: BorderRadius.circular(7 * u),
                    border: Border.all(color: const Color(0x2EFFFFFF)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6 * u, 6 * u, 6 * u, 5 * u),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4 * u,
                      children: [_quoted(size, lines), _under()],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _under() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 2 * u,
    children: [
      Expanded(
        child: Text(
          book.author ?? book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xD9FFFFFF)),
        ),
      ),
      _lumen(Colors.white),
    ],
  );

  static TextStyle _serif(double size) =>
      TextStyle(fontFamily: 'Literata', fontSize: size, height: 1.42, color: Colors.white);

  Widget _quoted(double size, int lines) =>
      Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: _serif(size));

  /// Квадрат низкий: обложка целиком слева, цитата справа.
  Widget _coverSquare() {
    const width = PictureFormat.width - 60 * u;
    final (size, lines) = _Fit.text(text, _serif, width: width, height: 48 * u, base: 4.05 * u);
    return ColoredBox(
      color: _dark,
      child: Stack(
        children: [
          _blurred(),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7 * u),
              child: Row(
                spacing: 6 * u,
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 8 * u,
                          offset: Offset(0, 3 * u),
                        ),
                      ],
                    ),
                    child: _art(40 * u, radius: 2.4 * u),
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 60 * u,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [_quoted(size, lines), _under()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- «Цвет» -------------------------------------------------------------------

  Widget _color() {
    final (base, top) = switch (format) {
      PictureFormat.story => (9.6, 20.0),
      PictureFormat.post => (7.7, 9.0),
      PictureFormat.square => (6.7, 8.0),
    };
    final on = contrastOf(color, ink) >= contrastOf(color, Colors.white) ? ink : Colors.white;
    TextStyle style(double size) => TextStyle(
      fontFamily: Graphite.font,
      fontSize: size,
      height: 1.17,
      letterSpacing: -.02 * size,
      fontWeight: FontWeight.w700,
      color: on,
    );
    final (size, lines) = _Fit.text(
      text,
      style,
      width: PictureFormat.width - 16 * u,
      height: format.height - (top + 7 + 21) * u,
      base: base * u,
    );
    return ColoredBox(
      color: color,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 * u, top * u, 8 * u, 7 * u),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: style(size)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 4 * u,
              children: [
                Expanded(
                  child: _names(title: on, author: on),
                ),
                _lumen(on),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Размер букв под длину цитаты: чем она длиннее, тем они мельче.
abstract final class _Fit {
  static const step = .95;
  static const smallest = 2.7 * QuoteCard.u;

  /// Размер и сколько строк помещается (совсем длинный текст кончается многоточием).
  static (double, int) text(
    String text,
    TextStyle Function(double size) style, {
    required double width,
    required double height,
    required double base,
  }) {
    for (var size = base; ; size *= step) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style(size)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      final fits = painter.height <= height;
      final line = painter.preferredLineHeight;
      painter.dispose();
      if (fits || size <= smallest) return (size, math.max(1, (height / line).floor()));
    }
  }
}

/// Кусок страницы: текст книги серый, цитата в нём — как под маркером, со скруглёнными краями.
class _MarkedPage extends CustomPainter {
  const _MarkedPage({
    required this.before,
    required this.quote,
    required this.after,
    required this.size,
    required this.mark,
  });

  final String before;
  final String quote;
  final List<String> after;
  final double size;
  final Color mark;

  static const _around = Color(0xFF727C84);

  /// Красная строка: полтора «широких» пробела.
  static const _indent = '\u2003\u2002';

  TextPainter _layout(double width, double size, String before, {bool all = true}) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      style: TextStyle(fontFamily: 'Literata', fontSize: size, height: 1.52, color: _around),
      children: [
        TextSpan(text: '$_indent$before'),
        TextSpan(
          text: quote,
          style: const TextStyle(color: QuoteCard.ink),
        ),
        if (all && after.isNotEmpty) TextSpan(text: after.first),
        if (all)
          for (final next in after.skip(1)) TextSpan(text: '\n$_indent$next'),
      ],
    ),
  )..layout(maxWidth: width);

  @override
  void paint(Canvas canvas, Size area) {
    // Цитата видна вся: сначала короче то, что до неё, потом мельче буквы.
    final room = area.height * .84;
    var start = before, letters = size;
    while (true) {
      final trial = _layout(area.width, letters, start, all: false);
      final fits = trial.height <= room;
      trial.dispose();
      if (fits || (letters <= _Fit.smallest && start.isEmpty)) break;
      if (start.isNotEmpty) {
        start = '';
      } else {
        letters *= _Fit.step;
      }
    }
    final painter = _layout(area.width, letters, start);
    // Вокруг ничего нет: цитата одна посреди страницы.
    final alone = start.isEmpty && after.every((a) => a.isEmpty);
    final top = alone ? math.max(0.0, (room - painter.height) / 2) : 0.0;
    final from = _indent.length + start.length;
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: from, extentOffset: from + quote.length),
    );
    // Куски одной строки (кавычки, многоточие) — одна плашка.
    final rows = <Rect>[];
    for (final box in boxes) {
      final rect = box.toRect();
      if (rect.width < 1) continue;
      if (rows.isNotEmpty && (rows.last.center.dy - rect.center.dy).abs() < letters * .5) {
        rows.last = rows.last.expandToInclude(rect);
      } else {
        rows.add(rect);
      }
    }
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-letters, -letters, area.width + letters, area.height))
      ..translate(0, top);
    for (final row in rows) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            row.left - letters * .16,
            row.center.dy - letters * .7,
            row.right + letters * .16,
            row.center.dy + letters * .7,
          ),
          Radius.circular(letters * .2),
        ),
        Paint()..color = mark,
      );
    }
    painter.paint(canvas, Offset.zero);
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_MarkedPage old) =>
      old.before != before ||
      old.quote != quote ||
      old.after != after ||
      old.size != size ||
      old.mark != mark;
}
