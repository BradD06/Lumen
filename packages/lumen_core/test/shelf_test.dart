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

  test('группа: книги встают подряд, двигаются целиком, распускаются', () {
    const shelf = Shelf(
      id: 's',
      name: 'Полка',
      items: [
        ShelfItem.book('a'),
        ShelfItem.book('b'),
        ShelfItem.decor(Decor.lamp),
        ShelfItem.book('c'),
        ShelfItem.book('d'),
      ],
    );
    const g = ShelfGroup(id: 'g', name: 'Пушкин', style: PlaqueStyle.wood);
    final grouped = shelf.grouped({1, 3}, g);
    expect(grouped.items, const [
      ShelfItem.book('a'),
      ShelfItem.book('b', group: 'g'),
      ShelfItem.book('c', group: 'g'),
      ShelfItem.decor(Decor.lamp),
      ShelfItem.book('d'),
    ]);
    expect(grouped.groups, [g]);

    final moved = grouped.movedGroup('g', 5);
    expect(moved.items.map((i) => i.bookId ?? 'lamp'), ['a', 'lamp', 'd', 'b', 'c']);

    // Вынесенная из группы книга выходит из неё; последняя — группа пропадает.
    final out = grouped.moved(1, 0);
    expect(out.items.first, const ShelfItem.book('b'));
    expect(out.groups, [g]);
    expect(out.without(2).groups, isEmpty);

    // Поставленная между книгами группы — входит в неё.
    expect(grouped.moved(4, 2).items[2], const ShelfItem.book('d', group: 'g'));
    expect(grouped.ungrouped('g').items.every((i) => i.group == null), isTrue);
  });

  test('вид книги сохраняется в JSON и обратно', () {
    const look = BookLook(
      cover: CoverSource.picture,
      coverPicture: 'p1.jpg',
      zoom: 1.4,
      alignX: -.2,
      coverCrop: [.1, .2, .7, .8],
      spine: SpineBase.picture,
      binding: SpineBinding.leather,
      emboss: Emboss.gold,
      spineWidth: .7,
      spineOffset: .3,
      spineCrop: [.4, .05, .52, .95],
      spineTurns: 1,
      spineAspect: .11,
      spineHeight: .55,
    );
    expect(BookLook.fromJson(look.toJson()), look);
    expect(look.copyWith(clearSpineCrop: true).spineCrop, isNull);
    expect(look.copyWith(clearCoverCrop: true).coverCrop, isNull);
    expect(look.copyWith(coverCrop: [.1, .2, .7, .9]) == look, isFalse);
    expect(look.spineReset().coverCrop, [.1, .2, .7, .8]);
    expect(look.copyWith(clearSpineHeight: true).spineHeight, isNull);
    expect(BookLook.none.toJson(), isEmpty);
    expect(look.spineSource, 'p1.jpg');
    expect(look.coverReset().cover, CoverSource.file);
    expect(look.coverReset().binding, SpineBinding.leather);
  });
}
