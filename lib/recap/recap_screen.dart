import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_editor_parts.dart' show pickLooseDate;
import '../library/book_look_art.dart';
import '../library/book_stats.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../share/picture_page.dart';
import '../theme/graphite.dart';
import 'recap_art.dart';
import 'recap_data.dart';

/// «Итоги» (Брэд, 28.12.2026): месяц мозаикой из обложек, год полками.
Future<void> showRecap(BuildContext context, {(int year, int month)? month}) =>
    showOver(context, RecapScreen(month: month));

class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key, this.month, this.now});

  /// С какого месяца открыть; `null` — нынешний.
  final (int year, int month)? month;

  /// Сегодня (тесты).
  final DateTime? now;

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  late final DateTime _today = widget.now ?? DateTime.now();
  late (int year, int month) _month = widget.month ?? (_today.year, _today.month);
  late int _year = _month.$1;
  bool _byYear = false;

  BookStore? _store;
  RecapData? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_store != null) return;
    _store = LibraryScope.of(context).store;
    unawaited(_load());
  }

  Future<void> _load() async {
    final data = await RecapData.load(_store!, BookLooksScope.maybeOf(context));
    if (mounted) setState(() => _data = data);
  }

  Recap get _recap =>
      _byYear ? _data!.source.year(_year) : _data!.source.month(_month.$1, _month.$2);

  /// Соседний месяц или год, где что-то есть; `null` — дальше пусто.
  VoidCallback? _go(int by) {
    if (_byYear) {
      final all = _data!.source.years(_today);
      final next = all.elementAtOrNullSafe(all.indexOf(_year) + by);
      return next == null ? null : () => setState(() => _year = next);
    }
    final all = _data!.source.months(_today);
    final next = all.elementAtOrNullSafe(all.indexOf(_month) + by);
    return next == null ? null : () => setState(() => _month = next);
  }

  void _share(Recap recap) => showOver(
    context,
    PicturePage(
      title: 'Итоги картинкой',
      fileName: 'Lumen, ${RecapData.title(recap).toLowerCase()}',
      size: RecapStory.size,
      picture: RecapStory(recap: recap, data: _data!, today: _today),
    ),
  );

  Future<void> _dateOf(Book book) async {
    final picked = await pickLooseDate(context, 'Дочитано', null);
    final date = picked?.$1;
    if (date == null) return;
    final info = (await _store!.watchInfos().first)[book.id] ?? BookInfo.none;
    await _store!.saveInfo(book.id, info.copyWith(finished: date));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + TabPage.windowBar + 12;
    final back = GlassIconButton(
      icon: Icons24.back,
      label: 'Назад',
      onPressed: () => Navigator.of(context).maybePop(),
    );
    final data = _data;
    if (data == null) return ColoredBox(color: Graphite.background);
    final recap = _recap;
    final segments = Segments<bool>(
      big: true,
      values: const [(false, 'Месяц'), (true, 'Год')],
      value: _byYear,
      onChanged: (v) => setState(() {
        _byYear = v;
        if (v) _year = _month.$1;
      }),
    );
    final arrows = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        StepArrow(icon: Icons24.back, label: 'Раньше', onPressed: _go(-1)),
        StepArrow(icon: Icons24.forward, label: 'Позже', onPressed: _go(1)),
      ],
    );
    final title = Text(
      RecapData.title(recap),
      style: const TextStyle(
        fontSize: 34,
        height: 1.1,
        letterSpacing: -.6,
        fontWeight: FontWeight.w800,
      ),
    );
    final picture = recap.isEmpty ? null : () => _share(recap);
    return Scaffold(
      backgroundColor: Graphite.background,
      body: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 900) {
            return ListView(
              padding: EdgeInsets.fromLTRB(48, top + 8, 48, 48),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          spacing: 16,
                          children: [
                            back,
                            Expanded(child: title),
                            SizedBox(width: 230, child: segments),
                            arrows,
                            AccentButton(label: 'Поделиться', onPressed: picture),
                          ],
                        ),
                        const SizedBox(height: 32),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 52,
                          children: [
                            Expanded(
                              flex: 10,
                              child: _Art(recap: recap, data: data, today: _today),
                            ),
                            Expanded(
                              flex: 9,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    RecapData.summary(recap),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  _Figures(recap: recap, data: data),
                                  _Books(recap: recap, data: data, onDate: _dateOf),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return Stack(
            children: [
              ListView(
                padding: EdgeInsets.fromLTRB(20, top, 20, media.padding.bottom + 110),
                children: [
                  Row(
                    spacing: 10,
                    children: [
                      back,
                      const Expanded(
                        child: Text(
                          'Итоги',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 44),
                    ],
                  ),
                  const SizedBox(height: 18),
                  segments,
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 5,
                          children: [
                            FittedBox(fit: BoxFit.scaleDown, child: title),
                            Text(
                              RecapData.summary(recap),
                              style: TextStyle(fontSize: 16, color: Graphite.textMuted),
                            ),
                          ],
                        ),
                      ),
                      arrows,
                    ],
                  ),
                  const SizedBox(height: 22),
                  _Art(recap: recap, data: data, today: _today),
                  const SizedBox(height: 22),
                  _Figures(recap: recap, data: data),
                  _Books(recap: recap, data: data, onDate: _dateOf),
                ],
              ),
              if (picture != null)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: media.padding.bottom + 14,
                  child: AccentButton(label: 'Поделиться картинкой', onPressed: picture),
                ),
            ],
          );
        },
      ),
    );
  }
}

extension _Around<T> on List<T> {
  T? elementAtOrNullSafe(int i) => i < 0 || i >= length ? null : this[i];
}

/// Стрелка к соседнему месяцу или году; дальше пусто — бледная.
class StepArrow extends StatelessWidget {
  const StepArrow({super.key, required this.icon, required this.label, this.onPressed});

  final String icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? .35 : 1,
    child: GlassIconButton(icon: icon, label: label, onPressed: onPressed),
  );
}

/// Мозаика месяца или полки года и подпись, как их читать.
class _Art extends StatelessWidget {
  const _Art({required this.recap, required this.data, required this.today});

  final Recap recap;
  final RecapData data;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final year = recap.month == null;
    final since = data.source.since;
    // Минуты начали считаться посреди этого месяца или года.
    final partial =
        since != null &&
        since.isAfter(recap.days.first.date) &&
        !since.isAfter(recap.days.last.date);
    final note = [
      if (year && recap.activeDays > 0)
        'Корешок — один день в цвет книги: чем выше, тем дольше читали.'
            '${recap.finished.any((f) => f.$2.day != null) ? ' Золотая закладка — книга дочитана.' : ''}'
      else if (!year && recap.days.any((d) => d.active && data.books[d.bookId] != null))
        'День открывает кусочек обложки той книги, с которой вы провели больше времени.',
      if (partial) 'Минуты считаются с ${dateLabel(since, now: since)}.',
      if (recap.hasUnknown) 'Серые дни: читали, но книга не записана.',
    ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (year)
          YearShelves(
            recap: recap,
            data: data,
            today: today,
            rowHeight: MediaQuery.sizeOf(context).width >= 900 ? 48 : 42,
          )
        else
          RecapMosaic(recap: recap, data: data),
        if (note.isNotEmpty)
          Text(note, style: TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted)),
      ],
    );
  }
}

/// Числа месяца или года строками; пустых строк нет.
class _Figures extends StatelessWidget {
  const _Figures({required this.recap, required this.data});

  final Recap recap;
  final RecapData data;

  @override
  Widget build(BuildContext context) {
    final r = recap;
    final top = r.books.isEmpty ? null : data.books[r.books.first.id];
    final rows = [
      if (r.month == null && r.activeDays > 0)
        ('Дней с книгой', '${r.activeDays} из ${r.days.length}'),
      if (r.listenSeconds >= 60) ('Слушали', RecapData.time(r.listenSeconds)),
      if (r.readSeconds >= 60) ('Читали глазами', RecapData.time(r.readSeconds)),
      if (r.streak > 1) ('Дней подряд', streakLabel(r)),
      if (r.month != null && r.longestSession >= 60)
        ('Самый долгий заход', RecapData.time(r.longestSession)),
      if (r.month == null && r.bestMonth != null) ('Лучший месяц', monthNames[r.bestMonth! - 1]),
      if (r.month == null && top != null) ('Больше всего времени', top.title),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Graphite.glassFill,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Graphite.glassRim),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Column(
          children: [
            for (final (i, (label, value)) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: Graphite.line),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: 14,
                  children: [
                    Flexible(
                      flex: 5,
                      child: Text(label, style: TextStyle(fontSize: 16, color: Graphite.textMuted)),
                    ),
                    Flexible(
                      flex: 6,
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Книги месяца строками, дочитанные за год обложками и книги, которым не хватает даты.
class _Books extends StatelessWidget {
  const _Books({required this.recap, required this.data, required this.onDate});

  final Recap recap;
  final RecapData data;
  final void Function(Book book) onDate;

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 30, bottom: 20),
    child: Text(text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
  );

  Widget _cover(Book book, double width, {double? done}) => SizedBox(
    width: width,
    child: BookCover(
      book: book,
      radius: 6,
      titleSize: width * .13,
      done: done ?? data.done[book.id] ?? 0,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Дочитанные без минут (бумажные, до начала счёта) — в том же списке.
    final month = [
      for (final b in recap.books)
        if (data.books[b.id] case final book?) (book, b),
      for (final (id, date) in recap.finished)
        if (!recap.books.any((b) => b.id == id))
          if (data.books[id] case final book?)
            (book, RecapBook(id: id, seconds: 0, days: 0, finished: date)),
    ];
    final done = [for (final (id, _) in recap.finished) ?data.books[id]];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (recap.month != null && month.isNotEmpty) ...[
          _title('Книги месяца'),
          for (final (book, b) in month)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Row(
                spacing: 16,
                children: [
                  _cover(book, 46, done: b.finished == null ? null : 1),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          _about(book, b),
                          style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (b.seconds > 0)
                    Text(
                      RecapData.time(b.seconds),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ),
        ],
        if (recap.month == null && done.isNotEmpty) ...[
          _title('Дочитаны'),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth > 420 ? 6 : 5;
              final width = (box.maxWidth - 14 * (columns - 1)) / columns;
              return Wrap(
                spacing: 14,
                runSpacing: 26,
                children: [
                  for (final book in done)
                    Semantics(
                      label: book.title,
                      excludeSemantics: true,
                      child: _cover(book, width - .01, done: 1),
                    ),
                ],
              );
            },
          ),
        ],
        if (recap.month == null)
          for (final book in data.undated.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Graphite.glassFill,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Graphite.glassRim),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 14, 18),
                  child: Row(
                    spacing: 16,
                    children: [
                      _cover(book, 46, done: 1),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              'Когда вы дочитали «${book.title}»?',
                              style: const TextStyle(
                                fontSize: 16,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'С датой книга попадёт в итоги',
                              style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                            ),
                          ],
                        ),
                      ),
                      GlassIconButton(
                        icon: 'M4 6h16v14H4zM4 10h16M8 3v4M16 3v4',
                        label: 'Указать дату для «${book.title}»',
                        onPressed: () => onDate(book),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  String _about(Book book, RecapBook b) => [
    if (b.days > 0) plural(b.days, 'день', 'дня', 'дней'),
    if (b.finished != null)
      'дочитана'
    else if ((data.done[book.id] ?? 0) case final done when done > 0 && done < 1)
      'пройдено ${(done * 100).floor()}%',
  ].join(', ');
}
