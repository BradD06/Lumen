import 'dart:math' as math;

import 'book_info.dart';
import 'book_time.dart';
import 'shelf.dart';

/// День в «Итогах»: сколько провели с книгами и какая книга заняла больше времени.
final class RecapDay {
  const RecapDay(this.date, this.seconds, this.bookId);

  final DateTime date;
  final int seconds;

  /// `null` — не читали или неизвестно, какую книгу (её удалили; время записано без книги).
  final String? bookId;

  /// День засчитан: хотя бы минута, как в днях подряд.
  bool get active => seconds >= ReadingDays.minimum;
}

/// Книга в «Итогах».
final class RecapBook {
  const RecapBook({required this.id, required this.seconds, required this.days, this.finished});

  final String id;
  final int seconds;

  /// Сколько дней за неё брались.
  final int days;

  /// Дочитана в этом же месяце или году.
  final LooseDate? finished;
}

/// Итоги месяца или года.
final class Recap {
  const Recap._({
    required this.year,
    required this.month,
    required this.days,
    required this.books,
    required this.finished,
    required this.listenSeconds,
    required this.readSeconds,
    required this.longestSession,
    required this.streak,
    required this.streakFrom,
  });

  final int year;

  /// `null` — итоги года.
  final int? month;

  /// Все дни по порядку.
  final List<RecapDay> days;

  /// Книги, с которыми провели время, самая долгая первой.
  final List<RecapBook> books;

  /// Дочитанные за это время, по дате.
  final List<(String id, LooseDate date)> finished;
  final int listenSeconds;
  final int readSeconds;
  final int longestSession;

  /// Самая длинная серия дней подряд внутри месяца или года и с какого дня она шла.
  final int streak;
  final DateTime? streakFrom;

  int get totalSeconds => days.fold(0, (sum, d) => sum + d.seconds);
  int get activeDays => days.where((d) => d.active).length;
  bool get isEmpty => activeDays == 0 && finished.isEmpty;

  /// Последний день самой длинной серии.
  DateTime? get streakTo => streakFrom == null
      ? null
      : DateTime(streakFrom!.year, streakFrom!.month, streakFrom!.day + streak - 1);

  /// Есть дни, когда читали, а книга не записана.
  bool get hasUnknown => days.any((d) => d.active && d.bookId == null);

  /// Дни месяца [m] (для полок года).
  List<RecapDay> ofMonth(int m) => [
    for (final d in days)
      if (d.date.month == m) d,
  ];

  /// Месяц года с самым большим временем; `null` — времени нет.
  int? get bestMonth {
    final sums = List.filled(13, 0);
    for (final d in days) {
      sums[d.date.month] += d.seconds;
    }
    final most = sums.reduce(math.max);
    return most == 0 ? null : sums.indexOf(most);
  }
}

/// Всё, из чего собираются «Итоги»: минуты по дням, время книг и даты «Дочитано».
final class RecapSource {
  const RecapSource({required this.days, required this.books, required this.finished});

  final ReadingDays days;

  /// Книга → день `ГГГГ-ММ-ДД` → время с ней.
  final Map<String, Map<String, BookDay>> books;
  final Map<String, LooseDate> finished;

  Recap month(int year, int month) => _of(year, month);

  Recap year(int year) => _of(year, null);

  Recap _of(int year, int? month) {
    final from = DateTime(year, month ?? 1);
    final to = month == null ? DateTime(year + 1) : DateTime(year, month + 1);
    final days = <RecapDay>[];
    var listen = 0, read = 0, longest = 0;
    final total = <String, (int seconds, int days)>{};
    for (var d = from; d.isBefore(to); d = DateTime(d.year, d.month, d.day + 1)) {
      final key = ReadingDays.key(d);
      String? best;
      var most = 0, known = 0;
      for (final MapEntry(key: id, value: times) in books.entries) {
        final day = times[key];
        if (day == null || day.total == 0) continue;
        known += day.total;
        listen += day.listen;
        read += day.read;
        longest = math.max(longest, day.longest);
        final (seconds, count) = total[id] ?? (0, 0);
        total[id] = (seconds + day.total, count + (day.total >= ReadingDays.minimum ? 1 : 0));
        if (day.total > most) {
          most = day.total;
          best = id;
        }
      }
      final seconds = math.max(this.days.secondsOn(d), known);
      // Больше половины дня прошло без записи о книге: чья это обложка, неизвестно.
      days.add(RecapDay(d, seconds, known * 2 >= seconds ? best : null));
    }

    var streak = 0, run = 0;
    DateTime? start;
    for (final d in days) {
      run = d.active ? run + 1 : 0;
      if (run > streak) {
        streak = run;
        start = DateTime(d.date.year, d.date.month, d.date.day - run + 1);
      }
    }

    bool inside(LooseDate d) => d.year == year && (month == null || d.month == month);
    final done = [
      for (final MapEntry(key: id, value: date) in finished.entries)
        if (inside(date)) (id, date),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final doneAt = {for (final (id, date) in done) id: date};
    return Recap._(
      year: year,
      month: month,
      days: days,
      books: [
        for (final MapEntry(key: id, value: (seconds, count)) in total.entries)
          if (seconds >= ReadingDays.minimum)
            RecapBook(id: id, seconds: seconds, days: count, finished: doneAt[id]),
      ]..sort((a, b) => b.seconds.compareTo(a.seconds)),
      finished: done,
      listenSeconds: listen,
      readSeconds: read,
      longestSession: longest,
      streak: streak,
      streakFrom: start,
    );
  }

  /// Книги одного дня: с которой провели больше времени, та первая; меньше минуты — не в счёт.
  List<(String id, BookDay time)> booksOn(DateTime day) {
    final key = ReadingDays.key(day);
    return [
      for (final MapEntry(key: id, value: times) in books.entries)
        if (times[key] case final time? when time.total >= ReadingDays.minimum) (id, time),
    ]..sort((a, b) => b.$2.total.compareTo(a.$2.total));
  }

  /// Книги, у которых «Дочитано» — этот день.
  List<String> finishedOn(DateTime day) => [
    for (final MapEntry(key: id, value: date) in finished.entries)
      if (date.day != null && date.asDate == DateTime(day.year, day.month, day.day)) id,
  ];

  /// Первый день, с которого считаются минуты; `null` — минут ещё нет.
  DateTime? get since {
    final keys = [
      for (final MapEntry(:key, :value) in days.seconds.entries)
        if (value >= ReadingDays.minimum) key,
    ]..sort();
    return keys.isEmpty ? null : DateTime.parse(keys.first);
  }

  /// Месяцы, за которые есть что показать, по порядку; нынешний есть всегда.
  List<(int year, int month)> months(DateTime today) {
    final all = <(int, int)>{(today.year, today.month)};
    for (final MapEntry(:key, :value) in days.seconds.entries) {
      if (value < ReadingDays.minimum) continue;
      final d = DateTime.parse(key);
      all.add((d.year, d.month));
    }
    for (final date in finished.values) {
      all.add((date.year, date.month));
    }
    return all.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  }

  List<int> years(DateTime today) => {for (final (year, _) in months(today)) year}.toList();
}
