import 'dart:async';
import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'book_cover.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// Значок «Статистика книги» (три столбика).
const statsIcon = 'M5 20v-8M12 20V5M19 20v-5';

/// «Статистика книги» (Брэд, 17.12.2026): сколько прочитано, сколько времени
/// читали и слушали, сколько осталось, дни и заходы, две недели столбиками.
Future<void> showBookStats(BuildContext context, Book book) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => BookStatsScreen(book: book),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .03),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );

class BookStatsScreen extends StatefulWidget {
  const BookStatsScreen({super.key, required this.book});

  final Book book;

  @override
  State<BookStatsScreen> createState() => _BookStatsScreenState();
}

class _BookStatsScreenState extends State<BookStatsScreen> {
  Future<(BookStats, BookInfo)>? _load;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _read();
  }

  Future<(BookStats, BookInfo)> _read() async {
    final store = LibraryScope.of(context).store;
    final full = await store.book(widget.book.id);
    final days = await store.bookDays(widget.book.id);
    final progress = await store.progress(widget.book.id);
    final info = (await store.watchInfos().first)[widget.book.id] ?? BookInfo.none;
    return (
      BookStats(
        days: days,
        progress: progress,
        chapterLengths: [for (final c in full?.chapters ?? const <Chapter>[]) c.text.length],
        today: DateTime.now(),
      ),
      info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + TabPage.windowBar + 12;
    return Scaffold(
      backgroundColor: Graphite.background,
      body: FutureBuilder(
        future: _load,
        builder: (context, snapshot) {
          final data = snapshot.data;
          return LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 900;
              final header = Row(
                spacing: 10,
                children: [
                  GlassIconButton(
                    icon: Icons24.back,
                    label: 'Назад',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Expanded(
                    child: Text(
                      'Статистика книги',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Graphite.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              );
              final body = data == null
                  ? const SizedBox(height: 200)
                  : _StatsBody(stats: data.$1, info: data.$2);
              final pad = EdgeInsets.fromLTRB(20, 0, 20, media.padding.bottom + 32);
              if (!wide) {
                return ListView(
                  padding: EdgeInsets.fromLTRB(20, top, 20, media.padding.bottom + 32),
                  children: [
                    header,
                    const SizedBox(height: 16),
                    _Head(book: widget.book),
                    const SizedBox(height: 18),
                    body,
                  ],
                );
              }
              return Padding(
                padding: EdgeInsets.only(top: top),
                child: Column(
                  children: [
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: header),
                    const SizedBox(height: 18),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1000),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 32,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: 20),
                                child: SizedBox(
                                  width: 240,
                                  child: _Head(book: widget.book, big: true),
                                ),
                              ),
                              Expanded(
                                child: ListView(padding: pad.copyWith(left: 0), children: [body]),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Обложка, название и автор: слева в строку на телефоне, столбиком на компьютере.
class _Head extends StatelessWidget {
  const _Head({required this.book, this.big = false});

  final Book book;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final cover = SizedBox(
      width: big ? 240 : 70,
      height: big ? 360 : 105,
      child: FittedBox(
        child: SizedBox(
          width: 200,
          height: 300,
          child: BookCover(book: book, radius: 10, titleSize: 18),
        ),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          book.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.15),
        ),
        if (book.author != null)
          Text(
            book.author!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: Graphite.textMuted),
          ),
      ],
    );
    if (big) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [cover, text],
      );
    }
    return Row(
      spacing: 16,
      children: [
        cover,
        Expanded(child: text),
      ],
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.stats, required this.info});

  final BookStats stats;
  final BookInfo info;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final percent = (s.fraction * 100).floor();
    final chapters = s.chapterLengths.length;
    final forecast = s.forecast;
    final remainingLine = s.finished
        ? 'Книга дочитана'
        : s.fraction <= 0
        ? 'Ещё не начинали · вся книга ≈ ${durationLabel(s.remaining)}'
        : [
            'Осталось ≈ ${durationLabel(s.remaining)}'
                '${s.charsPerMinute == null ? '' : ' в вашем темпе'}',
            if (forecast != null) 'дочитаете к ${dateLabel(forecast)}',
          ].join(' · ');
    // Дата, вписанная пользователем, точнее: время считается только с этого обновления.
    final started = info.started != null
        ? looseDateLabel(info.started!)
        : s.firstDay == null
        ? null
        : dateLabel(s.firstDay!);
    final last = s.lastAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$percent%',
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  if (s.chapter != null && chapters > 0)
                    Text(
                      'глава ${math.min(s.chapter!, chapters)} из $chapters',
                      style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: s.fraction,
                  minHeight: 6,
                  backgroundColor: Graphite.track,
                  color: Graphite.amber,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                remainingLine,
                style: const TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          child: _Figure(
            value: s.totalSeconds == 0
                ? 'Пока нет'
                : durationLabel(Duration(seconds: s.totalSeconds)),
            label: s.totalSeconds == 0
                ? 'время с книгой считается с этого обновления'
                : 'всего с книгой',
          ),
        ),
        const SizedBox(height: 10),
        _Pair(
          _Figure(
            value: durationLabel(Duration(seconds: s.readSeconds)),
            label: 'читали глазами',
          ),
          _Figure(
            value: durationLabel(Duration(seconds: s.listenSeconds)),
            label: 'слушали',
          ),
        ),
        const SizedBox(height: 10),
        _Pair(
          _Figure(
            value: plural(s.activeDays.length, 'день', 'дня', 'дней'),
            label: s.streak > 1 ? 'с книгой · ${s.streak} подряд' : 'с книгой',
          ),
          _Figure(
            value: '${s.sessions}',
            label: s.sessions == 0
                ? 'заходов'
                : '${plural(s.sessions, 'заход', 'захода', 'заходов', number: false)}'
                      ' · в среднем ${durationLabel(Duration(seconds: s.averageSession))}',
          ),
        ),
        const _Section('Последние две недели'),
        _Chart(days: s.lastDays(14)),
        const _Section('Подробнее'),
        _Card(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, (k, v)) in <(String, String)>[
                if (started != null) ('Начали', started),
                if (info.finished case final f?) ('Дочитали', looseDateLabel(f)),
                if (last != null) ('Последний раз', whenLabel(last, s.today)),
                if (s.longestSession > 0)
                  ('Самый долгий заход', durationLabel(Duration(seconds: s.longestSession))),
                if (s.charsPerMinute case final pace? when pace * 60 >= BookStats.charsPerPage)
                  ('Ваш темп', '≈ ${pace * 60 ~/ BookStats.charsPerPage} стр. в час'),
                ('Объём', '≈ ${s.pages} стр. · ${chaptersLabel(chapters)}'),
                if (info.quotes.isNotEmpty) ('Цитат сохранено', '${info.quotes.length}'),
                if (info.rating case final r?) ('Оценка', '${_num(r)} из 10'),
              ].indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: Graphite.hairlineBorder),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    spacing: 12,
                    children: [
                      Text(k, style: const TextStyle(fontSize: 15)),
                      Expanded(
                        child: Text(
                          v,
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 15, color: Graphite.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Graphite.glassFillStrong,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Graphite.glassBorder),
    ),
    child: child,
  );
}

class _Pair extends StatelessWidget {
  const _Pair(this.a, this.b);

  final Widget a;
  final Widget b;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Expanded(child: _Card(child: a)),
        Expanded(child: _Card(child: b)),
      ],
    ),
  );
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 2,
    children: [
      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      Text(label, style: const TextStyle(fontSize: 12, height: 1.3, color: Graphite.textMuted)),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
  );
}

/// Две недели столбиками: светлое — читали, серое — слушали.
class _Chart extends StatelessWidget {
  const _Chart({required this.days});

  final List<(DateTime, BookDay)> days;

  static const _listen = Color(0xFF6E6E7A);

  @override
  Widget build(BuildContext context) {
    final most = days.fold(0, (m, d) => math.max(m, d.$2.total));
    Widget legend(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        Text(t, style: const TextStyle(fontSize: 12, color: Graphite.textMuted)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Card(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
          child: Column(
            children: [
              SizedBox(
                height: 90,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 4,
                  children: [
                    for (final (day, d) in days)
                      Expanded(
                        child: Tooltip(
                          message:
                              '${dateLabel(day)}: ${d.total == 0 ? 'нет' : durationLabel(Duration(seconds: d.total))}',
                          child: LayoutBuilder(
                            builder: (context, c) {
                              double h(int v) => most == 0 ? 0 : c.maxHeight * v / most;
                              return Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (d.total == 0)
                                    Container(
                                      height: 2,
                                      decoration: BoxDecoration(
                                        color: Graphite.track,
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                    )
                                  else ...[
                                    Container(
                                      height: h(d.read),
                                      decoration: BoxDecoration(
                                        color: Graphite.text,
                                        borderRadius: BorderRadius.vertical(
                                          top: const Radius.circular(2),
                                          bottom: Radius.circular(d.listen == 0 ? 2 : 0),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      height: h(d.listen),
                                      decoration: BoxDecoration(
                                        color: _listen,
                                        borderRadius: BorderRadius.vertical(
                                          bottom: const Radius.circular(2),
                                          top: Radius.circular(d.read == 0 ? 2 : 0),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    _short(days.first.$1),
                    style: const TextStyle(fontSize: 11, color: Graphite.textFaint),
                  ),
                  const Spacer(),
                  const Text('сегодня', style: TextStyle(fontSize: 11, color: Graphite.textFaint)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 16, children: [legend(Graphite.text, 'Читали'), legend(_listen, 'Слушали')]),
      ],
    );
  }

  static String _short(DateTime d) => '${d.day} ${_months[d.month - 1]}';
}

const _months = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

/// «6 ч 40 мин», «25 мин», «< 1 мин».
String durationLabel(Duration d) {
  final minutes = (d.inSeconds / 60).round();
  if (d.inSeconds == 0) return '0 мин';
  if (minutes < 1) return '< 1 мин';
  if (minutes < 60) return '$minutes мин';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours ч' : '$hours ч $rest мин';
}

/// «2 декабря», с годом — если не этот год.
String dateLabel(DateTime d, {DateTime? now}) {
  final year = (now ?? DateTime.now()).year;
  return '${d.day} ${_months[d.month - 1]}${d.year == year ? '' : ' ${d.year}'}';
}

/// Дата, которую пользователь вписал сам: день может быть не указан.
String looseDateLabel(LooseDate d) => d.day == null
    ? '${const ['январь', 'февраль', 'март', 'апрель', 'май', 'июнь', 'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь'][d.month - 1]} ${d.year}'
    : dateLabel(DateTime(d.year, d.month, d.day!));

/// «сегодня, 22:40», «вчера, 9:05», «3 декабря».
String whenLabel(DateTime t, DateTime today) {
  final day = DateTime(t.year, t.month, t.day);
  final now = DateTime(today.year, today.month, today.day);
  final time = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  final diff = now.difference(day).inDays;
  if (diff == 0) return 'сегодня, $time';
  if (diff == 1) return 'вчера, $time';
  return dateLabel(t);
}

/// «1 день», «3 дня», «11 дней»; [number] = false — только слово.
String plural(int n, String one, String few, String many, {bool number = true}) {
  final m10 = n % 10;
  final m100 = n % 100;
  final word = m10 == 1 && m100 != 11
      ? one
      : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? few : many);
  return number ? '$n $word' : word;
}
