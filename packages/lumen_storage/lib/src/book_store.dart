import 'dart:async';

import 'package:lumen_core/lumen_core.dart';

/// Место в начатой книге: сколько в ней знаков и какая доля прочитана.
final class ReadShare {
  const ReadShare({required this.total, required this.done});

  final int total;

  /// От 0 до 1.
  final double done;
}

abstract interface class BookStore {
  /// Все книги без глав, новые сверху; новое значение после каждого изменения.
  Stream<List<Book>> watchBooks();

  /// Книга целиком, с главами и абзацами.
  Future<Book?> book(String id);

  /// Сохранить книгу. Главы переписываются, только если они в `book` есть.
  Future<void> save(Book book);

  /// Сохранить картинку обложки; вернёт путь для `Book.coverPath`.
  Future<String?> saveCover(String bookId, List<int> bytes, String extension);

  /// Сохранить иллюстрации книги (имя файла → байты). Пути к ним появятся
  /// в `ChapterImage.path` книги из `book(id)`.
  Future<void> saveImages(String bookId, Map<String, List<int>> images);

  /// Убрать книгу из библиотеки вместе с главами и обложкой.
  Future<void> delete(String id);

  /// Сколько прочитано в книге и где читатель остановился.
  Future<ReadingProgress> progress(String bookId);

  /// Запомнить место: глава [chapter] прочитана на [fraction], она теперь текущая;
  /// [place] — точное место, с которого глава откроется в следующий раз.
  Future<void> saveProgress(String bookId, int chapter, double fraction, {ChapterPlace? place});

  /// Сколько прочитано в начатых книгах, без их текста: id книги → доля.
  Future<Map<String, ReadShare>> readShares();

  /// Книги, дочитанные или дослушанные до конца: последняя глава прочитана.
  Future<Set<String>> finishedBooks();

  /// Свои полки по порядку; новое значение после каждого изменения полок или книг.
  Stream<List<Shelf>> watchShelves();

  /// Сохранить полку вместе с тем, что на ней стоит.
  Future<void> saveShelf(Shelf shelf);

  Future<void> deleteShelf(String id);

  /// Добавить [seconds] чтения или слушания ко дню [day]; с [bookId] — ещё и
  /// во время этой книги ([listening] — слушали, а не читали глазами).
  Future<void> addReadingTime(DateTime day, int seconds, {String? bookId, bool listening = false});

  /// Время с книгой по дням (`ГГГГ-ММ-ДД` → день).
  Future<Map<String, BookDay>> bookDays(String bookId);

  /// Время со всеми книгами: id книги → дни (для синхронизации).
  Future<Map<String, Map<String, BookDay>>> allBookDays();

  /// Записать итог дня книги со всех устройств; текущий заход остаётся свой.
  Future<void> setBookDay(String bookId, String day, BookDay totals);

  /// Минуты чтения по дням.
  Future<ReadingDays> readingDays();

  /// Записать секунды дня [day] (`ГГГГ-ММ-ДД`) целиком: синхронизация складывает
  /// минуты всех устройств.
  Future<void> setReadingSeconds(String day, int seconds);

  /// Свой вид книг (id книги → вид); новое значение после каждого изменения.
  Stream<Map<String, BookLook>> watchLooks();

  /// Сохранить вид книги; `BookLook.none` — убрать свой вид.
  Future<void> saveLook(String bookId, BookLook look);

  /// Сохранить картинку (обложки или корешка); вернёт её имя — одно и то же для одних байтов.
  Future<String> savePicture(List<int> bytes, {String extension = 'jpg'});

  /// Путь к картинке на устройстве; `null` — её здесь нет.
  String? picturePath(String name);

  Future<List<int>?> readPicture(String name);

  /// Что пользователь написал о книгах сам (id книги → сведения).
  Stream<Map<String, BookInfo>> watchInfos();

  /// Сохранить сведения о книге; `BookInfo.none` — убрать.
  Future<void> saveInfo(String bookId, BookInfo info);

  /// «Одни миры» по порядку создания.
  Stream<List<BookWorld>> watchWorlds();

  Future<void> saveWorld(BookWorld world);

  Future<void> deleteWorld(String id);
}

/// Дата «Дочитано» ставится сама (Брэд, 28.12.2026): по ней книга попадает в «Итоги».
extension FinishDate on BookStore {
  /// Книгу [bookId] только что листали или слушали: если она дошла до конца, а даты ещё нет,
  /// записать [now]. Дату, которая уже есть, не трогает.
  Future<void> noteFinished(String bookId, {DateTime? now}) async {
    if (!(await finishedBooks()).contains(bookId)) return;
    final info = (await watchInfos().first)[bookId] ?? BookInfo.none;
    if (info.finished != null) return;
    await saveInfo(bookId, info.copyWith(finished: LooseDate.of(now ?? DateTime.now())));
  }
}

/// Имя картинки по её байтам (два 32-битных FNV-1a): одинаковые картинки — один файл.
String pictureName(List<int> bytes, String extension) {
  var a = 0x811c9dc5;
  var b = 0x050c5d1f;
  for (final byte in bytes) {
    a = ((a ^ byte) * 0x01000193) & 0xFFFFFFFF;
    b = ((b ^ byte) * 0x01000193 + 0x9e3779b9) & 0xFFFFFFFF;
  }
  final ext = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(extension) ? extension : 'jpg';
  String hex(int v) => v.toRadixString(16).padLeft(8, '0');
  return '${hex(a)}${hex(b)}.$ext';
}

/// Имя картинки, которое можно открыть как файл (из облака приходят только такие).
bool isPictureName(String name) => RegExp(r'^[0-9a-f]{16}\.[a-z0-9]{1,5}$').hasMatch(name);

/// Книги в памяти: для тестов и пока нет базы.
final class MemoryBookStore implements BookStore {
  final _books = <String, Book>{};
  final _changes = StreamController<List<Book>>.broadcast();
  final _progress = <String, ReadingProgress>{};
  final _shelves = <String, Shelf>{};
  final _shelfChanges = StreamController<List<Shelf>>.broadcast();
  final _looks = <String, BookLook>{};
  final _lookChanges = StreamController<Map<String, BookLook>>.broadcast();
  final _pictures = <String, List<int>>{};
  final _infos = <String, BookInfo>{};
  final _infoChanges = StreamController<Map<String, BookInfo>>.broadcast();
  final _worlds = <String, BookWorld>{};
  final _worldChanges = StreamController<List<BookWorld>>.broadcast();
  final _bookDays = <String, Map<String, BookDay>>{};

  @override
  Future<Map<String, BookDay>> bookDays(String bookId) async => {...?_bookDays[bookId]};

  @override
  Future<Map<String, Map<String, BookDay>>> allBookDays() async => {
    for (final MapEntry(:key, :value) in _bookDays.entries) key: {...value},
  };

  @override
  Future<void> setBookDay(String bookId, String day, BookDay totals) async {
    if (!_books.containsKey(bookId)) return;
    final days = _bookDays.putIfAbsent(bookId, () => {});
    days[day] = (days[day] ?? BookDay.empty).withTotals(totals);
  }

  @override
  Stream<Map<String, BookInfo>> watchInfos() async* {
    yield {..._infos};
    yield* _infoChanges.stream;
  }

  @override
  Future<void> saveInfo(String bookId, BookInfo info) async {
    if (info.isDefault) {
      _infos.remove(bookId);
    } else if (_books.containsKey(bookId)) {
      _infos[bookId] = info;
    }
    _infoChanges.add({..._infos});
  }

  @override
  Stream<List<BookWorld>> watchWorlds() async* {
    yield [..._worlds.values];
    yield* _worldChanges.stream;
  }

  @override
  Future<void> saveWorld(BookWorld world) async {
    _worlds[world.id] = world;
    _worldChanges.add([..._worlds.values]);
  }

  @override
  Future<void> deleteWorld(String id) async {
    if (_worlds.remove(id) != null) _worldChanges.add([..._worlds.values]);
  }

  @override
  Stream<Map<String, BookLook>> watchLooks() async* {
    yield {..._looks};
    yield* _lookChanges.stream;
  }

  @override
  Future<void> saveLook(String bookId, BookLook look) async {
    if (look.isDefault) {
      _looks.remove(bookId);
    } else if (_books.containsKey(bookId)) {
      _looks[bookId] = look;
    }
    _lookChanges.add({..._looks});
  }

  @override
  Future<String> savePicture(List<int> bytes, {String extension = 'jpg'}) async {
    final name = pictureName(bytes, extension);
    _pictures[name] = bytes;
    return name;
  }

  @override
  String? picturePath(String name) => null;

  @override
  Future<List<int>?> readPicture(String name) async => _pictures[name];
  final _days = <String, int>{};

  List<Book> get _all => List.unmodifiable(
    _books.values.map(
      (b) => Book(
        id: b.id,
        title: b.title,
        author: b.author,
        language: b.language,
        narratorVoiceId: b.narratorVoiceId,
        coverPath: b.coverPath,
        addedAt: b.addedAt,
        sourceName: b.sourceName,
        catalog: b.catalog,
      ),
    ),
  );

  @override
  Stream<List<Book>> watchBooks() async* {
    yield _all;
    yield* _changes.stream;
  }

  @override
  Future<Book?> book(String id) async => _books[id];

  @override
  Future<void> save(Book book) async {
    final old = _books[book.id];
    _books[book.id] = book.chapters.isEmpty && old != null
        ? book.copyWith(chapters: old.chapters)
        : book;
    _changes.add(_all);
  }

  @override
  Future<String?> saveCover(String bookId, List<int> bytes, String extension) async => null;

  @override
  Future<void> saveImages(String bookId, Map<String, List<int>> images) async {}

  @override
  Future<void> delete(String id) async {
    _progress.remove(id);
    _bookDays.remove(id);
    if (_looks.remove(id) != null) _lookChanges.add({..._looks});
    if (_infos.remove(id) != null) _infoChanges.add({..._infos});
    if (_books.remove(id) != null) _changes.add(_all);
    var changed = false;
    for (final shelf in [..._shelves.values]) {
      if (shelf.contains(id)) {
        _shelves[shelf.id] = shelf.withoutBook(id);
        changed = true;
      }
    }
    if (changed) _shelfChanges.add(_shelfList);
  }

  List<Shelf> get _shelfList =>
      [..._shelves.values]..sort((a, b) => a.position.compareTo(b.position));

  @override
  Future<Map<String, ReadShare>> readShares() async => {
    for (final MapEntry(key: id, value: progress) in _progress.entries)
      if (_books[id] case final book? when progress.current != null)
        id: ReadShare(
          total: book.chapters.fold(0, (sum, c) => sum + c.text.length),
          done: progress.ofBook([for (final c in book.chapters) c.text.length]),
        ),
  };

  @override
  Future<Set<String>> finishedBooks() async => {
    for (final MapEntry(key: id, value: p) in _progress.entries)
      if ((_books[id]?.chapters.length ?? 0) case final n when n > 0)
        if (p.finished(n - 1)) id,
  };

  @override
  Stream<List<Shelf>> watchShelves() async* {
    yield _shelfList;
    yield* _shelfChanges.stream;
  }

  @override
  Future<void> saveShelf(Shelf shelf) async {
    _shelves[shelf.id] = shelf
        .copyWith(
          items: [
            for (final i in shelf.items)
              if (!i.isBook || _books.containsKey(i.bookId)) i,
          ],
        )
        .hungGarlands();
    _shelfChanges.add(_shelfList);
  }

  @override
  Future<void> deleteShelf(String id) async {
    if (_shelves.remove(id) != null) _shelfChanges.add(_shelfList);
  }

  @override
  Future<void> addReadingTime(
    DateTime day,
    int seconds, {
    String? bookId,
    bool listening = false,
  }) async {
    if (seconds <= 0) return;
    _days.update(ReadingDays.key(day), (s) => s + seconds, ifAbsent: () => seconds);
    if (bookId == null || !_books.containsKey(bookId)) return;
    final days = _bookDays.putIfAbsent(bookId, () => {});
    final key = ReadingDays.key(day);
    days[key] = (days[key] ?? BookDay.empty).add(day, seconds, listening: listening);
  }

  @override
  Future<ReadingDays> readingDays() async => ReadingDays({..._days});

  @override
  Future<void> setReadingSeconds(String day, int seconds) async {
    if (seconds <= 0) {
      _days.remove(day);
    } else {
      _days[day] = seconds;
    }
  }

  DateTime? _lastStamp;

  @override
  Future<ReadingProgress> progress(String bookId) async =>
      _progress[bookId] ?? ReadingProgress.empty;

  @override
  Future<void> saveProgress(
    String bookId,
    int chapter,
    double fraction, {
    ChapterPlace? place,
  }) async {
    if (!_books.containsKey(bookId)) return;
    // Каждая запись позже прошлой, как метки времени в SQLite.
    var now = DateTime.now();
    final last = _lastStamp;
    if (last != null && !now.isAfter(last)) now = last.add(const Duration(milliseconds: 1));
    _lastStamp = now;
    _progress[bookId] = (_progress[bookId] ?? ReadingProgress.empty).withChapter(
      chapter,
      fraction,
      place: place,
      at: now,
    );
  }
}
