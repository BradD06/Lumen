import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  test('заходы: перерыв дольше 10 минут начинает новый, самый долгий запоминается', () {
    final t = DateTime(2026, 12, 17, 10);
    var d = BookDay.empty.add(t, 60);
    d = d.add(t.add(const Duration(minutes: 1)), 60);
    d = d.add(t.add(const Duration(minutes: 2)), 60, listening: true);
    expect(d.sessions, 1);
    expect(d.longest, 180);
    d = d.add(t.add(const Duration(minutes: 30)), 30);
    expect(d.sessions, 2);
    expect(d.longest, 180);
    expect(d.read, 150);
    expect(d.listen, 60);
    expect(BookDay.fromJson(d.toLocalJson()), d);
  });

  test('сумма устройств и своя доля', () {
    const mine = BookDay(read: 100, sessions: 1, longest: 100, lastAt: 5);
    const theirs = BookDay(listen: 50, sessions: 2, longest: 40, lastAt: 9);
    final total = mine.plus(theirs);
    expect(total.total, 150);
    expect(total.sessions, 3);
    expect(total.longest, 100);
    expect(total.lastAt, 9);
    final own = total.minus(theirs);
    expect(own.read, 100);
    expect(own.listen, 0);
    expect(own.sessions, 1);
  });

  test('статистика: прочитано, дни подряд, темп и остаток', () {
    final today = DateTime(2026, 12, 17);
    String k(int back) => ReadingDays.key(DateTime(2026, 12, 17 - back));
    final stats = BookStats(
      days: {
        k(0): const BookDay(read: 600, sessions: 1, longest: 600),
        k(1): const BookDay(listen: 1200, sessions: 2, longest: 900),
        k(3): const BookDay(read: 300, sessions: 1, longest: 300),
      },
      progress: const ReadingProgress(chapters: {0: 1, 1: .5}, current: 1),
      chapterLengths: [30000, 30000],
      today: today,
    );
    expect(stats.fraction, closeTo(.75, .001));
    expect(stats.totalSeconds, 2100);
    expect(stats.sessions, 4);
    expect(stats.longestSession, 900);
    expect(stats.streak, 2);
    expect(stats.activeDays.length, 3);
    expect(stats.charsPerMinute, (45000 / 35).round());
    expect(stats.remaining.inMinutes, closeTo(11, 1));
    expect(stats.forecast, isNotNull);
    expect(stats.lastDays(14).length, 14);
    expect(stats.lastDays(14).last.$2.read, 600);
  });
}
