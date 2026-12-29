import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  test('сведения о книге переживают JSON', () {
    const info = BookInfo(
      status: ReadStatus.paused,
      rating: 8.5,
      parts: {RatingPart.plot: 9},
      tags: ['Фэнтези', '# на ночь'],
      year: 2019,
      pages: 412,
      isbn: '978-5',
      series: 'Кедровая гавань',
      seriesNumber: 2,
      formats: {BookFormat.audio, BookFormat.ebook},
      started: LooseDate(2026, 12, 3),
      finished: LooseDate(2026, 12),
      description: 'О чём',
      impressions: 'Хорошо',
      notes: 'Заметка',
      quotes: [Quote(id: 'q', text: 'Цитата', chapter: 1, item: 4)],
      arts: [BookArt(picture: 'a.jpg', title: 'Маяк', aspect: .75)],
      characters: [BookCharacter(id: 'c', name: 'Мэйра', about: 'капитан')],
    );
    final back = BookInfo.fromJson(info.toJson());
    expect(back, info);
    expect(back.pictures, {'a.jpg'});
    expect(back.finished!.text, 'декабрь 2026');
    expect(back.started!.text, '3 дек 2026');
    expect(BookInfo.none.toJson(), isEmpty);
  });

  test('статус сам по месту чтения, пока его не выбрали', () {
    expect(BookInfo.none.statusFor(started: false, finished: false), ReadStatus.want);
    expect(BookInfo.none.statusFor(started: true, finished: false), ReadStatus.reading);
    expect(BookInfo.none.statusFor(started: true, finished: true), ReadStatus.finished);
    expect(
      const BookInfo(status: ReadStatus.dropped).statusFor(started: true, finished: false),
      ReadStatus.dropped,
    );
  });

  group('Один мир', () {
    final infos = {
      'h1': const BookInfo(series: 'Хроники', seriesNumber: 1),
      'h2': const BookInfo(series: 'хроники ', seriesNumber: 2),
      'g2': const BookInfo(series: 'Гавань', seriesNumber: 2),
      'g1': const BookInfo(series: 'Гавань', seriesNumber: 1),
    };
    final titles = {
      'h1': 'Х1',
      'h2': 'Х2',
      'g1': 'Г1',
      'g2': 'Г2',
      'tale': 'Сказки',
      'x': 'Другая',
    };
    const world = BookWorld(
      id: 'w',
      title: 'Мир морей',
      parts: [WorldPart.series('Хроники'), WorldPart.series('Гавань'), WorldPart.book('tale')],
    );

    test('порядок: циклы по номерам, потом книга', () {
      expect(world.order(infos, titles), ['h1', 'h2', 'g1', 'g2', 'tale']);
      expect(world.includes('g2', infos['g2']), isTrue);
      expect(world.includes('x', null), isFalse);
      final back = BookWorld.fromJson('w', world.toJson());
      expect(back, world);
    });

    test('книги мира на полке встают подряд под табличкой', () {
      const shelf = Shelf(
        id: 's',
        name: 'Фэнтези',
        items: [
          ShelfItem.book('g2'),
          ShelfItem.book('x'),
          ShelfItem.book('h1'),
          ShelfItem.book('tale', group: 'own'),
        ],
        groups: [ShelfGroup(id: 'own', name: 'Своя')],
      );
      final out = shelf.withWorlds([world], infos, titles);
      expect(out.bookIds, ['h1', 'g2', 'tale', 'x']);
      expect(out.groupBookIds(world.groupId), ['h1', 'g2', 'tale']);
      expect(out.groupById(world.groupId)!.name, 'Мир морей');
      expect(out.groupById('own'), isNull);
      // Мира больше нет — табличка уходит, книги остаются.
      final gone = out.withWorlds(const [], infos, titles);
      expect(gone.groups, isEmpty);
      expect(gone.bookIds, ['h1', 'g2', 'tale', 'x']);
      // Повторно ничего не меняется.
      final again = out.withWorlds([world], infos, titles);
      expect(again.items, out.items);
      expect(again.groups, out.groups);
    });
  });

  group('циклы на полке', () {
    const titles = {'a': 'Яхта', 'b': 'Буря', 'c': 'Волна', 'd': 'Ад', 'x': 'Одна', 'y': 'Другая'};
    const infos = {
      'a': BookInfo(series: 'Море', seriesNumber: 3),
      'b': BookInfo(series: ' море ', seriesNumber: 1),
      'c': BookInfo(series: 'Море', seriesNumber: 1.5),
      'd': BookInfo(series: 'Море'),
      'x': BookInfo(series: 'Горы', seriesNumber: 1),
    };
    const shelf = Shelf(
      id: 's',
      name: 'Полка',
      items: [
        ShelfItem.book('y'),
        ShelfItem.book('d'),
        ShelfItem.book('a', front: true),
        ShelfItem.decor(Decor.cat),
        ShelfItem.book('x'),
        ShelfItem.book('c'),
        ShelfItem.book('b'),
      ],
    );

    test('книги цикла рядом, по номеру, без номера — в конце; предмет отходит за цикл', () {
      final out = shelf.withCycles(infos, titles);
      expect(out.bookIds, ['y', 'b', 'c', 'a', 'd', 'x']);
      expect(out.items.indexWhere((i) => i.decor == Decor.cat), 5);
      // Как книга повёрнута, не меняется.
      expect(out.items.firstWhere((i) => i.bookId == 'a').front, isTrue);
      expect(out.groups.single.name, 'море');
      expect(out.groupBookIds(out.groups.single.id), ['b', 'c', 'a', 'd']);
      // Повторно ничего не меняется, и на диск группы не попадают.
      final kept = out.withoutGroups();
      expect(kept.withCycles(infos, titles).items, out.items);
      expect(kept.groups, isEmpty);
    });

    test('одна книга цикла — без таблички', () {
      final out = shelf
          .withoutBook('a')
          .withoutBook('b')
          .withoutBook('c')
          .withCycles(infos, titles);
      expect(out.groups, isEmpty);
      expect(out.bookIds, ['y', 'd', 'x']);
    });

    test('цикл внутри мира: порядок мира не сбивается', () {
      const world = BookWorld(
        id: 'w',
        title: 'Мир',
        parts: [WorldPart.book('y'), WorldPart.series('Море')],
      );
      Shelf arrange(Shelf s) =>
          s.withWorlds([world], infos, titles).withCycles(infos, titles).withoutGroups();
      final once = arrange(shelf);
      expect(once.bookIds, ['y', 'b', 'c', 'a', 'd', 'x']);
      expect(arrange(once).items, once.items);
    });
  });

  group('перестановка на полке с мирами', () {
    const titles = {'a1': '1', 'a2': '2', 'b1': '3', 'b2': '4', 'c': '5', 'x': '6', 'y': '7'};
    const infos = {
      'a1': BookInfo(series: 'Звёзды', seriesNumber: 1),
      'a2': BookInfo(series: 'Звёзды', seriesNumber: 2),
      'b1': BookInfo(series: 'Б', seriesNumber: 1),
      'b2': BookInfo(series: 'Б', seriesNumber: 2),
    };
    const a = WorldPart.series('Звезды'), b = WorldPart.series('Б'), c = WorldPart.book('c');
    const gone = WorldPart.series('Нет на полке');
    const world = BookWorld(id: 'w', title: 'Мир', parts: [a, gone, b, c]);
    final shelf = Shelf(
      id: 's',
      name: 'Полка',
      items: [
        for (final id in ['x', 'a1', 'a2', 'b1', 'b2', 'c', 'y']) ShelfItem.book(id),
      ],
    );
    (String, BookWorld?) move(Set<int> what, int to) {
      final (s, w) = shelf.rearranged(what, to, const [world], infos, titles);
      return (s.bookIds.join(' '), w);
    }

    test('внутри мира меняется и его список', () {
      final (order, changed) = move({3, 4}, 1);
      expect(order, 'x b1 b2 a1 a2 c y');
      expect(changed!.parts, [b, gone, a, c]);
      // К концу мира.
      expect(move({1, 2}, 6).$1, 'x b1 b2 c a1 a2 y');
    });

    test('на своё место — ничего не меняется', () {
      expect(move({1, 2}, 1), ('x a1 a2 b1 b2 c y', null));
      expect(move({1, 2}, 3), ('x a1 a2 b1 b2 c y', null));
    });

    test('за пределы мира уезжает весь мир, чужая книга внутрь мира не встаёт', () {
      expect(move({3, 4}, 7), ('x y a1 a2 b1 b2 c', null));
      expect(move({3, 4}, 0), ('a1 a2 b1 b2 c x y', null));
      expect(move({6}, 3), ('x y a1 a2 b1 b2 c', null));
      expect(move({0}, 5), ('a1 a2 b1 b2 c x y', null));
    });

    // Кот внутри цикла, пустое место между циклами, лампа между циклом и книгой мира.
    final decorated = shelf.copyWith(
      items: const [
        ShelfItem.book('x'),
        ShelfItem.book('a1'),
        ShelfItem.decor(Decor.cat),
        ShelfItem.book('a2'),
        ShelfItem.gap(.5),
        ShelfItem.book('b1'),
        ShelfItem.book('b2'),
        ShelfItem.decor(Decor.lamp),
        ShelfItem.book('c'),
        ShelfItem.book('y'),
      ],
    );
    String line(Shelf s) => [for (final i in s.items) i.bookId ?? i.decor?.name ?? 'gap'].join(' ');
    String shift(Set<int> what, int to) =>
        line(decorated.rearranged(what, to, const [world], infos, titles).$1);

    test('предметы и пустые места остаются между книгами мира и цикла', () {
      final same = decorated.withWorlds([world], infos, titles).withCycles(infos, titles);
      expect(line(same), line(decorated));
      // Внутри цикла вещь под его табличкой, между циклами — нет.
      expect(same.items[2].group, same.items[1].group);
      expect(same.items[4].group, isNot(same.items[1].group));
      expect(
        same.withoutGroups().withCycles(infos, titles).items,
        same.withoutGroups().withCycles(infos, titles).items,
      );
    });

    test('циклы мира поменялись местами — вещи между ними остались между ними', () {
      expect(shift({5, 6}, 1), 'x b1 b2 gap a1 cat a2 lamp c y');
      expect(shift({1, 2, 3}, 9), 'x b1 b2 gap c lamp a1 cat a2 y');
    });

    test('вещи мира уезжают вместе с ним, а сами встают куда угодно', () {
      expect(shift({5, 6}, 10), 'x y a1 cat a2 gap b1 b2 lamp c');
      expect(shift({2}, 6), 'x a1 a2 gap b1 cat b2 lamp c y');
      expect(shift({4}, 0), 'gap x a1 cat a2 b1 b2 lamp c y');
      // Чужая книга к предмету внутри мира не встаёт.
      expect(shift({9}, 3), 'x y a1 cat a2 gap b1 b2 lamp c');
    });

    test('номера в цикле поменялись — предмет на том же месте', () {
      final swapped = {...infos, 'a1': const BookInfo(series: 'Звёзды', seriesNumber: 9)};
      expect(line(decorated.withCycles(swapped, titles)), 'x a2 cat a1 gap b1 b2 lamp c y');
    });
  });
}
