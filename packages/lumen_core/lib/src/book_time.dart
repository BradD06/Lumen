import 'dart:math' as math;

import 'reading_progress.dart';
import 'shelf.dart';

/// Время с одной книгой за один день: сколько читали глазами, сколько слушали,
/// сколько раз садились за неё и самый долгий заход.
final class BookDay {
  const BookDay({
    this.read = 0,
    this.listen = 0,
    this.sessions = 0,
    this.longest = 0,
    this.lastAt,
    this.current = 0,
  });

  static const empty = BookDay();

  /// Перерыв дольше этого — новый заход.
  static const sessionGap = Duration(minutes: 10);

  /// Секунды чтения глазами.
  final int read;

  /// Секунды слушания.
  final int listen;

  /// Сколько раз брались за книгу в этот день.
  final int sessions;

  /// Самый долгий заход, секунды.
  final int longest;

  /// Когда в последний раз добавили время (мс от 1970).
  final int? lastAt;

  /// Сколько длится текущий заход; только на этом устройстве, в облако не идёт.
  final int current;

  int get total => read + listen;

  /// Добавить [seconds], закончившиеся в [now]: перерыв дольше [sessionGap] начинает новый заход.
  BookDay add(DateTime now, int seconds, {bool listening = false}) {
    if (seconds <= 0) return this;
    final end = now.millisecondsSinceEpoch;
    final start = end - seconds * 1000;
    final last = lastAt;
    final fresh = last == null || start - last > sessionGap.inMilliseconds;
    final run = fresh ? seconds : current + seconds;
    return BookDay(
      read: read + (listening ? 0 : seconds),
      listen: listen + (listening ? seconds : 0),
      sessions: sessions + (fresh ? 1 : 0),
      longest: math.max(longest, run),
      lastAt: last == null ? end : math.max(last, end),
      current: run,
    );
  }

  /// Сумма двух устройств: секунды и заходы складываются, самый долгий — больший.
  BookDay plus(BookDay other) => BookDay(
    read: read + other.read,
    listen: listen + other.listen,
    sessions: sessions + other.sessions,
    longest: math.max(longest, other.longest),
    lastAt: switch ((lastAt, other.lastAt)) {
      (final a?, final b?) => math.max(a, b),
      (final a, final b) => a ?? b,
    },
    current: current,
  );

  /// Своя доля этого устройства, если [others] — сумма остальных.
  BookDay minus(BookDay others) => BookDay(
    read: math.max(0, read - others.read),
    listen: math.max(0, listen - others.listen),
    sessions: math.max(0, sessions - others.sessions),
    longest: longest,
    lastAt: lastAt,
  );

  /// Те же числа, что в облаке ([synced]), но текущий заход — свой.
  BookDay withTotals(BookDay synced) => BookDay(
    read: synced.read,
    listen: synced.listen,
    sessions: synced.sessions,
    longest: synced.longest,
    lastAt: synced.lastAt,
    current: current,
  );

  bool sameTotals(BookDay o) =>
      read == o.read &&
      listen == o.listen &&
      sessions == o.sessions &&
      longest == o.longest &&
      lastAt == o.lastAt;

  bool get isEmpty => total == 0 && sessions == 0;

  Map<String, Object?> toJson() => {
    if (read > 0) 'r': read,
    if (listen > 0) 'l': listen,
    if (sessions > 0) 's': sessions,
    if (longest > 0) 'm': longest,
    't': ?lastAt,
  };

  /// Для своей базы: вместе с текущим заходом.
  Map<String, Object?> toLocalJson() => {...toJson(), if (current > 0) 'c': current};

  factory BookDay.fromJson(Map<Object?, Object?> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return BookDay(
      read: n('r'),
      listen: n('l'),
      sessions: n('s'),
      longest: n('m'),
      lastAt: (j['t'] as num?)?.toInt(),
      current: n('c'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BookDay && sameTotals(other) && other.current == current;

  @override
  int get hashCode => Object.hash(read, listen, sessions, longest, lastAt, current);

  @override
  String toString() => 'BookDay(r $read, l $listen, s $sessions, m $longest)';
}

/// «Статистика книги»: всё, что можно сказать о чтении одной книги.
final class BookStats {
  BookStats({
    required Map<String, BookDay> days,
    required this.progress,
    required this.chapterLengths,
    required this.today,
  }) : days = Map.unmodifiable(days);

  /// День `ГГГГ-ММ-ДД` → время с книгой.
  final Map<String, BookDay> days;
  final ReadingProgress progress;

  /// Длина текста глав в знаках.
  final List<int> chapterLengths;
  final DateTime today;

  /// Знаков в странице бумажной книги (для «≈ страниц»).
  static const charsPerPage = 1800;

  /// Темп по умолчанию, пока своего нет: столько знаков в минуту читает голос.
  static const defaultCharsPerMinute = 900;

  Iterable<BookDay> get _all => days.values;

  int get readSeconds => _all.fold(0, (s, d) => s + d.read);
  int get listenSeconds => _all.fold(0, (s, d) => s + d.listen);
  int get totalSeconds => readSeconds + listenSeconds;
  int get sessions => _all.fold(0, (s, d) => s + d.sessions);
  int get longestSession => _all.fold(0, (s, d) => math.max(s, d.longest));

  /// Средний заход, секунды; 0 — заходов не было.
  int get averageSession => sessions == 0 ? 0 : totalSeconds ~/ sessions;

  /// Дни, когда с книгой провели хотя бы минуту.
  List<String> get activeDays => [
    for (final MapEntry(:key, :value) in days.entries)
      if (value.total >= ReadingDays.minimum) key,
  ]..sort();

  /// Первый день с книгой; `null` — времени ещё нет.
  DateTime? get firstDay => activeDays.isEmpty ? null : DateTime.parse(activeDays.first);

  /// Когда брались за книгу в последний раз.
  DateTime? get lastAt {
    int? best;
    for (final d in _all) {
      if (d.lastAt case final t? when best == null || t > best) best = t;
    }
    return best == null ? null : DateTime.fromMillisecondsSinceEpoch(best);
  }

  /// Дней подряд с книгой до сегодня (сегодня ещё нет — со вчера).
  int get streak {
    bool on(DateTime d) => (days[ReadingDays.key(d)]?.total ?? 0) >= ReadingDays.minimum;
    var day = DateTime(today.year, today.month, today.day);
    if (!on(day)) day = DateTime(day.year, day.month, day.day - 1);
    var n = 0;
    while (on(day)) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }

  /// Последние [count] дней по порядку, сегодня последним.
  List<(DateTime, BookDay)> lastDays(int count) => [
    for (var i = count - 1; i >= 0; i--)
      () {
        final d = DateTime(today.year, today.month, today.day - i);
        return (d, days[ReadingDays.key(d)] ?? BookDay.empty);
      }(),
  ];

  int get characters => chapterLengths.fold(0, (s, n) => s + n);

  /// Примерно страниц в бумажной книге.
  int get pages => math.max(1, (characters / charsPerPage).round());

  /// Прочитанная доля книги, от 0 до 1.
  double get fraction => progress.ofBook(chapterLengths);

  bool get finished => chapterLengths.isNotEmpty && progress.finished(chapterLengths.length - 1);

  /// Глава, где остановились (с единицы); `null` — книгу не открывали.
  int? get chapter => progress.current == null ? null : progress.current! + 1;

  /// Знаков в минуту в своём темпе; `null` — данных мало (меньше 5 минут).
  int? get charsPerMinute {
    if (totalSeconds < 300) return null;
    final done = characters * fraction;
    if (done < 500) return null;
    return (done / (totalSeconds / 60)).round();
  }

  /// Сколько ещё времени до конца книги в своём темпе (или в темпе голоса).
  Duration get remaining {
    final left = characters * (1 - fraction);
    final pace = charsPerMinute ?? defaultCharsPerMinute;
    return Duration(seconds: (left / pace * 60).round());
  }

  /// Когда дочитаете, если читать как обычно (средняя минута в день с книгой);
  /// `null` — книга дочитана или данных нет.
  DateTime? get forecast {
    if (finished || fraction <= 0) return null;
    final active = activeDays;
    if (active.isEmpty || charsPerMinute == null) return null;
    final perDay = totalSeconds / active.length;
    if (perDay <= 0) return null;
    final daysLeft = (remaining.inSeconds / perDay).ceil();
    return DateTime(today.year, today.month, today.day + math.max(daysLeft, 1));
  }
}
