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

  test('книги добавляются в готовую группу и убираются из неё по одной', () {
    const g = ShelfGroup(id: 'g', name: 'Пушкин', style: PlaqueStyle.wood);
    const shelf = Shelf(
      id: 's',
      name: 'Полка',
      items: [
        ShelfItem.book('a'),
        ShelfItem.book('b', group: 'g'),
        ShelfItem.decor(Decor.lamp, group: 'g'),
        ShelfItem.book('c', group: 'g'),
        ShelfItem.book('d'),
      ],
      groups: [g],
    );
    expect(shelf.groupBookIds('g'), ['b', 'c']);

    // «a» стоит на полке, «x» — только в библиотеке: обе встают в конец группы.
    final added = shelf.withGroupBooks('g', {'b', 'c', 'a', 'x'});
    expect(added.items.map((i) => '${i.bookId ?? 'lamp'}:${i.group}'), [
      'b:g',
      'lamp:g',
      'c:g',
      'a:g',
      'x:g',
      'd:null',
    ]);

    // Одна книга выходит из группы и остаётся на полке сразу за ней.
    final out = added.outOfGroup('c');
    expect(out.items.map((i) => '${i.bookId ?? 'lamp'}:${i.group}'), [
      'b:g',
      'lamp:g',
      'a:g',
      'x:g',
      'c:null',
      'd:null',
    ]);
    expect(out.groups, [g]);
    expect(out.outOfGroup('d'), same(out));

    // Без вещей группа пропадает, книги остаются на полке.
    final bare = const Shelf(
      id: 's',
      name: 'Полка',
      items: [ShelfItem.book('b', group: 'g')],
      groups: [g],
    ).outOfGroup('b');
    expect(bare.items, const [ShelfItem.book('b')]);
    expect(bare.groups, isEmpty);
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

  test('фигурка: обрезка, рамка и ширина', () {
    const f = Figure(
      picture: 'a.jpg',
      aspect: 1.5,
      size: .5,
      crop: [.25, 0, .75, 1],
      frame: FigureFrame(style: FrameStyle.own, picture: 'f.png', width: .5, edge: .2),
    );
    expect(Figure.fromJson(f.toJson()), f);
    // Из горизонтального фото — вертикальное: видна половина ширины.
    expect(f.shownAspect, closeTo(.75, 1e-9));
    final b = f.frame!.border(100);
    expect(f.widthFor(100), closeTo((100 - 2 * b) * .75 + 2 * b, 1e-9));
    expect(f.pictures, {'a.jpg', 'f.png'});
    expect(f.copyWith(clearCrop: true).shownAspect, 1.5);
    expect(f.copyWith(clearFrame: true).widthFor(100), closeTo(75, 1e-9));
    // Старые фигурки (без обрезки и рамки) читаются как раньше.
    expect(
      Figure.fromJson({'pic': 'b.png', 'aspect': 2, 'size': .3}),
      const Figure(picture: 'b.png', aspect: 2, size: .3),
    );
  });

  test('украшения на краю полки: слои, замена, старая гирлянда', () {
    final a = ShelfHang.create('a', HangKind.lights);
    final b = ShelfHang.create('b', HangKind.pot, row: 0);
    var shelf = const Shelf(id: 's', name: 'S').withHang(a).withHang(b);
    expect([for (final h in shelf.hangs) h.id], ['a', 'b']);
    shelf = shelf.withHang(a.copyWith(sag: .9, color: 0xFF00FF00));
    expect([for (final h in shelf.hangs) h.id], ['a', 'b']);
    expect(shelf.hangs.first.sag, .9);
    expect(ShelfHang.fromJson(shelf.hangs.first.toJson()), shelf.hangs.first);
    expect(shelf.withoutHang('a').hangs, [b]);
    expect(ShelfHang.fromJson({'id': 'x', 'kind': 'unknown'}), isNull);

    const old = Shelf(
      id: 's',
      name: 'S',
      items: [ShelfItem.book('1'), ShelfItem.decor(Decor.garland), ShelfItem.decor(Decor.cat)],
    );
    final hung = old.hungGarlands();
    expect(hung.items, const [ShelfItem.book('1'), ShelfItem.decor(Decor.cat)]);
    expect(hung.hangs.single.kind, HangKind.lights);
    expect(hung.hangs.single.row, -1);
    expect(identical(hung.hungGarlands(), hung), isTrue);
    expect(HangKind.snow.available(DateTime(2027, 7)), isFalse);
    expect(HangKind.lights.available(DateTime(2027, 7)), isTrue);
  });

  test('своё украшение поверх полки: слои, замена, запись', () {
    const a = ShelfToy(
      id: 'a',
      figure: Figure(picture: 'a.png', aspect: .8),
      book: '1',
      dx: .2,
      dy: -1.1,
      row: 1,
      x: .4,
      y: -.3,
    );
    const b = ShelfToy(
      id: 'b',
      figure: Figure(picture: 'b.png'),
    );
    var shelf = const Shelf(id: 's', name: 'S').withToy(a).withToy(b);
    shelf = shelf.withToy(a.copyWith(size: 9, tilt: -500, flip: true));
    expect([for (final t in shelf.toys) t.id], ['a', 'b']);
    // Размер и наклон — в разумных пределах, место осталось.
    expect(shelf.toys.first.size, ShelfToy.sizeMax);
    expect(shelf.toys.first.tilt, -ShelfToy.tiltMax);
    expect((shelf.toys.first.book, shelf.toys.first.dy), ('1', -1.1));
    expect(ShelfToy.fromJson(shelf.toys.first.toJson()), shelf.toys.first);
    expect(shelf.pictures, {'a.png', 'b.png'});
    expect(shelf.withoutToy('a').toys, [b]);
    expect(ShelfToy.fromJson({'id': 'x'}), isNull);
  });

  group('общая полка', () {
    Book book(String id, int day) =>
        Book(id: id, title: id, chapters: const [], addedAt: DateTime(2026, 12, day));
    final books = [book('new', 9), book('mid', 5), book('a', 1), book('b', 2)];
    const first = Shelf(
      id: 's2',
      name: 'Первая',
      wood: ShelfWood.oak,
      onHome: true,
      items: [
        ShelfItem.book('b', front: true, group: 'g'),
        ShelfItem.decor(Decor.cat),
      ],
      groups: [ShelfGroup(id: 'g', name: 'Группа')],
      hangs: [ShelfHang(id: 'h', kind: HangKind.ivy, row: 0, x: 0, length: 1)],
    );
    const second = Shelf(
      id: 's1',
      name: 'Вторая',
      items: [ShelfItem.book('a'), ShelfItem.book('b')],
    );

    test('собирается из прежних полок: каждая книга один раз, групп нет, новые в конце', () {
      final shelf = Shelf.common(const [second, first], books);
      expect(shelf.id, Shelf.commonId);
      expect(shelf.items, const [
        ShelfItem.book('b', front: true),
        ShelfItem.decor(Decor.cat),
        ShelfItem.book('a'),
        ShelfItem.book('mid'),
        ShelfItem.book('new'),
      ]);
      expect(shelf.groups, isEmpty);
      expect(shelf.wood, ShelfWood.oak);
      expect(shelf.hangs, first.hangs);
    });

    test('сохранённая главнее прежних; новая книга встаёт в конец', () {
      const saved = Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [ShelfItem.book('mid'), ShelfItem.book('a'), ShelfItem.book('b')],
      );
      expect(Shelf.common(const [first, saved], books).bookIds, ['mid', 'a', 'b', 'new']);
    });

    test('без полок и книг пустая', () => expect(Shelf.common(const [], const []).items, isEmpty));
  });

  test('книгу ставят корешком, обложкой и кладут на бок', () {
    const shelf = Shelf(
      id: 's',
      name: 'П',
      items: [ShelfItem.book('a', group: 'g')],
    );
    for (final pose in BookPose.values) {
      final item = shelf.posed(0, pose).items.single;
      expect(item.pose, pose);
      expect((item.bookId, item.group), ('a', 'g'));
    }
    expect(BookPose.spine.next.next.next, BookPose.spine);
  });

  test('вещи переезжают вместе и в своём порядке', () {
    final shelf = Shelf(
      id: 's',
      name: 'П',
      items: [for (final id in 'abcde'.split('')) ShelfItem.book(id)],
    );
    expect(shelf.movedAll({1, 3}, 5).bookIds, ['a', 'c', 'e', 'b', 'd']);
    expect(shelf.movedAll({1, 3}, 0).bookIds, ['b', 'd', 'a', 'c', 'e']);
    expect(shelf.movedAll({1, 3}, 2).bookIds, ['a', 'b', 'd', 'c', 'e']);
    expect(shelf.movedAll({2}, 2).bookIds, shelf.bookIds);
  });

  test('пустое место: ширину меняют, уже книги не сделать', () {
    const shelf = Shelf(
      id: 's',
      name: 'Полка',
      items: [ShelfItem.book('a'), ShelfItem.gap(.4), ShelfItem.book('b')],
    );
    expect(shelf.withGap(1, 2).items[1], const ShelfItem.gap(2));
    expect(shelf.withGap(1, 0).items[1].gap, ShelfItem.gapMin);
    expect(shelf.withGap(0, 2).items, shelf.items);
    expect(shelf.withGap(3, 2).items, shelf.items);
    expect(shelf.items[1].inGroup('g').inGroup(null), shelf.items[1]);
  });
}
