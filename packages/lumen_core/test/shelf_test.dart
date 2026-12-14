import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  const shelf = Shelf(
    id: 's',
    name: 'Классика',
    items: [ShelfItem.book('a'), ShelfItem.decor(Decor.plant), ShelfItem.book('b')],
  );

  test('книга кладётся в конец один раз и убирается', () {
    expect(shelf.withBook('c').bookIds, ['a', 'b', 'c']);
    expect(shelf.withBook('a').items, shelf.items);
    expect(shelf.withoutBook('a').bookIds, ['b']);
  });

  test('перестановка вперёд и назад', () {
    expect(shelf.moved(0, 3).items.first, const ShelfItem.decor(Decor.plant));
    expect(shelf.moved(0, 3).bookIds, ['b', 'a']);
    expect(shelf.moved(2, 0).bookIds, ['b', 'a']);
  });

  test('полка по правилу: книги из правила, предметы на своих местах', () {
    const rule = Shelf(
      id: 'r',
      name: 'Прочитано',
      rule: ShelfRule.finished,
      items: [
        ShelfItem.decor(Decor.lamp),
        ShelfItem.book('x', front: true),
        ShelfItem.book('gone'),
      ],
    );
    expect(rule.shown(['x', 'y']), const [
      ShelfItem.decor(Decor.lamp),
      ShelfItem.book('x', front: true),
      ShelfItem.book('y'),
    ]);
  });

  test('предметы открываются за дни чтения, гирлянда — зимой', () {
    final winter = DateTime(2026, 12, 14);
    final summer = DateTime(2026, 7, 1);
    expect(Decor.cat.available(readingDays: 2, today: winter), isFalse);
    expect(Decor.cat.available(readingDays: 3, today: winter), isTrue);
    expect(Decor.garland.available(readingDays: 0, today: winter), isTrue);
    expect(Decor.garland.available(readingDays: 99, today: summer), isFalse);
  });

  test('дни подряд: сегодня ещё не читали — серия со вчера', () {
    final days = ReadingDays({
      '2026-12-10': 600,
      '2026-12-11': 30, // меньше минуты — не считается
      '2026-12-12': 120,
      '2026-12-13': 900,
    });
    expect(days.streak(DateTime(2026, 12, 14, 9)), 2);
    expect(days.streak(DateTime(2026, 12, 13, 22)), 2);
    expect(days.total, 3);
    expect(days.minutesOn(DateTime(2026, 12, 13)), 15);
    expect(ReadingDays.key(DateTime(2026, 3, 5)), '2026-03-05');
  });
}
