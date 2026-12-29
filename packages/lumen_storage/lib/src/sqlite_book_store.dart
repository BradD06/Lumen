import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:lumen_core/lumen_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'book_store.dart';

/// Книги в SQLite на устройстве: `lumen.db` и папка `covers/` рядом.
///
/// Таблицы: `book`, `chapter`, `paragraph` (абзацы с полями «кто говорит» и «чувство»
/// для анализа, этап 9) и `line` (реплики). Миграции только добавляются в конец
/// `_migrations`, номер — `PRAGMA user_version`.
final class SqliteBookStore implements BookStore {
  SqliteBookStore._(this._db, this._coverDir, [this._dbPath]);

  /// Открыть (или создать) библиотеку в папке [directory].
  factory SqliteBookStore.open(String directory) {
    Directory(directory).createSync(recursive: true);
    final coverDir = Directory('$directory${Platform.pathSeparator}covers')
      ..createSync(recursive: true);
    final path = '$directory${Platform.pathSeparator}lumen.db';
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA journal_mode = WAL');
    _migrate(db);
    return SqliteBookStore._(db, coverDir, path);
  }

  /// База в памяти для тестов; обложки — во временной папке.
  factory SqliteBookStore.inMemory({String? coverDirectory}) {
    final db = sqlite3.openInMemory();
    db.execute('PRAGMA foreign_keys = ON');
    _migrate(db);
    final dir = Directory(coverDirectory ?? Directory.systemTemp.createTempSync('lumen').path);
    return SqliteBookStore._(db, dir);
  }

  final Database _db;
  final Directory _coverDir;

  /// Файл базы; `null` — база в памяти (тесты).
  final String? _dbPath;
  final _changes = StreamController<List<Book>>.broadcast();
  final _shelfChanges = StreamController<List<Shelf>>.broadcast();
  final _lookChanges = StreamController<Map<String, BookLook>>.broadcast();
  final _infoChanges = StreamController<Map<String, BookInfo>>.broadcast();
  final _worldChanges = StreamController<List<BookWorld>>.broadcast();

  static final _migrations = <void Function(Database)>[
    // v1: книги, главы, абзацы, реплики.
    (db) => db.execute('''
      CREATE TABLE book (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        author TEXT,
        language TEXT NOT NULL DEFAULT 'ru',
        narrator_voice_id TEXT,
        cover_file TEXT,
        source_name TEXT,
        added_at INTEGER NOT NULL
      );
      CREATE TABLE chapter (
        id TEXT PRIMARY KEY NOT NULL,
        book_id TEXT NOT NULL REFERENCES book(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        title TEXT NOT NULL,
        text TEXT NOT NULL
      );
      CREATE INDEX chapter_book ON chapter(book_id, idx);
      CREATE TABLE paragraph (
        chapter_id TEXT NOT NULL REFERENCES chapter(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        start INTEGER NOT NULL,
        length INTEGER NOT NULL,
        speaker TEXT,
        emotion TEXT,
        PRIMARY KEY (chapter_id, idx)
      );
      CREATE TABLE line (
        chapter_id TEXT NOT NULL REFERENCES chapter(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        start INTEGER NOT NULL,
        length INTEGER NOT NULL,
        speaker TEXT,
        emotion TEXT,
        confidence REAL,
        PRIMARY KEY (chapter_id, idx)
      );
    '''),
    // v2: иллюстрации глав; файлы в images/<id книги>/.
    (db) => db.execute('''
      CREATE TABLE chapter_image (
        chapter_id TEXT NOT NULL REFERENCES chapter(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        position INTEGER NOT NULL,
        name TEXT NOT NULL,
        PRIMARY KEY (chapter_id, idx)
      );
    '''),
    // v3: где читатель остановился — доля каждой открытой главы.
    (db) => db.execute('''
      CREATE TABLE reading_progress (
        book_id TEXT NOT NULL REFERENCES book(id) ON DELETE CASCADE,
        chapter_idx INTEGER NOT NULL,
        fraction REAL NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (book_id, chapter_idx)
      );
    '''),
    // v4: точное место в главе — абзац и доля его высоты.
    (db) {
      db.execute('ALTER TABLE reading_progress ADD COLUMN place_item INTEGER');
      db.execute('ALTER TABLE reading_progress ADD COLUMN place_within REAL');
    },
    // v5: книга из каталога сервера голоса — её id там и голос озвучки.
    (db) {
      db.execute('ALTER TABLE book ADD COLUMN catalog_id TEXT');
      db.execute('ALTER TABLE book ADD COLUMN catalog_voice TEXT');
    },
    // v6: свои полки (книги и предметы по порядку) и минуты чтения по дням.
    (db) => db.execute('''
      CREATE TABLE shelf (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        wood TEXT NOT NULL,
        wall TEXT NOT NULL,
        lit INTEGER NOT NULL DEFAULT 1,
        on_home INTEGER NOT NULL DEFAULT 0,
        rule TEXT,
        position INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE shelf_item (
        shelf_id TEXT NOT NULL REFERENCES shelf(id) ON DELETE CASCADE,
        idx INTEGER NOT NULL,
        book_id TEXT REFERENCES book(id) ON DELETE CASCADE,
        decor TEXT,
        front INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (shelf_id, idx)
      );
      CREATE TABLE reading_day (
        day TEXT PRIMARY KEY NOT NULL,
        seconds INTEGER NOT NULL
      );
    '''),
    // v7: свой вид книг (обложка и корешок) и группы книг на полках с табличками.
    (db) => db.execute('''
      CREATE TABLE book_look (
        book_id TEXT PRIMARY KEY NOT NULL REFERENCES book(id) ON DELETE CASCADE,
        look TEXT NOT NULL
      );
      ALTER TABLE shelf ADD COLUMN groups TEXT;
      ALTER TABLE shelf_item ADD COLUMN group_id TEXT;
    '''),
    // v8: свои фигурки на полках (картинка, пропорции, размер — JSON).
    (db) => db.execute('ALTER TABLE shelf_item ADD COLUMN figure TEXT'),
    // v9: украшения на краях досок (JSON) и верхняя доска без книг.
    (db) => db.execute('''
      ALTER TABLE shelf ADD COLUMN hangs TEXT;
      ALTER TABLE shelf ADD COLUMN crown INTEGER NOT NULL DEFAULT 1;
    '''),
    // v10: что пользователь пишет о книге сам (статус, оценка, цикл, цитаты… — JSON)
    // и «Одни миры» (циклы и книги одного мира по порядку).
    (db) => db.execute('''
      CREATE TABLE book_info (
        book_id TEXT PRIMARY KEY NOT NULL REFERENCES book(id) ON DELETE CASCADE,
        info TEXT NOT NULL
      );
      CREATE TABLE book_world (
        id TEXT PRIMARY KEY NOT NULL,
        world TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
    '''),
    // v11: время с каждой книгой по дням: читали, слушали, заходы (JSON).
    (db) => db.execute('''
      CREATE TABLE book_day (
        book_id TEXT NOT NULL REFERENCES book(id) ON DELETE CASCADE,
        day TEXT NOT NULL,
        data TEXT NOT NULL,
        PRIMARY KEY (book_id, day)
      );
    '''),
    // v12: книга лежит на боку.
    (db) => db.execute('ALTER TABLE shelf_item ADD COLUMN lying INTEGER NOT NULL DEFAULT 0'),
    // v13: пустое место на полке, ширина в высотах ряда.
    (db) => db.execute('ALTER TABLE shelf_item ADD COLUMN gap REAL'),
    // v14: стеллаж на широком экране — ряды и стенки (JSON) и ячейка каждой вещи.
    (db) => db.execute('''
      ALTER TABLE shelf ADD COLUMN plan TEXT;
      ALTER TABLE shelf_item ADD COLUMN cell INTEGER;
    '''),
  ];

  static void _migrate(Database db) {
    final version = db.select('PRAGMA user_version').first.columnAt(0) as int;
    for (var v = version; v < _migrations.length; v++) {
      db.execute('BEGIN');
      try {
        _migrations[v](db);
        db.execute('PRAGMA user_version = ${v + 1}');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  List<Book> _all() => [
    for (final row in _db.select('SELECT * FROM book ORDER BY added_at DESC, title')) _bookOf(row),
  ];

  Book _bookOf(Row row) => _bookFrom(row, _coverDir.path);

  /// Книга из строки таблицы `book`; статическая, чтобы работать и в фоновом потоке.
  static Book _bookFrom(Row row, String coverDir, [List<Chapter> chapters = const []]) {
    final coverFile = row['cover_file'] as String?;
    final catalogId = row['catalog_id'] as String?;
    return Book(
      id: row['id'] as String,
      title: row['title'] as String,
      author: row['author'] as String?,
      language: row['language'] as String,
      narratorVoiceId: row['narrator_voice_id'] as String?,
      coverPath: coverFile == null ? null : '$coverDir${Platform.pathSeparator}$coverFile',
      sourceName: row['source_name'] as String?,
      catalog: catalogId == null
          ? null
          : CatalogSource(id: catalogId, voice: row['catalog_voice'] as String? ?? ''),
      addedAt: DateTime.fromMillisecondsSinceEpoch(row['added_at'] as int),
      chapters: chapters,
    );
  }

  String _coverPath(String file) => '${_coverDir.path}${Platform.pathSeparator}$file';

  /// Папка иллюстраций книги: рядом с папкой обложек.
  Directory _imageDir(String bookId) => _imageDirOf(_coverDir.path, bookId);

  static Directory _imageDirOf(String coverDir, String bookId) => Directory(
    '${Directory(coverDir).parent.path}${Platform.pathSeparator}images${Platform.pathSeparator}$bookId',
  );

  @override
  Stream<List<Book>> watchBooks() async* {
    yield _all();
    yield* _changes.stream;
  }

  /// Книга целиком. Главы большой книги — это тысячи строк базы: читаем их
  /// в фоновом потоке по своему соединению, чтобы экран не замирал, пока
  /// открывается карточка книги (на телефоне это было заметно).
  @override
  Future<Book?> book(String id) async {
    final path = _dbPath;
    if (path == null) return _readBook(_db, id, _coverDir.path);
    final coverDir = _coverDir.path;
    return Isolate.run(() {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        return _readBook(db, id, coverDir);
      } finally {
        db.close();
      }
    });
  }

  /// Читает книгу с главами четырьмя запросами (а не тремя на каждую главу).
  static Book? _readBook(Database db, String id, String coverDir) {
    final rows = db.select('SELECT * FROM book WHERE id = ?', [id]);
    if (rows.isEmpty) return null;
    final paragraphs = <String, List<TextRange>>{};
    for (final p in db.select(
      'SELECT p.chapter_id, p.start, p.length FROM paragraph p '
      'JOIN chapter c ON c.id = p.chapter_id WHERE c.book_id = ? ORDER BY p.chapter_id, p.idx',
      [id],
    )) {
      (paragraphs[p['chapter_id'] as String] ??= []).add(
        TextRange(p['start'] as int, p['length'] as int),
      );
    }
    final lines = <String, List<Line>>{};
    for (final l in db.select(
      'SELECT l.* FROM line l JOIN chapter c ON c.id = l.chapter_id '
      'WHERE c.book_id = ? ORDER BY l.chapter_id, l.idx',
      [id],
    )) {
      (lines[l['chapter_id'] as String] ??= []).add(
        Line(
          range: TextRange(l['start'] as int, l['length'] as int),
          speaker: l['speaker'] as String?,
          emotion: Emotion.parse(l['emotion'] as String?),
          confidence: (l['confidence'] as num?)?.toDouble(),
        ),
      );
    }
    final imageDir = _imageDirOf(coverDir, id).path;
    final images = <String, List<ChapterImage>>{};
    for (final i in db.select(
      'SELECT i.chapter_id, i.position, i.name FROM chapter_image i '
      'JOIN chapter c ON c.id = i.chapter_id WHERE c.book_id = ? ORDER BY i.chapter_id, i.idx',
      [id],
    )) {
      (images[i['chapter_id'] as String] ??= []).add(
        ChapterImage(
          position: i['position'] as int,
          name: i['name'] as String,
          path: '$imageDir${Platform.pathSeparator}${i['name']}',
        ),
      );
    }
    final chapters = [
      for (final c in db.select('SELECT * FROM chapter WHERE book_id = ? ORDER BY idx', [id]))
        Chapter(
          id: c['id'] as String,
          index: c['idx'] as int,
          title: c['title'] as String,
          text: c['text'] as String,
          paragraphs: paragraphs[c['id']] ?? const [],
          lines: lines[c['id']] ?? const [],
          images: images[c['id']] ?? const [],
        ),
    ];
    return _bookFrom(rows.first, coverDir, chapters);
  }

  /// Сохраняет сведения книги. Главы переписываются, только если они в `book`
  /// есть: книга из списка (без глав) свои главы не теряет.
  @override
  Future<void> save(Book book) async {
    final coverFile = book.coverPath?.split(RegExp(r'[/\\]')).last;
    _db.execute('BEGIN');
    try {
      _db.execute(
        '''INSERT INTO book (id, title, author, language, narrator_voice_id, cover_file,
             source_name, added_at, catalog_id, catalog_voice)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET title = excluded.title, author = excluded.author,
             language = excluded.language, narrator_voice_id = excluded.narrator_voice_id,
             cover_file = excluded.cover_file, source_name = excluded.source_name,
             catalog_id = excluded.catalog_id, catalog_voice = excluded.catalog_voice''',
        [
          book.id,
          book.title,
          book.author,
          book.language,
          book.narratorVoiceId,
          coverFile,
          book.sourceName,
          (book.addedAt ?? DateTime.now()).millisecondsSinceEpoch,
          book.catalog?.id,
          book.catalog?.voice,
        ],
      );
      if (book.chapters.isNotEmpty) _writeChapters(book);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _changes.add(_all());
  }

  void _writeChapters(Book book) {
    _db.execute('DELETE FROM chapter WHERE book_id = ?', [book.id]);
    final chapter = _db.prepare(
      'INSERT INTO chapter (id, book_id, idx, title, text) VALUES (?, ?, ?, ?, ?)',
    );
    final paragraph = _db.prepare(
      'INSERT INTO paragraph (chapter_id, idx, start, length) VALUES (?, ?, ?, ?)',
    );
    final line = _db.prepare(
      'INSERT INTO line (chapter_id, idx, start, length, speaker, emotion, confidence) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
    );
    final image = _db.prepare(
      'INSERT INTO chapter_image (chapter_id, idx, position, name) VALUES (?, ?, ?, ?)',
    );
    try {
      for (var i = 0; i < book.chapters.length; i++) {
        final c = book.chapters[i];
        final id = c.id.isEmpty ? Chapter.makeId(book.id, i) : c.id;
        chapter.execute([id, book.id, i, c.title, c.text]);
        for (var p = 0; p < c.paragraphs.length; p++) {
          paragraph.execute([id, p, c.paragraphs[p].start, c.paragraphs[p].length]);
        }
        for (var l = 0; l < c.lines.length; l++) {
          final x = c.lines[l];
          line.execute([
            id,
            l,
            x.range.start,
            x.range.length,
            x.speaker,
            x.emotion.name,
            x.confidence,
          ]);
        }
        for (var k = 0; k < c.images.length; k++) {
          image.execute([id, k, c.images[k].position, c.images[k].name]);
        }
      }
    } finally {
      image.close();
      chapter.close();
      paragraph.close();
      line.close();
    }
  }

  @override
  Future<String?> saveCover(String bookId, List<int> bytes, String extension) async {
    final ext = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(extension) ? extension : 'jpg';
    final file = File(_coverPath('$bookId.$ext'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<void> saveImages(String bookId, Map<String, List<int>> images) async {
    if (images.isEmpty) return;
    final dir = _imageDir(bookId)..createSync(recursive: true);
    for (final e in images.entries) {
      // Имя приходит из разбора книги (img3.jpg), но из папки книги не выпускаем.
      if (!RegExp(r'^[\w.-]+$').hasMatch(e.key) || e.key.startsWith('.')) continue;
      await File('${dir.path}${Platform.pathSeparator}${e.key}').writeAsBytes(e.value, flush: true);
    }
  }

  @override
  Future<ReadingProgress> progress(String bookId) async {
    final rows = _db.select(
      '''SELECT chapter_idx, fraction, updated_at, place_item, place_within
         FROM reading_progress WHERE book_id = ?''',
      [bookId],
    );
    if (rows.isEmpty) return ReadingProgress.empty;
    var current = rows.first;
    for (final row in rows) {
      if ((row['updated_at'] as int) > (current['updated_at'] as int)) current = row;
    }
    return ReadingProgress(
      chapters: {
        for (final row in rows) row['chapter_idx'] as int: (row['fraction'] as num).toDouble(),
      },
      places: {
        for (final row in rows)
          if (row['place_item'] != null)
            row['chapter_idx'] as int: ChapterPlace(
              item: row['place_item'] as int,
              within: (row['place_within'] as num? ?? 0).toDouble(),
            ),
      },
      current: current['chapter_idx'] as int,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(current['updated_at'] as int),
    );
  }

  /// Последняя метка времени: две записи в одну миллисекунду не должны
  /// перепутать, какая глава текущая.
  int _lastStamp = 0;

  @override
  Future<void> saveProgress(
    String bookId,
    int chapter,
    double fraction, {
    ChapterPlace? place,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastStamp = now > _lastStamp ? now : _lastStamp + 1;
    _db.execute(
      '''INSERT INTO reading_progress
           (book_id, chapter_idx, fraction, updated_at, place_item, place_within)
         SELECT ?, ?, ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM book WHERE id = ?)
         ON CONFLICT(book_id, chapter_idx) DO UPDATE SET fraction = excluded.fraction,
           updated_at = excluded.updated_at, place_item = excluded.place_item,
           place_within = excluded.place_within''',
      [
        bookId,
        chapter,
        fraction.clamp(0.0, 1.0),
        _lastStamp,
        place?.item,
        place?.within.clamp(0.0, 1.0),
        bookId,
      ],
    );
  }

  @override
  Future<void> delete(String id) async {
    final rows = _db.select('SELECT cover_file FROM book WHERE id = ?', [id]);
    if (rows.isEmpty) return;
    _db.execute('DELETE FROM book WHERE id = ?', [id]);
    final cover = rows.first['cover_file'] as String?;
    if (cover != null) {
      final file = File(_coverPath(cover));
      if (file.existsSync()) file.deleteSync();
    }
    final images = _imageDir(id);
    if (images.existsSync()) images.deleteSync(recursive: true);
    _changes.add(_all());
    _shelfChanges.add(_shelves());
    _infoChanges.add(_infos());
    _lookChanges.add(_looks());
  }

  @override
  Future<Map<String, ReadShare>> readShares() async => {
    // У агрегата MAX SQLite берёт остальные столбцы из той же строки: это последняя глава.
    for (final row in _db.select('''
      WITH place AS (
        SELECT book_id, chapter_idx, fraction, MAX(updated_at) FROM reading_progress
        GROUP BY book_id)
      SELECT c.book_id, SUM(length(c.text)) AS total,
        SUM(CASE WHEN c.idx < p.chapter_idx THEN length(c.text)
                 WHEN c.idx = p.chapter_idx THEN length(c.text) * p.fraction
                 ELSE 0 END) AS done
      FROM place p JOIN chapter c ON c.book_id = p.book_id GROUP BY c.book_id'''))
      row['book_id'] as String: ReadShare(
        total: row['total'] as int,
        done: (row['total'] as int) == 0
            ? 0
            : ((row['done'] as num) / (row['total'] as int)).clamp(0.0, 1.0),
      ),
  };

  @override
  Future<Set<String>> finishedBooks() async => {
    for (final row in _db.select('''
      SELECT p.book_id FROM reading_progress p
      WHERE p.fraction >= 0.99 AND p.chapter_idx =
        (SELECT MAX(c.idx) FROM chapter c WHERE c.book_id = p.book_id)'''))
      row['book_id'] as String,
  };

  List<Shelf> _shelves() {
    final items = <String, List<ShelfItem>>{};
    for (final row in _db.select(
      'SELECT shelf_id, book_id, decor, front, lying, group_id, figure, gap, cell '
      'FROM shelf_item ORDER BY shelf_id, idx',
    )) {
      final book = row['book_id'] as String?;
      final decor = Decor.byName(row['decor'] as String?);
      final group = row['group_id'] as String?;
      final figure = row['figure'] is String
          ? Figure.fromJson(jsonDecode(row['figure'] as String))
          : null;
      final cell = row['cell'] as int?;
      final item = book != null
          ? ShelfItem.book(
              book,
              front: row['front'] == 1,
              lying: row['lying'] == 1,
              group: group,
              cell: cell,
            )
          : figure != null
          ? ShelfItem.figure(figure, group: group, cell: cell)
          : row['gap'] is num
          ? ShelfItem.gap((row['gap'] as num).toDouble(), group: group, cell: cell)
          : (decor == null ? null : ShelfItem.decor(decor, group: group, cell: cell));
      if (item != null) (items[row['shelf_id'] as String] ??= []).add(item);
    }
    return [
      for (final row in _db.select('SELECT * FROM shelf ORDER BY position, created_at'))
        Shelf(
          id: row['id'] as String,
          name: row['name'] as String,
          wood: ShelfWood.byName(row['wood'] as String?),
          wall: ShelfWall.byName(row['wall'] as String?),
          lit: row['lit'] == 1,
          onHome: row['on_home'] == 1,
          rule: ShelfRule.byName(row['rule'] as String?),
          items: items[row['id']] ?? const [],
          position: row['position'] as int,
          createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
          groups: [
            if (row['groups'] case final String json)
              for (final g in (jsonDecode(json) as List).cast<Map<dynamic, dynamic>>())
                ShelfGroup.fromJson(g),
          ],
          hangs: [
            if (row['hangs'] case final String json)
              for (final h in jsonDecode(json) as List) ?ShelfHang.fromJson(h),
          ],
          crown: row['crown'] != 0,
          plan: row['plan'] is String
              ? BookcasePlan.fromJson(jsonDecode(row['plan'] as String))
              : null,
        ).hungGarlands(),
    ];
  }

  @override
  Stream<List<Shelf>> watchShelves() async* {
    yield _shelves();
    yield* _shelfChanges.stream;
  }

  @override
  Future<void> saveShelf(Shelf shelf) async {
    _db.execute('BEGIN');
    try {
      _db.execute(
        '''INSERT INTO shelf (id, name, wood, wall, lit, on_home, rule, position, created_at, groups,
             hangs, crown, plan)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET name = excluded.name, wood = excluded.wood,
             wall = excluded.wall, lit = excluded.lit, on_home = excluded.on_home,
             rule = excluded.rule, position = excluded.position, groups = excluded.groups,
             hangs = excluded.hangs, crown = excluded.crown, plan = excluded.plan''',
        [
          shelf.id,
          shelf.name,
          shelf.wood.name,
          shelf.wall.name,
          shelf.lit ? 1 : 0,
          shelf.onHome ? 1 : 0,
          shelf.rule?.name,
          shelf.position,
          (shelf.createdAt ?? DateTime.now()).millisecondsSinceEpoch,
          shelf.groups.isEmpty ? null : jsonEncode([for (final g in shelf.groups) g.toJson()]),
          shelf.hangs.isEmpty ? null : jsonEncode([for (final h in shelf.hangs) h.toJson()]),
          shelf.crown ? 1 : 0,
          shelf.plan == null ? null : jsonEncode(shelf.plan!.toJson()),
        ],
      );
      _db.execute('DELETE FROM shelf_item WHERE shelf_id = ?', [shelf.id]);
      final insert = _db.prepare(
        'INSERT INTO shelf_item (shelf_id, idx, book_id, decor, front, lying, group_id, figure, '
        'gap, cell) SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ? '
        'WHERE ? IS NULL OR EXISTS (SELECT 1 FROM book WHERE id = ?)',
      );
      try {
        for (final (i, item) in shelf.items.indexed) {
          insert.execute([
            shelf.id,
            i,
            item.bookId,
            item.decor?.name,
            item.front ? 1 : 0,
            item.lying ? 1 : 0,
            item.group,
            item.figure == null ? null : jsonEncode(item.figure!.toJson()),
            item.gap,
            item.cell,
            item.bookId,
            item.bookId,
          ]);
        }
      } finally {
        insert.close();
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    _shelfChanges.add(_shelves());
  }

  @override
  Future<void> deleteShelf(String id) async {
    _db.execute('DELETE FROM shelf WHERE id = ?', [id]);
    _shelfChanges.add(_shelves());
  }

  @override
  Future<void> addReadingTime(
    DateTime day,
    int seconds, {
    String? bookId,
    bool listening = false,
  }) async {
    if (seconds <= 0) return;
    _db.execute(
      '''INSERT INTO reading_day (day, seconds) VALUES (?, ?)
         ON CONFLICT(day) DO UPDATE SET seconds = seconds + excluded.seconds''',
      [ReadingDays.key(day), seconds],
    );
    if (bookId == null) return;
    final key = ReadingDays.key(day);
    final old = _bookDay(bookId, key) ?? BookDay.empty;
    _putBookDay(bookId, key, old.add(day, seconds, listening: listening));
  }

  BookDay? _bookDay(String bookId, String day) {
    final rows = _db.select('SELECT data FROM book_day WHERE book_id = ? AND day = ?', [
      bookId,
      day,
    ]);
    if (rows.isEmpty) return null;
    return BookDay.fromJson(jsonDecode(rows.first['data'] as String) as Map);
  }

  /// Пишет, только если книга есть: время удалённой книги не нужно.
  void _putBookDay(String bookId, String day, BookDay value) => _db.execute(
    '''INSERT INTO book_day (book_id, day, data)
       SELECT ?, ?, ? WHERE EXISTS (SELECT 1 FROM book WHERE id = ?)
       ON CONFLICT(book_id, day) DO UPDATE SET data = excluded.data''',
    [bookId, day, jsonEncode(value.toLocalJson()), bookId],
  );

  @override
  Future<Map<String, BookDay>> bookDays(String bookId) async => {
    for (final row in _db.select('SELECT day, data FROM book_day WHERE book_id = ?', [bookId]))
      row['day'] as String: BookDay.fromJson(jsonDecode(row['data'] as String) as Map),
  };

  @override
  Future<Map<String, Map<String, BookDay>>> allBookDays() async {
    final out = <String, Map<String, BookDay>>{};
    for (final row in _db.select('SELECT book_id, day, data FROM book_day')) {
      out.putIfAbsent(row['book_id'] as String, () => {})[row['day'] as String] = BookDay.fromJson(
        jsonDecode(row['data'] as String) as Map,
      );
    }
    return out;
  }

  @override
  Future<void> setBookDay(String bookId, String day, BookDay totals) async {
    final old = _bookDay(bookId, day) ?? BookDay.empty;
    _putBookDay(bookId, day, old.withTotals(totals));
  }

  @override
  Future<ReadingDays> readingDays() async => ReadingDays({
    for (final row in _db.select('SELECT day, seconds FROM reading_day'))
      row['day'] as String: row['seconds'] as int,
  });

  @override
  Future<void> setReadingSeconds(String day, int seconds) async {
    if (seconds <= 0) {
      _db.execute('DELETE FROM reading_day WHERE day = ?', [day]);
      return;
    }
    _db.execute(
      '''INSERT INTO reading_day (day, seconds) VALUES (?, ?)
         ON CONFLICT(day) DO UPDATE SET seconds = excluded.seconds''',
      [day, seconds],
    );
  }

  Map<String, BookLook> _looks() => {
    for (final row in _db.select('SELECT book_id, look FROM book_look'))
      row['book_id'] as String: BookLook.fromJson(jsonDecode(row['look'] as String) as Map),
  };

  @override
  Stream<Map<String, BookLook>> watchLooks() async* {
    yield _looks();
    yield* _lookChanges.stream;
  }

  @override
  Future<void> saveLook(String bookId, BookLook look) async {
    if (look.isDefault) {
      _db.execute('DELETE FROM book_look WHERE book_id = ?', [bookId]);
    } else {
      _db.execute(
        '''INSERT INTO book_look (book_id, look)
           SELECT ?, ? WHERE EXISTS (SELECT 1 FROM book WHERE id = ?)
           ON CONFLICT(book_id) DO UPDATE SET look = excluded.look''',
        [bookId, jsonEncode(look.toJson()), bookId],
      );
    }
    _lookChanges.add(_looks());
  }

  Map<String, BookInfo> _infos() => {
    for (final row in _db.select('SELECT book_id, info FROM book_info'))
      row['book_id'] as String: BookInfo.fromJson(jsonDecode(row['info'] as String) as Map),
  };

  @override
  Stream<Map<String, BookInfo>> watchInfos() async* {
    yield _infos();
    yield* _infoChanges.stream;
  }

  @override
  Future<void> saveInfo(String bookId, BookInfo info) async {
    if (info.isDefault) {
      _db.execute('DELETE FROM book_info WHERE book_id = ?', [bookId]);
    } else {
      _db.execute(
        '''INSERT INTO book_info (book_id, info)
           SELECT ?, ? WHERE EXISTS (SELECT 1 FROM book WHERE id = ?)
           ON CONFLICT(book_id) DO UPDATE SET info = excluded.info''',
        [bookId, jsonEncode(info.toJson()), bookId],
      );
    }
    _infoChanges.add(_infos());
  }

  List<BookWorld> _worlds() => [
    for (final row in _db.select('SELECT id, world FROM book_world ORDER BY created_at, id'))
      BookWorld.fromJson(row['id'] as String, jsonDecode(row['world'] as String) as Map),
  ];

  @override
  Stream<List<BookWorld>> watchWorlds() async* {
    yield _worlds();
    yield* _worldChanges.stream;
  }

  @override
  Future<void> saveWorld(BookWorld world) async {
    _db.execute(
      '''INSERT INTO book_world (id, world, created_at) VALUES (?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET world = excluded.world''',
      [world.id, jsonEncode(world.toJson()), DateTime.now().millisecondsSinceEpoch],
    );
    _worldChanges.add(_worlds());
  }

  @override
  Future<void> deleteWorld(String id) async {
    _db.execute('DELETE FROM book_world WHERE id = ?', [id]);
    _worldChanges.add(_worlds());
  }

  /// Папка своих картинок обложек и корешков: рядом с папкой обложек.
  Directory get _pictureDir =>
      Directory('${_coverDir.parent.path}${Platform.pathSeparator}pictures');

  @override
  Future<String> savePicture(List<int> bytes, {String extension = 'jpg'}) async {
    final name = pictureName(bytes, extension);
    final dir = _pictureDir..createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    if (!file.existsSync()) await file.writeAsBytes(bytes, flush: true);
    return name;
  }

  @override
  String? picturePath(String name) {
    if (!isPictureName(name)) return null;
    final path = '${_pictureDir.path}${Platform.pathSeparator}$name';
    return File(path).existsSync() ? path : null;
  }

  @override
  Future<List<int>?> readPicture(String name) async {
    final path = picturePath(name);
    return path == null ? null : File(path).readAsBytes();
  }

  void close() {
    _changes.close();
    _shelfChanges.close();
    _lookChanges.close();
    _infoChanges.close();
    _worldChanges.close();
    _db.close();
  }
}
