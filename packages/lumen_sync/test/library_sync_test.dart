import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:test/test.dart';

final class _Settings implements SyncSettings {
  final values = <String, Object>{};

  @override
  Map<String, Object> read() => {...values};

  @override
  void write(Map<String, Object> changes) => values.addAll(changes);
}

/// Одно устройство: своя база, свои настройки и общий [remote].
final class _Device {
  _Device(this.name, this.remote, this.dir, {required this.clock})
    : store = SqliteBookStore.inMemory(
        coverDirectory: (Directory('${dir.path}/$name/covers')..createSync(recursive: true)).path,
      );

  final String name;
  final MemoryRemote remote;
  final Directory dir;
  final SqliteBookStore store;
  final settings = _Settings();
  final int Function() clock;

  Future<SyncReport> sync() => LibrarySync(
    pictureSettings: const {'avatar'},
    store: store,
    remote: remote,
    settings: settings,
    deviceId: name,
    baseFile: File('${dir.path}/$name-base.gz'),
    clock: clock,
  ).run();
}

Book _book(String id, String title) => Book(
  id: id,
  title: title,
  author: 'Автор',
  addedAt: DateTime(2026, 12, 1),
  chapters: [
    Chapter.fromParagraphs(
      id: Chapter.makeId(id, 0),
      title: 'Глава 1',
      paragraphs: ['Раз.', 'Два.'],
    ),
    Chapter.fromParagraphs(
      id: Chapter.makeId(id, 1),
      index: 1,
      title: 'Глава 2',
      paragraphs: ['Три.'],
      images: [const ChapterImage(position: 1, name: 'pic.png')],
    ),
  ],
);

void main() {
  _avatar();

  late Directory dir;
  late MemoryRemote remote;
  late int now;
  late _Device mac;
  late _Device phone;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('lumen-sync');
    remote = MemoryRemote();
    now = 1000000;
    int clock() => now;
    mac = _Device('mac', remote, dir, clock: clock);
    phone = _Device('phone', remote, dir, clock: clock);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('удалённые книги названы в отчёте на каждом устройстве', () async {
    await mac.store.save(_book('b1', 'Мастер'));
    await mac.sync();
    expect((await phone.sync()).deletedBooks, isEmpty);
    now += 1000;
    await mac.store.delete('b1');
    expect((await mac.sync()).deletedBooks, {'b1'});
    expect((await phone.sync()).deletedBooks, {'b1'});
  });

  test('книга с главами, обложкой и картинкой переезжает на другое устройство', () async {
    await mac.store.saveImages('b1', {
      'pic.png': [1, 2, 3],
    });
    final cover = await mac.store.saveCover('b1', [9, 9], 'jpg');
    await mac.store.save(_book('b1', 'Мастер').copyWith(coverPath: cover));
    final up = await mac.sync();
    expect(up.booksUploaded, 1);
    expect(remote.files.keys, containsAll(['state.gz', 'book-b1.gz']));

    final down = await phone.sync();
    expect(down.booksDownloaded, 1);
    final book = (await phone.store.book('b1'))!;
    expect(book.title, 'Мастер');
    expect(book.chapters.map((c) => c.paragraphTexts), [
      ['Раз.', 'Два.'],
      ['Три.'],
    ]);
    expect(File(book.coverPath!).readAsBytesSync(), [9, 9]);
    expect(File(book.chapters[1].images.single.path!).readAsBytesSync(), [1, 2, 3]);
  });

  test('место чтения и текущая глава идут за последним устройством', () async {
    await mac.store.save(_book('b1', 'Мастер'));
    await mac.sync();
    await phone.sync();

    now += 1000;
    await phone.store.saveProgress('b1', 0, 1);
    await phone.store.saveProgress('b1', 1, .4, place: const ChapterPlace(item: 0, within: .5));
    await phone.sync();
    await mac.sync();

    final p = await mac.store.progress('b1');
    expect(p.current, 1);
    expect(p.of(0), 1);
    expect(p.places[1], const ChapterPlace(item: 0, within: .5));
  });

  test('минуты чтения складываются с двух устройств, а не перебивают друг друга', () async {
    final day = DateTime(2026, 12, 14);
    await mac.store.addReadingTime(day, 600);
    await phone.store.addReadingTime(day, 300);
    await mac.sync();
    await phone.sync();
    await mac.sync();
    expect((await mac.store.readingDays()).secondsOn(day), 900);
    expect((await phone.store.readingDays()).secondsOn(day), 900);

    now += 1000;
    await phone.store.addReadingTime(day, 60);
    await phone.sync();
    await mac.sync();
    await mac.sync();
    expect((await mac.store.readingDays()).secondsOn(day), 960);
  });

  test('время с каждой книгой складывается со всех устройств', () async {
    await mac.store.save(_book('b1', 'Книга'));
    await mac.sync();
    now += 1000;
    await phone.sync();

    final day = DateTime(2026, 12, 17, 10);
    await mac.store.addReadingTime(day, 600, bookId: 'b1');
    await phone.store.addReadingTime(day, 300, bookId: 'b1', listening: true);
    now += 1000;
    await mac.sync();
    now += 1000;
    await phone.sync();
    now += 1000;
    await mac.sync();
    for (final device in [mac, phone]) {
      final d = (await device.store.bookDays('b1')).values.single;
      expect(d.read, 600, reason: device.name);
      expect(d.listen, 300, reason: device.name);
      expect(d.sessions, 2, reason: device.name);
    }

    // Ещё раз без изменений: ничего не задваивается.
    now += 1000;
    final again = await phone.sync();
    expect(again.changesApplied, 0);
    expect((await phone.store.bookDays('b1')).values.single.total, 900);
  });

  test('полки с украшениями и удаление книги', () async {
    await mac.store.save(_book('b1', 'Мастер'));
    await mac.store.save(_book('b2', 'Идиот'));
    await mac.store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'Любимое',
        wood: ShelfWood.oak,
        items: [
          ShelfItem.book('b1', front: true),
          ShelfItem.decor(Decor.cat),
          ShelfItem.book('b2'),
        ],
      ),
    );
    await mac.sync();
    await phone.sync();
    final shelf = (await phone.store.watchShelves().first).single;
    expect(shelf.wood, ShelfWood.oak);
    expect(shelf.items.length, 3);
    expect(shelf.items.first.front, isTrue);

    now += 1000;
    await phone.store.delete('b2');
    await phone.sync();
    await mac.sync();
    expect(await mac.store.book('b2'), isNull);
    expect((await mac.store.watchShelves().first).single.bookIds, ['b1']);
    expect(remote.files.containsKey('book-b2.gz'), isFalse);
  });

  test('настройки: новое устройство не перебивает облако своими значениями', () async {
    mac.settings.values['narration.speed'] = 1.5;
    await mac.sync();
    phone.settings.values['narration.speed'] = 1.0;
    phone.settings.values['reader.page.font'] = 'serif';
    await phone.sync();
    expect(phone.settings.values['narration.speed'], 1.5);

    await mac.sync();
    expect(mac.settings.values['reader.page.font'], 'serif');

    now += 1000;
    mac.settings.values['narration.speed'] = 2.0;
    await mac.sync();
    await phone.sync();
    expect(phone.settings.values['narration.speed'], 2.0);
  });

  test('без изменений облако не переписывается', () async {
    await mac.store.save(_book('b1', 'Мастер'));
    await mac.sync();
    await phone.sync();
    final writes = remote.writes['state.gz'];
    await mac.sync();
    await phone.sync();
    expect(remote.writes['state.gz'], writes);
  });

  test('свой вид книги с картинкой и группы на полке переезжают на другое устройство', () async {
    await mac.store.save(_book('b1', 'Мастер и Маргарита'));
    final pic = await mac.store.savePicture([9, 8, 7, 6]);
    final look = BookLook(cover: CoverSource.picture, coverPicture: pic, spine: SpineBase.picture);
    await mac.store.saveLook('b1', look);
    const group = ShelfGroup(id: 'g', name: 'Перечитать', style: PlaqueStyle.glow);
    final figurePic = await mac.store.savePicture([5, 5, 5], extension: 'png');
    final framePic = await mac.store.savePicture([4, 4], extension: 'png');
    final figure = Figure(
      picture: figurePic,
      aspect: .5,
      size: .7,
      crop: const [.1, .1, .9, .6],
      frame: FigureFrame(style: FrameStyle.own, picture: framePic),
    );
    final hang = ShelfHang.create('h', HangKind.lights).copyWith(sag: .8, color: 0xFF7FD8FF);
    final toyPic = await mac.store.savePicture([6, 6], extension: 'png');
    final toy = ShelfToy(
      id: 't',
      figure: Figure(picture: toyPic),
      book: 'b1',
      dy: -1,
      flip: true,
    );
    await mac.store.saveShelf(
      Shelf(
        id: 's',
        name: 'Полка',
        groups: const [group],
        items: [
          const ShelfItem.book('b1', group: 'g', lying: true),
          const ShelfItem.gap(2),
          ShelfItem.figure(figure),
        ],
        hangs: [hang],
        toys: [toy],
      ),
    );
    await mac.sync();
    expect(remote.files.keys, contains(LibrarySync.pictureFile(pic)));
    expect(remote.files.keys, contains(LibrarySync.pictureFile(figurePic)));

    now += 1000;
    await phone.sync();
    expect(await phone.store.watchLooks().first, {'b1': look});
    expect(await phone.store.readPicture(pic), [9, 8, 7, 6]);
    final shelf = (await phone.store.watchShelves().first).single;
    expect(shelf.groups, [group]);
    expect(shelf.items.first, const ShelfItem.book('b1', group: 'g', lying: true));
    expect(shelf.items[1], const ShelfItem.gap(2));
    expect(shelf.items.last, ShelfItem.figure(figure));
    expect(await phone.store.readPicture(figurePic), [5, 5, 5]);
    expect(await phone.store.readPicture(framePic), [4, 4]);
    expect(shelf.hangs, [hang]);
    expect(shelf.toys, [toy]);
    expect(await phone.store.readPicture(toyPic), [6, 6]);

    // Вид убрали на телефоне — уходит и с Mac.
    now += 1000;
    await phone.store.saveLook('b1', BookLook.none);
    await phone.sync();
    now += 1000;
    await mac.sync();
    expect(await mac.store.watchLooks().first, isEmpty);
  });

  test('сведения о книге с артами и «Один мир» переезжают на другое устройство', () async {
    await mac.store.save(_book('b1', 'Ветер'));
    final art = await mac.store.savePicture([3, 1, 4], extension: 'png');
    final info = BookInfo(
      status: ReadStatus.paused,
      rating: 7.5,
      series: 'Гавань',
      seriesNumber: 2,
      quotes: const [Quote(id: 'q', text: 'Карта — обещание', chapter: 0, item: 1)],
      arts: [BookArt(picture: art, title: 'Маяк')],
    );
    await mac.store.saveInfo('b1', info);
    const world = BookWorld(id: 'w', title: 'Мир', parts: [WorldPart.series('Гавань')]);
    await mac.store.saveWorld(world);
    await mac.sync();

    now += 1000;
    await phone.sync();
    expect(await phone.store.watchInfos().first, {'b1': info});
    expect(await phone.store.readPicture(art), [3, 1, 4]);
    expect(await phone.store.watchWorlds().first, [world]);

    now += 1000;
    await phone.store.deleteWorld('w');
    await phone.sync();
    now += 1000;
    await mac.sync();
    expect(await mac.store.watchWorlds().first, isEmpty);
  });
}

void _avatar() {
  test('аватарка: настройка приходит вместе с картинкой', () async {
    final dir = Directory.systemTemp.createTempSync('lumen-avatar');
    addTearDown(() => dir.delete(recursive: true));
    final remote = MemoryRemote();
    final mac = _Device('mac', remote, dir, clock: () => 1000);
    final phone = _Device('phone', remote, dir, clock: () => 2000);
    final pic = await mac.store.savePicture([1, 2, 3]);
    mac.settings.values['avatar'] = pic;
    await mac.sync();
    expect(remote.files.keys, contains(LibrarySync.pictureFile(pic)));
    await phone.sync();
    expect(phone.settings.values['avatar'], pic);
    expect(await phone.store.readPicture(pic), [1, 2, 3]);
  });
}
