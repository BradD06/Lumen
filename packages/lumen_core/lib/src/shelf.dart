/// Свои полки читателя (Брэд, 14.12.2026): подборки книг, которые выглядят как настоящая
/// полка — корешки, обложки и предметы между книгами. Полку можно украсить.
library;

/// Дерево полки.
enum ShelfWood {
  walnut('Орех'),
  oak('Дуб'),
  graphite('Графит'),
  glass('Стекло');

  const ShelfWood(this.title);

  final String title;

  static ShelfWood byName(String? name) =>
      values.firstWhere((w) => w.name == name, orElse: () => walnut);
}

/// Цвет стены за полкой: ровный, без бликов, как фон приложения.
enum ShelfWall {
  graphite('Графит'),
  warm('Тёплый'),
  night('Ночь'),
  moss('Мох'),
  black('Чёрный');

  const ShelfWall(this.title);

  final String title;

  static ShelfWall byName(String? name) =>
      values.firstWhere((w) => w.name == name, orElse: () => graphite);
}

/// Полка, которая собирается сама.
enum ShelfRule {
  /// Дочитанные (или дослушанные) книги.
  finished('Дочитанные');

  const ShelfRule(this.title);

  final String title;

  static ShelfRule? byName(String? name) {
    for (final r in values) {
      if (r.name == name) return r;
    }
    return null;
  }
}

/// Предмет на полке. Новые открываются за дни чтения ([unlockDays]); гирлянда — только зимой.
enum Decor {
  plant('Растение', 0),
  lamp('Лампа', 0),
  candle('Свеча', 0),
  bookend('Подставка', 0),
  cat('Кот', 3),
  globe('Глобус', 5),
  frame('Картина', 7),
  hourglass('Часы', 10),
  garland('Гирлянда', 0);

  const Decor(this.title, this.unlockDays);

  final String title;

  /// Сколько дней чтения нужно, чтобы предмет открылся.
  final int unlockDays;

  /// Предмет только на время года (гирлянда — с декабря по февраль).
  bool get seasonal => this == garland;

  /// Можно ли поставить предмет: хватает дней чтения и подходит время года.
  bool available({required int readingDays, required DateTime today}) {
    if (seasonal && !(today.month == 12 || today.month <= 2)) return false;
    return readingDays >= unlockDays;
  }

  static Decor? byName(String? name) {
    for (final d in values) {
      if (d.name == name) return d;
    }
    return null;
  }
}

/// Своя фигурка на полке: картинка читателя (PNG с прозрачным фоном выглядит как
/// настоящая фигурка), стоит среди книг и предметов.
final class Figure {
  const Figure({required this.picture, this.aspect = 1, this.size = .5});

  /// Имя картинки в хранилище (`BookStore.savePicture`).
  final String picture;

  /// Ширина картинки к высоте.
  final double aspect;

  /// Размер 0…1: от трети высоты ряда до полной.
  final double size;

  /// Высота фигурки — доля высоты ряда полки.
  double get height => .35 + .65 * size.clamp(0.0, 1.0);

  Figure copyWith({String? picture, double? aspect, double? size}) => Figure(
    picture: picture ?? this.picture,
    aspect: aspect ?? this.aspect,
    size: size ?? this.size,
  );

  Map<String, Object?> toJson() => {'pic': picture, 'aspect': aspect, 'size': size};

  static Figure? fromJson(Object? json) {
    if (json is! Map || json['pic'] is! String) return null;
    return Figure(
      picture: json['pic'] as String,
      aspect: (json['aspect'] as num?)?.toDouble() ?? 1,
      size: (json['size'] as num?)?.toDouble() ?? .5,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Figure && other.picture == picture && other.aspect == aspect && other.size == size;

  @override
  int get hashCode => Object.hash(picture, aspect, size);
}

/// Что стоит на полке: книга (корешком или обложкой), предмет или своя фигурка.
final class ShelfItem {
  const ShelfItem.book(String this.bookId, {this.front = false, this.group})
    : decor = null,
      figure = null;
  const ShelfItem.decor(Decor this.decor, {this.group})
    : bookId = null,
      front = false,
      figure = null;
  const ShelfItem.figure(Figure this.figure, {this.group})
    : bookId = null,
      decor = null,
      front = false;

  final String? bookId;
  final Decor? decor;
  final Figure? figure;

  /// Книга стоит обложкой к читателю, а не корешком.
  final bool front;

  /// Группа ([ShelfGroup.id]), в которой стоит вещь; `null` — без группы.
  final String? group;

  bool get isBook => bookId != null;

  ShelfItem turned() => ShelfItem.book(bookId!, front: !front, group: group);

  /// Та же вещь в группе [id] (`null` — вне группы).
  ShelfItem inGroup(String? id) => isBook
      ? ShelfItem.book(bookId!, front: front, group: id)
      : figure != null
      ? ShelfItem.figure(figure!, group: id)
      : ShelfItem.decor(decor!, group: id);

  @override
  bool operator ==(Object other) =>
      other is ShelfItem &&
      other.bookId == bookId &&
      other.decor == decor &&
      other.figure == figure &&
      other.front == front &&
      other.group == group;

  @override
  int get hashCode => Object.hash(bookId, decor, figure, front, group);

  @override
  String toString() => isBook
      ? 'book($bookId${front ? ', front' : ''})'
      : figure != null
      ? 'figure(${figure!.picture})'
      : 'decor(${decor!.name})';
}

/// Вид таблички под группой.
enum PlaqueStyle {
  brass('Латунь'),
  wood('Дерево'),
  chalk('Мел'),
  paper('Ярлык'),
  glow('Подсветка');

  const PlaqueStyle(this.title);

  final String title;

  static PlaqueStyle byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => brass);
}

/// Где висит табличка.
enum PlaquePlace {
  under('Снизу'),
  over('Сверху'),
  none('Без таблички');

  const PlaquePlace(this.title);

  final String title;

  static PlaquePlace byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => under);
}

/// Группа книг на полке (Брэд, 14.12.2026): вещи стоят рядом, под ними табличка.
final class ShelfGroup {
  const ShelfGroup({
    required this.id,
    required this.name,
    this.style = PlaqueStyle.brass,
    this.color,
    this.place = PlaquePlace.under,
    this.size = .5,
  });

  final String id;
  final String name;
  final PlaqueStyle style;

  /// Цвет таблички (ARGB); `null` — цвет её вида.
  final int? color;
  final PlaquePlace place;

  /// Размер таблички 0…1.
  final double size;

  ShelfGroup copyWith({
    String? name,
    PlaqueStyle? style,
    int? color,
    bool clearColor = false,
    PlaquePlace? place,
    double? size,
  }) => ShelfGroup(
    id: id,
    name: name ?? this.name,
    style: style ?? this.style,
    color: clearColor ? null : (color ?? this.color),
    place: place ?? this.place,
    size: size ?? this.size,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'style': style.name,
    'color': ?color,
    'place': place.name,
    'size': size,
  };

  static ShelfGroup fromJson(Map<dynamic, dynamic> j) => ShelfGroup(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    style: PlaqueStyle.byName(j['style'] as String?),
    color: (j['color'] as num?)?.toInt(),
    place: PlaquePlace.byName(j['place'] as String?),
    size: (j['size'] as num?)?.toDouble() ?? .5,
  );

  @override
  bool operator ==(Object other) =>
      other is ShelfGroup &&
      other.id == id &&
      other.name == name &&
      other.style == style &&
      other.color == color &&
      other.place == place &&
      other.size == size;

  @override
  int get hashCode => Object.hash(id, name, style, color, place, size);
}

/// Полка: название, как выглядит и что на ней стоит по порядку.
final class Shelf {
  const Shelf({
    required this.id,
    required this.name,
    this.wood = ShelfWood.walnut,
    this.wall = ShelfWall.graphite,
    this.lit = true,
    this.onHome = false,
    this.rule,
    this.items = const [],
    this.position = 0,
    this.createdAt,
    this.groups = const [],
  });

  final String id;
  final String name;
  final ShelfWood wood;
  final ShelfWall wall;

  /// Тёплый свет над полкой.
  final bool lit;

  /// Показывать на главной («Моя полка»).
  final bool onHome;

  /// Полка собирается сама; `null` — книги кладёт читатель.
  final ShelfRule? rule;

  /// Книги и предметы слева направо. У полки по правилу здесь только предметы
  /// и книги, которые читатель развернул обложкой.
  final List<ShelfItem> items;

  /// Место полки в списке.
  final int position;
  final DateTime? createdAt;

  /// Группы книг с табличками; вещи группы стоят подряд (`ShelfItem.group`).
  final List<ShelfGroup> groups;

  ShelfGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Собрать вещи с местами [indexes] в группу [group]: они встают подряд
  /// туда, где стоит первая из них.
  Shelf grouped(Set<int> indexes, ShelfGroup group) {
    final picked = indexes.where((i) => i >= 0 && i < items.length).toList()..sort();
    if (picked.isEmpty) return this;
    final at = picked.first;
    final moving = [for (final i in picked) items[i].inGroup(group.id)];
    final rest = [
      for (final (i, item) in items.indexed)
        if (!picked.contains(i)) item,
    ];
    final before = rest.take(at).length;
    rest.insertAll(before.clamp(0, rest.length), moving);
    return _withGroups(rest, [...groups.where((g) => g.id != group.id), group]);
  }

  /// Распустить группу: вещи остаются на местах, табличка уходит.
  Shelf ungrouped(String id) => _withGroups(
    [for (final i in items) i.group == id ? i.inGroup(null) : i],
    [
      for (final g in groups)
        if (g.id != id) g,
    ],
  );

  /// Поменять табличку группы.
  Shelf withGroup(ShelfGroup group) =>
      copyWith(groups: [for (final g in groups) g.id == group.id ? group : g]);

  /// Переставить группу целиком перед вещью [to] (номер до перестановки).
  Shelf movedGroup(String id, int to) {
    final run = [
      for (final i in items)
        if (i.group == id) i,
    ];
    if (run.isEmpty) return this;
    var at = 0;
    final rest = <ShelfItem>[];
    for (final (i, item) in items.indexed) {
      if (i == to) at = rest.length;
      if (item.group != id) rest.add(item);
    }
    if (to >= items.length) at = rest.length;
    rest.insertAll(at, run);
    return copyWith(items: rest);
  }

  /// Оставить группы, в которых что-то стоит; вещи без своей группы — вне групп.
  Shelf _withGroups(List<ShelfItem> list, List<ShelfGroup> all) {
    final used = {for (final i in list) ?i.group};
    final kept = [
      for (final g in all)
        if (used.contains(g.id)) g,
    ];
    final ids = {for (final g in kept) g.id};
    return copyWith(
      items: [for (final i in list) i.group == null || ids.contains(i.group) ? i : i.inGroup(null)],
      groups: kept,
    );
  }

  /// Книги полки по порядку.
  List<String> get bookIds => [
    for (final i in items)
      if (i.bookId != null) i.bookId!,
  ];

  /// Картинки своих фигурок (для синхронизации).
  Set<String> get pictures => {
    for (final i in items)
      if (i.figure != null) i.figure!.picture,
  };

  bool contains(String bookId) => items.any((i) => i.bookId == bookId);

  /// Положить книгу в конец полки (если её там ещё нет).
  Shelf withBook(String bookId) =>
      contains(bookId) ? this : copyWith(items: [...items, ShelfItem.book(bookId)]);

  Shelf withoutBook(String bookId) => _withGroups([
    for (final i in items)
      if (i.bookId != bookId) i,
  ], groups);

  /// Убрать вещь с места [index].
  Shelf without(int index) => _withGroups([...items]..removeAt(index), groups);

  /// Переставить вещь с места [from] на место [to] (номера до перестановки).
  /// Поставленная внутрь группы вещь входит в неё, вынесенная из группы — выходит.
  Shelf moved(int from, int to) {
    if (from < 0 || from >= items.length) return this;
    final list = [...items];
    var item = list.removeAt(from);
    final at = (to > from ? to - 1 : to).clamp(0, list.length);
    final left = at > 0 ? list[at - 1].group : null;
    final right = at < list.length ? list[at].group : null;
    final String? group;
    if (left != null && left == right) {
      group = left;
    } else if (item.group != null && (left == item.group || right == item.group)) {
      group = item.group;
    } else {
      group = null;
    }
    item = item.inGroup(group);
    list.insert(at, item);
    return _withGroups(list, groups);
  }

  Shelf copyWith({
    String? name,
    ShelfWood? wood,
    ShelfWall? wall,
    bool? lit,
    bool? onHome,
    ShelfRule? rule,
    bool clearRule = false,
    List<ShelfItem>? items,
    int? position,
    List<ShelfGroup>? groups,
  }) => Shelf(
    id: id,
    name: name ?? this.name,
    wood: wood ?? this.wood,
    wall: wall ?? this.wall,
    lit: lit ?? this.lit,
    onHome: onHome ?? this.onHome,
    rule: clearRule ? null : (rule ?? this.rule),
    items: items ?? this.items,
    position: position ?? this.position,
    createdAt: createdAt,
    groups: groups ?? this.groups,
  );

  /// Что видно на полке: у полки по правилу книги берутся из [ruleBooks] (новые в конце),
  /// а предметы и развёрнутые книги стоят там, где их поставили.
  List<ShelfItem> shown(List<String> ruleBooks) {
    if (rule == null) return items;
    final wanted = ruleBooks.toSet();
    final kept = [
      for (final i in items)
        if (!i.isBook || wanted.contains(i.bookId)) i,
    ];
    final have = {for (final i in kept) i.bookId};
    return [
      ...kept,
      for (final id in ruleBooks)
        if (!have.contains(id)) ShelfItem.book(id),
    ];
  }
}

/// Минуты чтения и слушания по дням: цель на день и сколько дней подряд.
final class ReadingDays {
  const ReadingDays(this.seconds);

  static const empty = ReadingDays({});

  /// День `ГГГГ-ММ-ДД` → секунды чтения и слушания.
  final Map<String, int> seconds;

  /// День, засчитанный в серию: хотя бы минута.
  static const minimum = 60;

  static String key(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  int secondsOn(DateTime day) => seconds[key(day)] ?? 0;

  int minutesOn(DateTime day) => secondsOn(day) ~/ 60;

  bool read(DateTime day) => secondsOn(day) >= minimum;

  /// Сколько всего дней читали (открывает предметы для полок).
  int get total => seconds.values.where((s) => s >= minimum).length;

  /// Дней подряд до сегодня; сегодня ещё не читали — серия не прервана, считаем со вчера.
  int streak(DateTime today) {
    var day = DateTime(today.year, today.month, today.day);
    if (!read(day)) day = DateTime(day.year, day.month, day.day - 1);
    var n = 0;
    while (read(day)) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }
}
