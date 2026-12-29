import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  BookDay listen(int minutes) => BookDay(listen: minutes * 60, sessions: 1, longest: minutes * 60);
  BookDay read(int minutes) => BookDay(read: minutes * 60, sessions: 1, longest: minutes * 60);

  final source = RecapSource(
    days: const ReadingDays({
      '2026-12-14': 1800, // книга ещё не записывалась
      '2026-12-30': 3600,
      '2026-12-31': 600,
      '2027-01-01': 1200,
      '2027-01-02': 30, // меньше минуты — не в счёт
    }),
    books: {
      'a': {'2026-12-30': listen(40), '2026-12-31': read(10)},
      'b': {'2026-12-30': read(20), '2027-01-01': listen(20)},
    },
    finished: {
      'a': const LooseDate(2026, 12, 31),
      'c': const LooseDate(2026, 3),
      'd': const LooseDate(2025, 5, 1),
    },
  );

  test('Месяц: у каждого дня книга, с которой провели больше времени', () {
    final m = source.month(2026, 12);
    expect(m.days, hasLength(31));
    expect(m.days[29].bookId, 'a');
    expect(m.days[13].active, isTrue);
    expect(m.days[13].bookId, isNull);
    expect(m.hasUnknown, isTrue);
    expect(m.totalSeconds, 6000);
    expect(m.activeDays, 3);
    expect(m.listenSeconds, 2400);
    expect(m.readSeconds, 1800);
    expect(m.longestSession, 2400);
    expect(
      (m.streak, m.streakFrom, m.streakTo),
      (2, DateTime(2026, 12, 30), DateTime(2026, 12, 31)),
    );
    expect([for (final b in m.books) (b.id, b.seconds, b.days)], [('a', 3000, 2), ('b', 1200, 1)]);
    expect(m.books.first.finished, const LooseDate(2026, 12, 31));
    expect([for (final f in m.finished) f.$1], ['a']);
  });

  test('Год: 365 дней, лучший месяц, дочитанные по порядку, даже без числа', () {
    final y = source.year(2026);
    expect(y.days, hasLength(365));
    expect(y.bestMonth, 12);
    expect([for (final f in y.finished) f.$1], ['c', 'a']);
    expect(y.ofMonth(2), hasLength(28));
  });

  test('Месяцы и годы, где что-то есть; нынешний есть всегда', () {
    final today = DateTime(2027, 2, 3);
    expect(source.months(today), [(2025, 5), (2026, 3), (2026, 12), (2027, 1), (2027, 2)]);
    expect(source.years(today), [2025, 2026, 2027]);
    expect(source.since, DateTime(2026, 12, 14));
    expect(source.month(2027, 2).isEmpty, isTrue);
    expect(source.month(2027, 2).streakFrom, isNull);
    expect(source.year(2025).bestMonth, isNull);
  });

  test('День: книги по времени и дочитанные в этот день', () {
    final day = source.booksOn(DateTime(2026, 12, 30));
    expect([for (final (id, time) in day) (id, time.total)], [('a', 2400), ('b', 1200)]);
    expect(source.booksOn(DateTime(2026, 12, 14)), isEmpty);
    expect(source.finishedOn(DateTime(2026, 12, 31)), ['a']);
    // У «c» известен только месяц.
    expect(source.finishedOn(DateTime(2026, 3)), isEmpty);
  });

  test('Рекорд дней подряд идёт через границу месяца и года', () {
    expect(source.days.longestStreak, 3);
    expect(ReadingDays.empty.longestStreak, 0);
  });
}
