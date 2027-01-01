import 'dart:async';
import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_look_art.dart';
import '../library/book_stats.dart';
import '../library/bookmark.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../screens/goal_card.dart';
import '../screens/tab_page.dart';
import '../share/picture_page.dart';
import '../theme/graphite.dart';
import 'recap_data.dart';
import 'recap_screen.dart' show StepArrow;

/// Календарь чтения (Брэд, 29.12.2026): по месяцам видно, в какие дни читали или слушали и
/// выполнена ли цель дня; под календарём — книги выбранного дня.
Future<void> showCalendar(BuildContext context) => showOver(context, const CalendarScreen());

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.now});

  /// Сегодня (тесты).
  final DateTime? now;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late final DateTime _today = () {
    final now = widget.now ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }();

  /// Первое число открытого месяца.
  late DateTime _month = DateTime(_today.year, _today.month);

  /// Выбранный день; `null` — в этом месяце не читали.
  late DateTime? _day = _today;

  bool _started = false;
  RecapData? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final data = await RecapData.load(
      LibraryScope.of(context).store,
      BookLooksScope.maybeOf(context),
    );
    if (mounted) setState(() => _data = data);
  }

  /// Листать можно подряд, и пустые месяцы тоже: от первого с чтением до нынешнего.
  VoidCallback? _go(int by) {
    final next = DateTime(_month.year, _month.month + by);
    final (year, month) = _data!.source.months(_today).first;
    if (next.isBefore(DateTime(year, month)) || next.isAfter(_today)) return null;
    return () => setState(() {
      _month = next;
      _day = _pick(next);
    });
  }

  /// День, который открыт сразу: сегодня, а в прошлых месяцах последний с чтением.
  DateTime? _pick(DateTime month) {
    if (month.year == _today.year && month.month == _today.month) return _today;
    final recap = _data!.source.month(month.year, month.month);
    return recap.days.where((d) => d.active).lastOrNull?.date ??
        recap.finished.where((f) => f.$2.day != null).lastOrNull?.$2.asDate;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + TabPage.windowBar + 12;
    final data = _data;
    if (data == null) return ColoredBox(color: Graphite.background);
    final recap = data.source.month(_month.year, _month.month);
    final back = GlassIconButton(
      icon: Icons24.back,
      label: 'Назад',
      onPressed: () => Navigator.of(context).maybePop(),
    );
    final arrows = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        StepArrow(icon: Icons24.back, label: 'Раньше', onPressed: _go(-1)),
        StepArrow(icon: Icons24.forward, label: 'Позже', onPressed: _go(1)),
      ],
    );
    final month = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      RecapData.title(recap),
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.1,
                        letterSpacing: -.4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    recap.activeDays == 0
                        ? 'Дней с книгой нет'
                        : '${plural(recap.activeDays, 'день', 'дня', 'дней')} с книгой, '
                              '${RecapData.time(recap.totalSeconds)}',
                    style: TextStyle(fontSize: 15, color: Graphite.textMuted),
                  ),
                ],
              ),
            ),
            arrows,
          ],
        ),
        const SizedBox(height: 18),
        _MonthGrid(
          recap: recap,
          today: _today,
          selected: _day,
          onDay: (d) => setState(() => _day = d),
        ),
        const SizedBox(height: 16),
        _Legend(finished: recap.finished.any((f) => f.$2.day != null)),
      ],
    );
    final day = _DayView(day: _day, today: _today, data: data);
    return Scaffold(
      backgroundColor: Graphite.background,
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final side = wide ? pageSide(box.maxWidth) : 20.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(side, top, side, media.padding.bottom + 40),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? double.infinity : 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        spacing: 10,
                        children: [
                          back,
                          const Expanded(
                            child: Text(
                              'Календарь чтения',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 44),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _Streaks(days: data.source.days, today: _today),
                      const SizedBox(height: 26),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 52,
                          children: [
                            Expanded(flex: 11, child: month),
                            Expanded(flex: 9, child: day),
                          ],
                        )
                      else ...[
                        month,
                        const SizedBox(height: 28),
                        day,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Дни подряд сейчас, рекорд и сколько дней с книгой всего.
class _Streaks extends StatelessWidget {
  const _Streaks({required this.days, required this.today});

  final ReadingDays days;
  final DateTime today;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final (value, label) in [
          (days.streak(today), 'дней подряд'),
          (days.longestStreak, 'рекорд подряд'),
          (days.total, 'дней всего'),
        ])
          Expanded(
            child: StatTile(value: '$value', label: label),
          ),
      ],
    ),
  );
}

/// Как закрашен день.
enum _Fill { none, some, goal }

_Fill _fillOf(int seconds) => seconds < ReadingDays.minimum
    ? _Fill.none
    : seconds < GoalCard.goalMinutes * 60
    ? _Fill.some
    : _Fill.goal;

Color _colorOf(_Fill fill) => switch (fill) {
  _Fill.none => Graphite.glassFill,
  _Fill.some => Graphite.amber.withValues(alpha: .26),
  _Fill.goal => Graphite.amber,
};

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.recap,
    required this.today,
    required this.selected,
    required this.onDay,
  });

  final Recap recap;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onDay;

  static const _names = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 6.0;
      final cell = (box.maxWidth - gap * 6) / 7;
      final height = math.min(cell, 64.0);
      final skip = recap.days.first.date.weekday - 1;
      final done = {for (final (_, date) in recap.finished) ?date.day};
      final cells = [for (var i = 0; i < skip; i++) null, ...recap.days];
      return MediaQuery.withNoTextScaling(
        child: Column(
          spacing: gap + 2,
          children: [
            ExcludeSemantics(
              child: Row(
                spacing: gap,
                children: [
                  for (final name in _names)
                    Expanded(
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
            ),
            for (var row = 0; row < cells.length; row += 7)
              Row(
                spacing: gap,
                children: [
                  for (var i = row; i < row + 7; i++)
                    Expanded(
                      child: SizedBox(
                        height: height,
                        child: switch (cells.elementAtOrNull(i)) {
                          null => null,
                          final d => _DayCell(
                            day: d,
                            today: d.date == today,
                            selected: d.date == selected,
                            finished: done.contains(d.date.day),
                            onTap: d.date.isAfter(today) ? null : () => onDay(d.date),
                          ),
                        },
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.finished,
    this.onTap,
  });

  final RecapDay day;
  final bool today;
  final bool selected;

  /// В этот день дочитали книгу.
  final bool finished;

  /// `null` — день ещё не наступил.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = _fillOf(day.seconds);
    final ink = fill == _Fill.goal ? Graphite.onAmber : Graphite.text;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: [
        // Год виден в названии месяца: 1 января подписи старых дней не меняются.
        dateLabel(day.date, now: day.date),
        if (today) 'сегодня',
        if (day.active) RecapData.time(day.seconds) else if (onTap != null) 'не читали',
        if (fill == _Fill.goal) 'цель дня выполнена',
        if (finished) 'дочитана книга',
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          if (finished) const Positioned(top: -5, right: 10, child: _Mark()),
          Material(
            color: onTap == null ? Colors.transparent : _colorOf(fill),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: selected ? BorderSide(color: Graphite.text, width: 2) : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Text(
                      '${day.date.day}',
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.1,
                        fontWeight: today || day.active ? FontWeight.w800 : FontWeight.w500,
                        color: day.active || today ? ink : Graphite.textMuted,
                      ),
                    ),
                  ),
                  if (today)
                    Align(
                      alignment: const Alignment(0, .72),
                      child: Container(
                        width: 14,
                        height: 3,
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(2),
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
}

/// Золотая закладка: в этот день книгу дочитали. Торчит над днём, как над обложкой книги.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) => Container(
    width: 11,
    height: 5,
    decoration: const BoxDecoration(
      color: BookmarkPainter.gold,
      borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.finished});

  final bool finished;

  @override
  Widget build(BuildContext context) {
    Widget item(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 7,
      children: [
        mark,
        Text(text, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
      ],
    );
    Widget square(_Fill fill) => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(color: _colorOf(fill), borderRadius: BorderRadius.circular(4)),
    );
    return Wrap(
      spacing: 18,
      runSpacing: 8,
      children: [
        item(square(_Fill.some), 'меньше ${GoalCard.goalMinutes} мин'),
        item(square(_Fill.goal), 'цель дня выполнена'),
        if (finished) item(const _Mark(), 'дочитана книга'),
      ],
    );
  }
}

/// Выбранный день: сколько минут и с какими книгами. Книга открывает свою статистику.
class _DayView extends StatelessWidget {
  const _DayView({required this.day, required this.today, required this.data});

  final DateTime? day;
  final DateTime today;
  final RecapData data;

  static const _weekdays = [
    'понедельник',
    'вторник',
    'среда',
    'четверг',
    'пятница',
    'суббота',
    'воскресенье',
  ];

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    if (day == null) return const SizedBox.shrink();
    final source = data.source;
    final books = [
      for (final (id, time) in source.booksOn(day))
        if (data.books[id] case final book?) (book, time),
    ];
    final done = source.finishedOn(day).toSet();
    // Дочитанные без минут (бумажные, до начала счёта) — в том же списке.
    final rows = [
      ...books,
      for (final id in done)
        if (!books.any((b) => b.$1.id == id))
          if (data.books[id] case final book?) (book, BookDay.empty),
    ];
    final known = books.fold(0, (sum, b) => sum + b.$2.total);
    final seconds = math.max(source.days.secondsOn(day), known);
    final active = seconds >= ReadingDays.minimum;
    final since = source.since;
    final muted = TextStyle(fontSize: 15, height: 1.4, color: Graphite.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          day == today ? 'Сегодня' : '${dateLabel(day, now: today)}, ${_weekdays[day.weekday - 1]}',
          style: const TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          active
              ? '${RecapData.time(seconds)}'
                    '${_fillOf(seconds) == _Fill.goal ? ', цель дня выполнена' : ''}'
              : since != null && day.isBefore(since)
              ? 'Минуты считаются с ${dateLabel(since, now: today)}'
              : day == today
              ? 'Сегодня ещё не читали'
              : 'В этот день не читали',
          style: muted,
        ),
        const SizedBox(height: 18),
        for (final (book, time) in rows)
          _BookRow(
            book: book,
            done: done.contains(book.id) ? 1 : data.done[book.id] ?? 0,
            text: [
              if (time.read >= 60) 'читали ${RecapData.time(time.read)}',
              if (time.listen >= 60) 'слушали ${RecapData.time(time.listen)}',
              if (done.contains(book.id)) 'дочитана',
            ].join(', '),
          ),
        if (seconds - known >= ReadingDays.minimum)
          Text(
            books.isEmpty
                ? 'С какой книгой, не записано.'
                : 'Ещё ${RecapData.time(seconds - known)}: с какой книгой, не записано.',
            style: muted,
          ),
      ],
    );
  }
}

class _BookRow extends StatelessWidget {
  const _BookRow({required this.book, required this.done, required this.text});

  final Book book;
  final double done;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${book.title}${text.isEmpty ? '' : ': $text'}',
    hint: 'Открыть статистику книги',
    onTap: () => showBookStats(context, book),
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showBookStats(context, book),
      child: Padding(
        // Сверху место для закладки, которая торчит над обложкой.
        padding: const EdgeInsets.only(top: 12, bottom: 12),
        child: Row(
          spacing: 16,
          children: [
            SizedBox(
              width: 46,
              child: BookCover(book: book, radius: 6, titleSize: 6, done: done),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w600),
                  ),
                  if (text.isNotEmpty)
                    Text(text, style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
                ],
              ),
            ),
            LineIcon(Icons24.forward, size: 20, color: Graphite.textMuted),
          ],
        ),
      ),
    ),
  );
}
