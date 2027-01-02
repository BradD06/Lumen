import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:test/test.dart';

Book sample(String id) => Book(
  id: id,
  title: 'Капитанская дочка',
  author: 'Пушкин',
  addedAt: DateTime(2026, 11, 27),
  sourceName: 'pushkin.epub',
  chapters: [
    Chapter.fromParagraphs(
      id: '$id/0',
      title: 'I',
      paragraphs: ['Отец мой Андрей Петрович.', '«Привет 👋», — сказала Маша.'],
    ),
    Chapter.fromParagraphs(id: '$id/1', index: 1, title: 'II', paragraphs: ['Вожатый.']),
  ],
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('lumen_store'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('книга переживает перезапуск: главы, абзацы, обложка', () async {
    var store = SqliteBookStore.open(dir.path);
    final cover = await store.saveCover('b1', [1, 2, 3], 'png');
    await store.save(sample('b1').copyWith(coverPath: cover));
    store.close();

    store = SqliteBookStore.open(dir.path);
    final list = await store.watchBooks().first;
    expect(list.single.title, 'Капитанская дочка');
    expect(list.single.chapters, isEmpty, reason: 'в списке без текста');
    expect(File(list.single.coverPath!).readAsBytesSync(), [1, 2, 3]);

    final book = (await store.book('b1'))!;
    expect(book.author, 'Пушкин');
    expect(book.sourceName, 'pushkin.epub');
    expect(book.chapters.map((c) => c.id), ['b1/0', 'b1/1']);
    expect(book.chapters.first.paragraphTexts.last, '«Привет 👋», — сказала Маша.');
    store.close();
  });

  test('книга из каталога помнит, откуда она', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(
      sample('b9').copyWith(
        catalog: const CatalogSource(id: 'srv1', voice: 'anna'),
      ),
    );
    store.close();
    store = SqliteBookStore.open(dir.path);
    expect((await store.book('b9'))!.catalog, const CatalogSource(id: 'srv1', voice: 'anna'));
    expect((await store.watchBooks().first).single.catalog?.id, 'srv1');
    store.close();
  });

  test('сохранение без глав не стирает главы; удаление убирает всё', () async {
    final store = SqliteBookStore.inMemory(coverDirectory: dir.path);
    final cover = await store.saveCover('b1', [9], 'jpg');
    await store.save(sample('b1').copyWith(coverPath: cover));
    await store.save(const Book(id: 'b1', title: 'Новое название').copyWith(coverPath: cover));
    final book = (await store.book('b1'))!;
    expect(book.title, 'Новое название');
    expect(book.chapters, hasLength(2));

    await store.delete('b1');
    expect(await store.book('b1'), isNull);
    expect(File(cover!).existsSync(), isFalse);
    store.close();
  });

  test('иллюстрации: места в главе, файлы рядом с базой, удаляются с книгой', () async {
    var store = SqliteBookStore.open(dir.path);
    final base = sample('b3');
    final chapter = base.chapters.first.copyWith(
      images: const [ChapterImage(position: 1, name: 'img1.png')],
    );
    await store.saveImages('b3', {
      'img1.png': [7, 7, 7],
      '../evil.png': [1],
    });
    await store.save(base.copyWith(chapters: [chapter, base.chapters.last]));
    store.close();

    store = SqliteBookStore.open(dir.path);
    final image = (await store.book('b3'))!.chapters.first.images.single;
    expect(image.position, 1);
    expect(File(image.path!).readAsBytesSync(), [7, 7, 7]);
    expect(File('${dir.path}/evil.png').existsSync(), isFalse);

    await store.delete('b3');
    expect(File(image.path!).existsSync(), isFalse);
    store.close();
  });

  test('реплики хранят говорящего и чувство', () async {
    final store = SqliteBookStore.inMemory(coverDirectory: dir.path);
    final base = sample('b2');
    final chapter = base.chapters.first.copyWith(
      lines: [
        const Line(range: TextRange(0, 5)),
        const Line(range: TextRange(27, 9), speaker: 'Маша', emotion: Emotion.joy, confidence: .8),
      ],
    );
    await store.save(base.copyWith(chapters: [chapter]));
    final line = (await store.book('b2'))!.chapters.single.lines.last;
    expect(line.speaker, 'Маша');
    expect(line.emotion, Emotion.joy);
    expect(line.confidence, closeTo(.8, 1e-9));
    store.close();
  });

  test('список обновляется после изменений, новые книги сверху', () async {
    final store = SqliteBookStore.inMemory(coverDirectory: dir.path);
    final seen = <List<String>>[];
    final sub = store.watchBooks().listen((b) => seen.add([for (final x in b) x.id]));
    await pumpEventQueue();
    await store.save(sample('old').copyWith(addedAt: DateTime(2026, 1, 1)));
    await store.save(sample('new').copyWith(addedAt: DateTime(2026, 11, 1)));
    await pumpEventQueue();
    expect(seen.last, ['new', 'old']);
    await sub.cancel();
    store.close();
  });

  test('место чтения переживает перезапуск и пересохранение книги, уходит с книгой', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(sample('b1'));
    expect((await store.progress('b1')).current, isNull);
    await store.saveProgress('b1', 0, 1);
    await store.saveProgress('b1', 1, 0.4, place: const ChapterPlace(item: 7, within: 0.25));
    store.close();

    store = SqliteBookStore.open(dir.path);
    var progress = await store.progress('b1');
    expect(progress.current, 1);
    expect(progress.of(0), 1);
    expect(progress.of(1), closeTo(0.4, 1e-9));
    expect(progress.places[1], const ChapterPlace(item: 7, within: 0.25));
    expect(progress.places[0], isNull);

    // Вернулись к первой главе — она снова текущая.
    await store.saveProgress('b1', 0, 0.2);
    await store.save(sample('b1'));
    progress = await store.progress('b1');
    expect(progress.current, 0);
    expect(progress.of(0), closeTo(0.2, 1e-9));

    await store.delete('b1');
    expect((await store.progress('b1')).current, isNull);
    // Для книги, которой нет, ничего не пишется.
    await store.saveProgress('b1', 0, 0.5);
    expect((await store.progress('b1')).chapters, isEmpty);
    store.close();
  });

  test('время последнего чтения переживает перезапуск: по нему главная выбирает книгу', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(sample('b1'));
    await store.save(sample('b2'));
    expect((await store.progress('b1')).updatedAt, isNull);
    await store.saveProgress('b1', 0, 0.3);
    await store.saveProgress('b2', 1, 0.5);
    await store.saveProgress('b1', 0, 0.4);
    store.close();

    store = SqliteBookStore.open(dir.path);
    final (p1, p2) = (await store.progress('b1'), await store.progress('b2'));
    expect(p1.updatedAt!.isAfter(p2.updatedAt!), isTrue);
    store.close();
  });

  test('полки: книги и предметы по порядку, переживают перезапуск; книга уходит с полок', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(sample('b1'));
    await store.save(sample('b2'));
    await store.saveShelf(
      Shelf(
        id: 's1',
        name: 'Классика',
        wood: ShelfWood.oak,
        wall: ShelfWall.warm,
        onHome: true,
        items: [
          ShelfItem.book('b1', front: true),
          ShelfItem.decor(Decor.lamp),
          ShelfItem.book('b2', lying: true),
          ShelfItem.book('нет такой'),
        ],
      ),
    );
    await store.saveShelf(
      const Shelf(id: 's2', name: 'Прочитано', rule: ShelfRule.finished, position: 1),
    );
    store.close();

    store = SqliteBookStore.open(dir.path);
    var shelves = await store.watchShelves().first;
    expect(shelves.map((s) => s.name), ['Классика', 'Прочитано']);
    final first = shelves.first;
    expect(first.wood, ShelfWood.oak);
    expect(first.wall, ShelfWall.warm);
    expect(first.onHome, isTrue);
    expect(first.items, const [
      ShelfItem.book('b1', front: true),
      ShelfItem.decor(Decor.lamp),
      ShelfItem.book('b2', lying: true),
    ]);
    expect(shelves.last.rule, ShelfRule.finished);

    await store.delete('b1');
    shelves = await store.watchShelves().first;
    expect(shelves.first.bookIds, ['b2']);
    await store.deleteShelf('s2');
    expect((await store.watchShelves().first).length, 1);
    store.close();
  });

  test('дата «Дочитано» ставится сама, когда книга дошла до конца, и только раз', () async {
    final store = SqliteBookStore.inMemory();
    await store.save(sample('b1'));
    Future<LooseDate?> date() async => (await store.watchInfos().first)['b1']?.finished;
    await store.saveProgress('b1', 0, 1);
    await store.noteFinished('b1', now: DateTime(2027, 1, 5));
    expect(await date(), isNull);
    await store.saveProgress('b1', 1, 1);
    await store.noteFinished('b1', now: DateTime(2027, 1, 6));
    expect(await date(), const LooseDate(2027, 1, 6));
    await store.noteFinished('b1', now: DateTime(2027, 2, 1));
    expect(await date(), const LooseDate(2027, 1, 6));
    store.close();
  });

  test('дочитанные книги и минуты чтения по дням', () async {
    final store = SqliteBookStore.inMemory();
    await store.save(sample('b1'));
    await store.save(sample('b2'));
    await store.saveProgress('b1', 1, 1);
    await store.saveProgress('b2', 0, 1);
    expect(await store.finishedBooks(), {'b1'});

    final day = DateTime(2026, 12, 14, 9);
    await store.addReadingTime(day, 90);
    await store.addReadingTime(DateTime(2026, 12, 14, 23), 30);
    final days = await store.readingDays();
    expect(days.secondsOn(day), 120);
    store.close();
  });

  test('время с книгой: читали и слушали по дням, удаляется с книгой', () async {
    final store = SqliteBookStore.inMemory();
    await store.save(sample('b1'));
    final day = DateTime(2026, 12, 17, 9);
    await store.addReadingTime(day, 90, bookId: 'b1');
    await store.addReadingTime(
      day.add(const Duration(minutes: 2)),
      30,
      bookId: 'b1',
      listening: true,
    );
    await store.addReadingTime(day, 40, bookId: 'нет такой');
    final days = await store.bookDays('b1');
    expect(days.length, 1);
    final d = days.values.single;
    expect(d.read, 90);
    expect(d.listen, 30);
    expect(d.sessions, 1);
    expect((await store.readingDays()).secondsOn(day), 160);
    expect((await store.allBookDays()).keys, ['b1']);

    await store.setBookDay('b1', '2026-12-17', const BookDay(read: 500, sessions: 3));
    expect((await store.bookDays('b1')).values.single.read, 500);

    await store.delete('b1');
    expect(await store.bookDays('b1'), isEmpty);
    store.close();
  });

  test('вид книги, картинки и группы на полках переживают перезапуск', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(sample('b1'));
    await store.save(sample('b2'));
    final pic = await store.savePicture([1, 2, 3, 4]);
    expect(await store.savePicture([1, 2, 3, 4]), pic);
    expect(isPictureName(pic), isTrue);
    final look = BookLook(
      cover: CoverSource.picture,
      coverPicture: pic,
      spine: SpineBase.picture,
      binding: SpineBinding.leather,
      emboss: Emboss.gold,
    );
    await store.saveLook('b1', look);
    await store.saveLook('нет такой', look);
    const group = ShelfGroup(id: 'g', name: 'Пушкин', style: PlaqueStyle.chalk, color: 0xFF1F5E5B);
    await store.saveShelf(
      Shelf(
        id: 's1',
        name: 'Классика',
        groups: [group],
        items: [
          const ShelfItem.book('b1', group: 'g'),
          const ShelfItem.decor(Decor.lamp, group: 'g'),
          const ShelfItem.gap(1.25),
          ShelfItem.figure(Figure(picture: pic, aspect: .6, size: .8)),
          ShelfItem.figure(
            Figure(
              picture: pic,
              crop: const [0, .1, .5, .9],
              frame: const FigureFrame(style: FrameStyle.gold, width: .7),
            ),
          ),
        ],
        hangs: [ShelfHang.create('h', HangKind.snow, row: 0)],
        crown: false,
        toys: [
          ShelfToy(
            id: 't',
            figure: Figure(picture: pic, aspect: .7),
            size: 1.2,
            tilt: 12,
            book: 'b1',
            dy: -.9,
          ),
        ],
      ),
    );
    store.close();

    store = SqliteBookStore.open(dir.path);
    expect(await store.watchLooks().first, {'b1': look});
    expect(await store.readPicture(pic), [1, 2, 3, 4]);
    expect(store.picturePath('../lumen.db'), isNull);
    final shelf = (await store.watchShelves().first).single;
    expect(shelf.groups, [group]);
    expect(shelf.items, [
      const ShelfItem.book('b1', group: 'g'),
      const ShelfItem.decor(Decor.lamp, group: 'g'),
      const ShelfItem.gap(1.25),
      ShelfItem.figure(Figure(picture: pic, aspect: .6, size: .8)),
      ShelfItem.figure(
        Figure(
          picture: pic,
          crop: const [0, .1, .5, .9],
          frame: const FigureFrame(style: FrameStyle.gold, width: .7),
        ),
      ),
    ]);
    expect(shelf.pictures, {pic});
    expect(shelf.hangs, [ShelfHang.create('h', HangKind.snow, row: 0)]);
    expect(shelf.crown, isFalse);
    expect(shelf.toys, [
      ShelfToy(
        id: 't',
        figure: Figure(picture: pic, aspect: .7),
        size: 1.2,
        tilt: 12,
        book: 'b1',
        dy: -.9,
      ),
    ]);

    await store.saveLook('b1', BookLook.none);
    expect(await store.watchLooks().first, isEmpty);
    await store.saveLook('b2', look);
    await store.delete('b2');
    expect(await store.watchLooks().first, isEmpty);
    store.close();
  });

  test('сведения о книге и миры переживают перезапуск и уходят с книгой', () async {
    var store = SqliteBookStore.open(dir.path);
    await store.save(sample('b1'));
    const info = BookInfo(
      status: ReadStatus.want,
      rating: 9,
      series: 'Гавань',
      seriesNumber: 1,
      started: LooseDate(2026, 12),
    );
    await store.saveInfo('b1', info);
    await store.saveInfo('нет такой', info);
    const world = BookWorld(id: 'w', title: 'Мир', parts: [WorldPart.series('Гавань')]);
    await store.saveWorld(world);
    store.close();

    store = SqliteBookStore.open(dir.path);
    expect(await store.watchInfos().first, {'b1': info});
    expect(await store.watchWorlds().first, [world]);
    await store.saveInfo('b1', BookInfo.none);
    expect(await store.watchInfos().first, isEmpty);
    await store.saveInfo('b1', info);
    await store.delete('b1');
    expect(await store.watchInfos().first, isEmpty);
    await store.deleteWorld('w');
    expect(await store.watchWorlds().first, isEmpty);
    store.close();
  });

  test('сколько прочитано: часть книги считается по знакам глав', () async {
    final store = SqliteBookStore.open(dir.path);
    await store.save(
      Book(
        id: 'b',
        title: 'Книга',
        chapters: [
          Chapter.fromParagraphs(id: 'b/0', title: 'I', paragraphs: ['а' * 100]),
          Chapter.fromParagraphs(id: 'b/1', index: 1, title: 'II', paragraphs: ['б' * 300]),
        ],
      ),
    );
    await store.saveProgress('b', 1, .5);
    final share = (await store.readShares())['b']!;
    expect(share.total, 400);
    expect(share.done, closeTo(250 / 400, .01));
    store.close();
  });
}
