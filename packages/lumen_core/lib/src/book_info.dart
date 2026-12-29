/// Всё, что пользователь пишет о книге сам (Брэд, 16.12.2026): статус, оценка, жанры и теги,
/// цикл, даты, впечатления, цитаты, заметки, арты и персонажи. Хранится одним JSON на книгу,
/// как свой вид (`BookLook`).
library;

import 'dart:convert';

import 'bookcase.dart';
import 'shelf.dart';

/// Статус книги. `null` в [BookInfo.status] — приложение ставит его само.
enum ReadStatus {
  want('Хочу прочитать'),
  reading('Читаю'),
  finished('Дочитана'),
  rereading('Перечитываю'),
  paused('Отложена'),
  dropped('Брошена');

  const ReadStatus(this.title);

  final String title;

  static ReadStatus? byName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }

  /// Статус, который приложение ставит само: дочитана, читаю или хочу прочитать.
  static ReadStatus auto({required bool started, required bool finished}) => finished
      ? ReadStatus.finished
      : started
      ? ReadStatus.reading
      : ReadStatus.want;
}

/// Где книга у пользователя есть.
enum BookFormat {
  paper('Бумажная'),
  ebook('Электронная'),
  audio('Аудио'),
  web('В сети');

  const BookFormat(this.title);

  final String title;

  static BookFormat? byName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}

/// Дата, у которой может не быть числа («только месяц»).
final class LooseDate implements Comparable<LooseDate> {
  const LooseDate(this.year, this.month, [this.day]);

  factory LooseDate.of(DateTime d, {bool monthOnly = false}) =>
      LooseDate(d.year, d.month, monthOnly ? null : d.day);

  final int year;
  final int month;

  /// `null` — известен только месяц.
  final int? day;

  bool get monthOnly => day == null;

  LooseDate get withoutDay => LooseDate(year, month);

  DateTime get asDate => DateTime(year, month, day ?? 1);

  static const _months = [
    'янв',
    'фев',
    'мар',
    'апр',
    'мая',
    'июн',
    'июл',
    'авг',
    'сен',
    'окт',
    'ноя',
    'дек',
  ];
  static const _monthNames = [
    'январь',
    'февраль',
    'март',
    'апрель',
    'май',
    'июнь',
    'июль',
    'август',
    'сентябрь',
    'октябрь',
    'ноябрь',
    'декабрь',
  ];

  /// «3 дек 2026» или «декабрь 2026».
  String get text =>
      day == null ? '${_monthNames[month - 1]} $year' : '$day ${_months[month - 1]} $year';

  /// `2026-12` или `2026-12-03`.
  String toJson() =>
      '$year-${month.toString().padLeft(2, '0')}'
      '${day == null ? '' : '-${day.toString().padLeft(2, '0')}'}';

  static LooseDate? fromJson(Object? v) {
    if (v is! String) return null;
    final parts = v.split('-');
    if (parts.length < 2) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = parts.length > 2 ? int.tryParse(parts[2]) : null;
    if (y == null || m == null || m < 1 || m > 12) return null;
    return LooseDate(y, m, d);
  }

  @override
  int compareTo(LooseDate other) => asDate.compareTo(other.asDate);

  @override
  bool operator ==(Object other) =>
      other is LooseDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toJson();
}

/// Цитата из книги: текст и откуда он (глава и абзац), чтобы открыть место или слушать с него.
final class Quote {
  const Quote({required this.id, required this.text, this.chapter, this.item, this.note});

  final String id;
  final String text;

  /// Номер главы; `null` — своя цитата без места.
  final int? chapter;

  /// Номер абзаца в главе (как в `chapterItems`).
  final int? item;
  final String? note;

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'ch': ?chapter,
    'item': ?item,
    'note': ?note,
  };

  static Quote? fromJson(Object? j) {
    if (j is! Map || j['text'] is! String) return null;
    return Quote(
      id: j['id'] as String? ?? '${j['text'].hashCode}',
      text: j['text'] as String,
      chapter: (j['ch'] as num?)?.toInt(),
      item: (j['item'] as num?)?.toInt(),
      note: j['note'] as String?,
    );
  }
}

/// Картинка к книге (арт): имя картинки в хранилище и подпись.
final class BookArt {
  const BookArt({required this.picture, this.title = '', this.aspect = 1});

  final String picture;
  final String title;

  /// Ширина к высоте.
  final double aspect;

  BookArt copyWith({String? title}) =>
      BookArt(picture: picture, title: title ?? this.title, aspect: aspect);

  Map<String, Object?> toJson() => {
    'pic': picture,
    if (title.isNotEmpty) 'title': title,
    if (aspect != 1) 'aspect': aspect,
  };

  static BookArt? fromJson(Object? j) {
    if (j is! Map || j['pic'] is! String) return null;
    return BookArt(
      picture: j['pic'] as String,
      title: j['title'] as String? ?? '',
      aspect: (j['aspect'] as num?)?.toDouble() ?? 1,
    );
  }
}

/// Персонаж книги: имя, кто это и картинка. Голосов у персонажей нет (решение 26.11.2026).
final class BookCharacter {
  const BookCharacter({required this.id, required this.name, this.about = '', this.picture});

  final String id;
  final String name;
  final String about;
  final String? picture;

  BookCharacter copyWith({
    String? name,
    String? about,
    String? picture,
    bool clearPicture = false,
  }) => BookCharacter(
    id: id,
    name: name ?? this.name,
    about: about ?? this.about,
    picture: clearPicture ? null : (picture ?? this.picture),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (about.isNotEmpty) 'about': about,
    'pic': ?picture,
  };

  static BookCharacter? fromJson(Object? j) {
    if (j is! Map || j['name'] is! String) return null;
    return BookCharacter(
      id: j['id'] as String? ?? j['name'] as String,
      name: j['name'] as String,
      about: j['about'] as String? ?? '',
      picture: j['pic'] as String?,
    );
  }
}

/// Отдельные оценки «если хочется».
enum RatingPart {
  plot('Сюжет'),
  characters('Персонажи'),
  narration('Как озвучено');

  const RatingPart(this.title);

  final String title;
}

final class BookInfo {
  const BookInfo({
    this.status,
    this.rating,
    this.parts = const {},
    this.tags = const [],
    this.year,
    this.pages,
    this.isbn = '',
    this.series = '',
    this.seriesNumber,
    this.formats = const {},
    this.started,
    this.finished,
    this.description = '',
    this.impressions = '',
    this.notes = '',
    this.quotes = const [],
    this.arts = const [],
    this.characters = const [],
    this.collections = const [],
  });

  static const none = BookInfo();

  /// Статус; `null` — приложение ставит сам по месту чтения.
  final ReadStatus? status;

  /// Оценка 0,5…10 с шагом 0,5; `null` — без оценки.
  final double? rating;
  final Map<RatingPart, double> parts;

  /// Жанры и свои теги по порядку: тег начинается с `#` (`# на ночь`), остальное — жанры,
  /// готовые и свои.
  final List<String> tags;
  final int? year;
  final int? pages;
  final String isbn;

  /// Цикл и номер в нём (может быть 2.5 — рассказ между книгами).
  final String series;
  final double? seriesNumber;
  final Set<BookFormat> formats;
  final LooseDate? started;
  final LooseDate? finished;
  final String description;
  final String impressions;

  /// Вкладка «Заметки»: свободный текст.
  final String notes;
  final List<Quote> quotes;
  final List<BookArt> arts;
  final List<BookCharacter> characters;

  /// Подборки, в которых стоит книга (Брэд, 29.12.2026): просто подписи, полка у всех одна.
  final List<String> collections;

  bool get isDefault => this == none;

  /// Статус с учётом того, что приложение знает само.
  ReadStatus statusFor({required bool started, required bool finished}) =>
      status ?? ReadStatus.auto(started: started, finished: finished);

  /// Все картинки (для синхронизации).
  Set<String> get pictures => {
    for (final a in arts) a.picture,
    for (final c in characters) ?c.picture,
  };

  /// «№ 2» или «№ 2.5».
  String? get seriesNumberText => seriesNumber == null
      ? null
      : seriesNumber! == seriesNumber!.roundToDouble()
      ? '${seriesNumber!.round()}'
      : '$seriesNumber';

  BookInfo copyWith({
    ReadStatus? status,
    bool autoStatus = false,
    double? rating,
    bool clearRating = false,
    Map<RatingPart, double>? parts,
    List<String>? tags,
    int? year,
    bool clearYear = false,
    int? pages,
    bool clearPages = false,
    String? isbn,
    String? series,
    double? seriesNumber,
    bool clearSeriesNumber = false,
    Set<BookFormat>? formats,
    LooseDate? started,
    bool clearStarted = false,
    LooseDate? finished,
    bool clearFinished = false,
    String? description,
    String? impressions,
    String? notes,
    List<Quote>? quotes,
    List<BookArt>? arts,
    List<BookCharacter>? characters,
    List<String>? collections,
  }) => BookInfo(
    status: autoStatus ? null : (status ?? this.status),
    rating: clearRating ? null : (rating ?? this.rating),
    parts: parts ?? this.parts,
    tags: tags ?? this.tags,
    year: clearYear ? null : (year ?? this.year),
    pages: clearPages ? null : (pages ?? this.pages),
    isbn: isbn ?? this.isbn,
    series: series ?? this.series,
    seriesNumber: clearSeriesNumber ? null : (seriesNumber ?? this.seriesNumber),
    formats: formats ?? this.formats,
    started: clearStarted ? null : (started ?? this.started),
    finished: clearFinished ? null : (finished ?? this.finished),
    description: description ?? this.description,
    impressions: impressions ?? this.impressions,
    notes: notes ?? this.notes,
    quotes: quotes ?? this.quotes,
    arts: arts ?? this.arts,
    characters: characters ?? this.characters,
    collections: collections ?? this.collections,
  );

  Map<String, Object?> toJson() => {
    'status': ?status?.name,
    'rating': ?rating,
    if (parts.isNotEmpty)
      'parts': {for (final MapEntry(:key, :value) in parts.entries) key.name: value},
    if (tags.isNotEmpty) 'tags': tags,
    'year': ?year,
    'pages': ?pages,
    if (isbn.isNotEmpty) 'isbn': isbn,
    if (series.isNotEmpty) 'series': series,
    'no': ?seriesNumber,
    if (formats.isNotEmpty)
      'formats': [
        for (final f in BookFormat.values)
          if (formats.contains(f)) f.name,
      ],
    'started': ?started?.toJson(),
    'finished': ?finished?.toJson(),
    if (description.isNotEmpty) 'about': description,
    if (impressions.isNotEmpty) 'impressions': impressions,
    if (notes.isNotEmpty) 'notes': notes,
    if (quotes.isNotEmpty) 'quotes': [for (final q in quotes) q.toJson()],
    if (arts.isNotEmpty) 'arts': [for (final a in arts) a.toJson()],
    if (characters.isNotEmpty) 'characters': [for (final c in characters) c.toJson()],
    if (collections.isNotEmpty) 'collections': collections,
  };

  static BookInfo fromJson(Map<dynamic, dynamic> j) {
    List<T> list<T>(String key, T? Function(Object?) of) => [
      if (j[key] case final List l)
        for (final x in l) ?of(x),
    ];
    final parts = <RatingPart, double>{};
    if (j['parts'] case final Map p) {
      for (final part in RatingPart.values) {
        if (p[part.name] case final num v) parts[part] = v.toDouble();
      }
    }
    return BookInfo(
      status: ReadStatus.byName(j['status'] as String?),
      rating: (j['rating'] as num?)?.toDouble(),
      parts: parts,
      tags: list('tags', (x) => x is String ? x : null),
      year: (j['year'] as num?)?.toInt(),
      pages: (j['pages'] as num?)?.toInt(),
      isbn: j['isbn'] as String? ?? '',
      series: j['series'] as String? ?? '',
      seriesNumber: (j['no'] as num?)?.toDouble(),
      formats: {...list('formats', (x) => BookFormat.byName(x as String?))},
      started: LooseDate.fromJson(j['started']),
      finished: LooseDate.fromJson(j['finished']),
      description: j['about'] as String? ?? '',
      impressions: j['impressions'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      quotes: list('quotes', Quote.fromJson),
      arts: list('arts', BookArt.fromJson),
      characters: list('characters', BookCharacter.fromJson),
      collections: list('collections', (x) => x is String ? x : null),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BookInfo && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// Часть «Одного мира»: цикл (по названию) или отдельная книга (по id).
final class WorldPart {
  const WorldPart.series(String this.series) : bookId = null;
  const WorldPart.book(String this.bookId) : series = null;

  final String? series;
  final String? bookId;

  Map<String, Object?> toJson() => {'series': ?series, 'book': ?bookId};

  static WorldPart? fromJson(Object? j) {
    if (j is! Map) return null;
    if (j['series'] case final String s when s.isNotEmpty) return WorldPart.series(s);
    if (j['book'] case final String b) return WorldPart.book(b);
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is WorldPart && other.series == series && other.bookId == bookId;

  @override
  int get hashCode => Object.hash(series, bookId);
}

/// Подпись для сравнения: без лишних пробелов, больших букв и «ё».
String labelKey(String s) => s.trim().toLowerCase().replaceAll('ё', 'е');

String _seriesKey(String s) => labelKey(s);

/// Порядок книг в цикле: по номеру, без номера — в конце, по названию.
Comparator<String> _byNumber(Map<String, BookInfo> infos, Map<String, String> titles) => (a, b) {
  final na = infos[a]?.seriesNumber ?? double.infinity;
  final nb = infos[b]?.seriesNumber ?? double.infinity;
  final c = na.compareTo(nb);
  return c != 0 ? c : (titles[a] ?? '').compareTo(titles[b] ?? '');
};

/// «Один мир» (Брэд, 16.12.2026): циклы и книги одного мира стоят на полке рядом,
/// по порядку и одного роста, под общей табличкой.
final class BookWorld {
  const BookWorld({required this.id, required this.title, this.parts = const []});

  final String id;
  final String title;
  final List<WorldPart> parts;

  /// Id группы мира на полках.
  String get groupId => groupPrefix + id;

  static const groupPrefix = 'world:';

  BookWorld copyWith({String? title, List<WorldPart>? parts}) =>
      BookWorld(id: id, title: title ?? this.title, parts: parts ?? this.parts);

  /// Книги мира по порядку: части как в [parts], книги цикла — по номеру в цикле
  /// (без номера — в конце цикла, по названию). [infos] — сведения о книгах,
  /// [titles] — названия книг (id → название).
  List<String> order(Map<String, BookInfo> infos, Map<String, String> titles) {
    final out = <String>[];
    for (final part in parts) {
      if (part.bookId case final id?) {
        if (titles.containsKey(id) && !out.contains(id)) out.add(id);
        continue;
      }
      final key = _seriesKey(part.series!);
      final books = [
        for (final id in titles.keys)
          if (_seriesKey(infos[id]?.series ?? '') == key && !out.contains(id)) id,
      ];
      out.addAll(books..sort(_byNumber(infos, titles)));
    }
    return out;
  }

  /// Мир, где части идут в том порядке, в каком их книги стоят в [shelf] (номера книг на
  /// полке по порядку). Части, книг которых на полке нет, остаются на своих местах.
  BookWorld inOrderOf(List<String> shelf, Map<String, BookInfo> infos, Map<String, String> titles) {
    final place = {for (final (i, id) in shelf.indexed) id: i};
    final taken = <String>{};
    final slots = <int>[];
    final here = <(int, WorldPart)>[];
    for (final (i, part) in parts.indexed) {
      final places = [
        for (final id in copyWith(parts: [part]).order(infos, titles))
          if (taken.add(id)) ?place[id],
      ]..sort();
      if (places.isEmpty) continue;
      slots.add(i);
      here.add((places.first, part));
    }
    here.sort((a, b) => a.$1.compareTo(b.$1));
    final next = [...parts];
    for (final (k, slot) in slots.indexed) {
      next[slot] = here[k].$2;
    }
    return copyWith(parts: next);
  }

  /// Содержит ли мир книгу [bookId] (сама или через свой цикл).
  bool includes(String bookId, BookInfo? info) => parts.any(
    (p) =>
        p.bookId == bookId ||
        (p.series != null && info != null && _seriesKey(info.series) == _seriesKey(p.series!)),
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'parts': [for (final p in parts) p.toJson()],
  };

  static BookWorld fromJson(String id, Map<dynamic, dynamic> j) => BookWorld(
    id: id,
    title: j['title'] as String? ?? '',
    parts: [
      if (j['parts'] case final List l)
        for (final p in l) ?WorldPart.fromJson(p),
    ],
  );

  @override
  bool operator ==(Object other) =>
      other is BookWorld && other.id == id && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => Object.hash(id, jsonEncode(toJson()));
}

/// Чей каждый из [items]: у книги — [of], у вещи между двумя книгами одного хозяина — он же.
List<String?> _runsOf(List<ShelfItem> items, String? Function(ShelfItem book) of) {
  final out = [for (final i in items) i.isBook ? of(i) : null];
  int? before;
  for (final (i, item) in items.indexed) {
    if (!item.isBook) continue;
    if (before != null && out[before] == out[i]) out.fillRange(before + 1, i, out[i]);
    before = i;
  }
  return out;
}

/// [items], где книги [order] собраны подряд в этом порядке, в группе [group], на месте первой
/// из них. Вещи (предметы, фигурки, пустые места) между двумя этими книгами остаются внутри:
/// между книгами одной части ([partOf]: цикл мира) — после той же по счёту книги части, между
/// частями — на той же по счёту границе. Остальные вещи и книги стоят, как стояли.
List<ShelfItem> _gathered(
  List<ShelfItem> items,
  List<String> order, {
  required String group,
  required String Function(String bookId) partOf,
}) {
  final run = order.toSet();
  final runs = _runsOf(items, (i) => run.contains(i.bookId) ? group : null);
  final books = <String, ShelfItem>{};
  final inPart = <(String, int), List<ShelfItem>>{};
  final onBorder = <int, List<ShelfItem>>{};
  final seen = <String, int>{};
  final rest = <ShelfItem>[];
  int? at;
  String? part;
  var borders = 0;
  for (final (i, item) in items.indexed) {
    if (runs[i] == null) {
      rest.add(item);
    } else if (item.bookId case final id?) {
      at ??= rest.length;
      books[id] = item;
      final next = partOf(id);
      if (part != null && next != part) borders++;
      part = next;
      seen[next] = (seen[next] ?? 0) + 1;
    } else {
      final next = items.skip(i).firstWhere((n) => n.isBook).bookId!;
      final place = partOf(next) == part
          ? inPart[(part!, seen[part]!)] ??= []
          : onBorder[borders] ??= [];
      place.add(item.inGroup(group));
    }
  }
  final line = <ShelfItem>[];
  final placed = <String, int>{};
  var border = 0;
  for (final (i, id) in order.indexed) {
    line.add(books[id]!.inGroup(group));
    final now = partOf(id);
    final n = placed[now] = (placed[now] ?? 0) + 1;
    line.addAll(inPart.remove((now, n)) ?? const []);
    if (i + 1 < order.length && partOf(order[i + 1]) != now) {
      line.addAll(onBorder.remove(border++) ?? const []);
    }
  }
  // Границ стало меньше: лишнее — сразу за книгами.
  final left = [
    for (final l in onBorder.values)
      for (final i in l) i.inGroup(null),
  ];
  return rest..insertAll(at ?? rest.length, [...line, ...left]);
}

/// Миры на полке: книги одного мира, которые стоят на полке, собраны подряд в группу
/// `world:<id>` по порядку мира, под табличкой с его названием. Книга мира уходит из своей
/// обычной группы; группа мира, в которой осталось меньше двух книг, распускается.
extension WorldsOnShelf on Shelf {
  Shelf withWorlds(
    List<BookWorld> worlds,
    Map<String, BookInfo> infos,
    Map<String, String> titles,
  ) {
    if (rule != null) return this;
    var shelf = this;
    final alive = <String>{};
    for (final world in worlds) {
      final here = {...shelf.bookIds};
      final order = [
        for (final id in world.order(infos, titles))
          if (here.contains(id)) id,
      ];
      if (order.length < 2) continue;
      alive.add(world.groupId);
      shelf = shelf._worldRun(world, order, infos);
    }
    // Мир удалили или в нём меньше двух книг на этой полке — табличка уходит.
    for (final g in [...shelf.groups]) {
      if (g.id.startsWith(BookWorld.groupPrefix) && !alive.contains(g.id)) {
        shelf = shelf.ungrouped(g.id);
      }
    }
    return shelf;
  }

  /// Вещи [what] переставили на полке перед вещью [to] (Брэд, 29.12.2026). Внутри своего мира
  /// цикл или книга меняются местами с соседями, и так же меняется список мира; за его пределы
  /// уезжает весь мир. В чужой мир книге не встать: место — с его ближнего края. Предмет, фигурка
  /// и пустое место встают куда угодно, а стоящие внутри мира ездят вместе с ним. Возвращает
  /// полку без групп и мир, если его порядок изменился. [cell] — ячейка
  /// стеллажа, куда они встают.
  (Shelf, BookWorld?) rearranged(
    Set<int> what,
    int to,
    List<BookWorld> worlds,
    Map<String, BookInfo> infos,
    Map<String, String> titles, {
    int? cell,
  }) {
    BookWorld? worldOf(ShelfItem item) => item.bookId == null
        ? null
        : worlds.where((w) => w.includes(item.bookId!, infos[item.bookId])).firstOrNull;
    final of = _runsOf(items, (i) => worldOf(i)?.id);
    final mine = {for (final i in what) ?of[i]};
    var all = what;
    var at = to;
    BookWorld? changed;
    var inside = false;
    final home = mine.length == 1 ? mine.single : null;
    if (what.every((i) => !items[i].isBook)) {
      // Не книга: порядок мира не меняется, место любое.
    } else if (home != null && to >= of.indexOf(home) && to <= of.lastIndexOf(home) + 1) {
      final world = worlds.firstWhere((w) => w.id == home);
      final next = world.inOrderOf(movedAll(what, to).bookIds, infos, titles);
      if (next != world) changed = next;
      // Книги расставит сам мир по новому списку, а вещи между его циклами остаются между ними.
      inside = true;
    } else {
      all = {
        ...what,
        for (final (i, id) in of.indexed)
          if (mine.contains(id)) i,
      };
      for (final id in {...of.nonNulls}.difference(mine)) {
        final (from, end) = (of.indexOf(id), of.lastIndexOf(id) + 1);
        if (at > from && at < end) at = at - from < end - at ? from : end;
      }
    }
    final now = [for (final w in worlds) w.id == changed?.id ? changed! : w];
    final placed = cell == null ? this : inCell(all, cell);
    final shelf = (inside ? placed : placed.movedAll(all, at))
        .withoutGroups()
        .withWorlds(now, infos, titles)
        .withoutGroups()
        .withCycles(infos, titles)
        .withoutGroups();
    return (shelf, changed);
  }

  Shelf _worldRun(BookWorld world, List<String> order, Map<String, BookInfo> infos) {
    final id = world.groupId;
    final inWorld = order.toSet();
    final rest = _gathered(
      [for (final i in items) i.group == id && !inWorld.contains(i.bookId) ? i.inGroup(null) : i],
      order,
      group: id,
      partOf: (b) {
        final series = _seriesKey(infos[b]?.series ?? '');
        return series.isEmpty ? 'book:$b' : 'series:$series';
      },
    );
    final old = groupById(id);
    final group = old == null
        ? ShelfGroup(id: id, name: world.title, style: PlaqueStyle.glow)
        : old.copyWith(name: world.title);
    // Табличка мира остаётся на своём месте в списке групп: повторный расклад ничего не меняет.
    final groups = old == null
        ? [...this.groups, group]
        : [for (final g in this.groups) g.id == id ? group : g];
    // Обычные группы, из которых ушли все вещи, пропадают.
    final used = {for (final i in rest) ?i.group};
    return copyWith(
      items: rest,
      groups: [
        for (final g in groups)
          if (used.contains(g.id)) g,
      ],
    );
  }
}

/// Циклы на общей полке (Брэд, 28.12.2026): книги одного цикла всегда стоят рядом, по номеру
/// в цикле, под табличкой с его названием. Встают туда, где стоит первая из них; предметы и пустые
/// места между двумя его книгами остаются внутри (Брэд, 29.12.2026). Табличка есть, когда на полке
/// хотя бы две книги цикла. Группы циклов не хранятся: их каждый раз собирают из сведений о книгах
/// (`Shelf.withoutGroups` перед записью).
extension CyclesOnShelf on Shelf {
  static const groupPrefix = 'cycle:';

  Shelf withCycles(Map<String, BookInfo> infos, Map<String, String> titles) {
    final cycles = <String, List<String>>{};
    for (final id in bookIds) {
      final key = _seriesKey(infos[id]?.series ?? '');
      if (key.isNotEmpty) (cycles[key] ??= []).add(id);
    }
    cycles.removeWhere((_, books) => books.length < 2);
    if (cycles.isEmpty) return this;
    var out = items;
    for (final MapEntry(:key, value: books) in cycles.entries) {
      books.sort(_byNumber(infos, titles));
      out = _gathered(out, books, group: groupPrefix + key, partOf: (_) => '');
    }
    return copyWith(
      items: out,
      groups: [
        ...groups,
        for (final MapEntry(:key, value: books) in cycles.entries)
          ShelfGroup(id: groupPrefix + key, name: infos[books.first]!.series.trim()),
      ],
    );
  }
}
