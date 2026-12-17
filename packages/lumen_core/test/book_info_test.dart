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
}
