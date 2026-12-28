import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_stats.dart';
import '../library/bookmark.dart';
import '../theme/graphite.dart';
import 'recap_data.dart';

/// Месяц мозаикой: каждый день — окошко в обложку той книги, с которой провели больше времени.
/// Обложка лежит под всем календарём, поэтому дни одной книги складываются в её картинку.
class RecapMosaic extends StatelessWidget {
  const RecapMosaic({super.key, required this.recap, required this.data, this.numbers = true});

  final Recap recap;
  final RecapData data;

  /// Числа в клетках; без них мозаика — просто картинка.
  final bool numbers;

  static const _names = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final gap = width * .0165;
      final cell = (width - gap * 6) / 7;
      final skip = recap.days.first.date.weekday - 1;
      final rows = ((skip + recap.days.length) / 7).ceil();
      final height = rows * cell + (rows - 1) * gap;
      // Календарь закрывает середину обложки, чуть ниже: сверху обычно название.
      final top = (width * 1.5 - height) * .55;
      Widget day(int i, RecapDay d) {
        final x = (i % 7) * (cell + gap), y = (i ~/ 7) * (cell + gap);
        final book = d.active ? data.books[d.bookId] : null;
        final number = !numbers
            ? null
            : Positioned(
                left: cell * .1,
                bottom: cell * .09,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: math.max(3, cell * .1),
                    vertical: cell * .05,
                  ),
                  decoration: book == null
                      ? null
                      : BoxDecoration(
                          color: const Color(0xAD101418),
                          borderRadius: BorderRadius.circular(cell * .15),
                        ),
                  child: Text(
                    '${d.date.day}',
                    style: TextStyle(
                      fontSize: math.min(cell * .26, 14),
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: book != null
                          ? Colors.white
                          : d.active
                          ? Graphite.text
                          : Graphite.textMuted,
                    ),
                  ),
                ),
              );
        return Positioned(
          left: x,
          top: y,
          width: cell,
          height: cell,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(cell * .2),
            child: ColoredBox(
              color: d.active ? Graphite.track : Graphite.glassFill,
              child: Stack(
                children: [
                  if (book != null)
                    Positioned(
                      left: -x,
                      top: -y - top,
                      width: width,
                      height: width * 1.5,
                      child: BookCover(
                        book: book,
                        radius: 0,
                        titleSize: width * .11,
                        sharp: width > 200,
                        done: 0,
                      ),
                    ),
                  ?number,
                ],
              ),
            ),
          ),
        );
      }

      return Semantics(
        label: '${RecapData.title(recap)}: ${RecapData.daysOf(recap)}',
        excludeSemantics: true,
        child: MediaQuery.withNoTextScaling(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (numbers) ...[
                Row(
                  spacing: gap,
                  children: [
                    for (final name in _names)
                      SizedBox(
                        width: cell,
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Graphite.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                height: height,
                child: Stack(children: [for (final (i, d) in recap.days.indexed) day(i + skip, d)]),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Год двенадцатью полками: корешок — день в цвет обложки, выше — дольше читали, золотая
/// закладка — в этот день книгу дочитали.
class YearShelves extends StatelessWidget {
  const YearShelves({
    super.key,
    required this.recap,
    required this.data,
    required this.today,
    this.rowHeight = 42,
  });

  final Recap recap;
  final RecapData data;

  /// Полок для месяцев, которые ещё не наступили, нет.
  final DateTime today;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    final most = recap.days.fold(0, (m, d) => math.max(m, d.seconds));
    final marks = {
      for (final (id, date) in recap.finished)
        if (date.day case final day?) (date.month, day): id,
    };
    final last = recap.year == today.year ? today.month : 12;
    bool any(int m) => marks.keys.any((k) => k.$1 == m) || recap.ofMonth(m).any((d) => d.active);
    // Начали не с января (или год пустой) — только полки, на которых что-то стоит.
    final months = [
      for (var m = 1; m <= last; m++)
        if (any(1) || any(m)) m,
    ];
    final height = months.length <= 3 ? math.max(rowHeight, 64.0) : rowHeight;
    return Semantics(
      label: '${recap.year}: ${RecapData.daysOf(recap)}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in months)
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      monthNames[m - 1].substring(0, 3),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        color: Graphite.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _ShelfRow(
                        days: recap.ofMonth(m),
                        most: most,
                        color: (id) => data.colors[id],
                        marks: {
                          for (final MapEntry(key: (month, day), value: id) in marks.entries)
                            if (month == m) day: id,
                        },
                        palette: Graphite.palette,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ShelfRow extends CustomPainter {
  _ShelfRow({
    required this.days,
    required this.most,
    required this.color,
    required this.marks,
    required this.palette,
  });

  final List<RecapDay> days;
  final int most;
  final Color? Function(String? id) color;

  /// Число, когда книгу дочитали, и сама книга.
  final Map<int, String> marks;
  final Palette palette;

  /// Полная высота корешка — час в день и больше (или самый долгий день, если он короче).
  static const _full = 90 * 60;

  @override
  void paint(Canvas canvas, Size size) {
    const board = 5.0;
    final step = size.width / 31;
    final tall = size.height - board - 10;
    final top = math.min(most, _full);
    for (final (i, d) in days.indexed) {
      final mark = marks[d.date.day];
      if (!d.active && mark == null) continue;
      final share = top == 0 || !d.active ? 0.0 : math.min(1.0, d.seconds / top);
      final height = 6 + (tall - 6) * share;
      var paint = color(d.active ? d.bookId : mark) ?? palette.textFaint;
      // Обложка почти в цвет фона: корешок должен быть виден.
      while (contrastOf(paint, palette.background) < 1.7) {
        paint = Color.lerp(paint, palette.text, .1)!;
      }
      final spine = Rect.fromLTWH(i * step + .6, size.height - board - height, step - 1.2, height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(spine, const Radius.circular(1.5)),
        Paint()..color = paint,
      );
      if (mark != null) {
        final tab = RRect.fromRectAndCorners(
          Rect.fromLTWH(spine.left + spine.width * .12, spine.top - 7, spine.width * .76, 7),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        );
        canvas
          ..drawRRect(tab, Paint()..color = BookmarkPainter.gold)
          ..drawRRect(
            tab,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .7
              ..color = const Color(0x80141820),
          );
      }
    }
    canvas.drawRRect(
      RRect.fromLTRBR(0, size.height - board, size.width, size.height, const Radius.circular(2)),
      Paint()..color = palette.track,
    );
  }

  @override
  bool shouldRepaint(_ShelfRow old) => true;
}

/// Картинка для сторис: «Мой январь» или «Мой 2027».
class RecapStory extends StatelessWidget {
  const RecapStory({super.key, required this.recap, required this.data, required this.today});

  final Recap recap;
  final RecapData data;
  final DateTime today;

  static const size = Size(360, 640);

  @override
  Widget build(BuildContext context) {
    final month = recap.month;
    final books = [
      for (final b in recap.books.take(5)) ?data.books[b.id],
      if (recap.books.isEmpty)
        for (final (id, _) in recap.finished.take(5)) ?data.books[id],
    ];
    final time = RecapData.time(recap.totalSeconds);
    final under = month != null
        ? recap.activeDays == 0
              ? RecapData.summary(recap)
              : '$time с книгами'
        : RecapData.summary(recap);
    return MediaQuery.withNoTextScaling(
      child: ColoredBox(
        color: Graphite.background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 64, 26, 28),
          child: DefaultTextStyle(
            style: TextStyle(fontFamily: Graphite.font, color: Graphite.text),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  month == null ? 'Мой ${recap.year}' : 'Мой ${monthNames[month - 1]}',
                  style: const TextStyle(
                    fontSize: 42,
                    height: 1,
                    letterSpacing: -1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(under, style: TextStyle(fontSize: 18, color: Graphite.textMuted)),
                const SizedBox(height: 24),
                if (month != null)
                  RecapMosaic(recap: recap, data: data, numbers: false)
                else
                  YearShelves(recap: recap, data: data, today: today, rowHeight: 33),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (month != null)
                      for (final book in books)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: SizedBox(
                            width: 44,
                            child: BookCover(
                              book: book,
                              radius: 5,
                              titleSize: 5,
                              done: data.done[book.id] ?? 0,
                            ),
                          ),
                        ),
                    const Spacer(),
                    const Text(
                      'Lumen',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «7, с 18 по 24 января».
String streakLabel(Recap r) {
  final from = r.streakFrom, to = r.streakTo;
  if (from == null || to == null || r.streak < 2) return '${r.streak}';
  final start = from.month == to.month ? '${from.day}' : dateLabel(from, now: to);
  return '${r.streak}, с $start по ${dateLabel(to, now: to)}';
}
