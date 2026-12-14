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

/// Что стоит на полке: книга (корешком или обложкой) или предмет.
final class ShelfItem {
  const ShelfItem.book(String this.bookId, {this.front = false}) : decor = null;
  const ShelfItem.decor(Decor this.decor) : bookId = null, front = false;

  final String? bookId;
  final Decor? decor;

  /// Книга стоит обложкой к читателю, а не корешком.
  final bool front;

  bool get isBook => bookId != null;

  ShelfItem turned() => ShelfItem.book(bookId!, front: !front);

  @override
  bool operator ==(Object other) =>
      other is ShelfItem && other.bookId == bookId && other.decor == decor && other.front == front;

  @override
  int get hashCode => Object.hash(bookId, decor, front);

  @override
  String toString() => isBook ? 'book($bookId${front ? ', front' : ''})' : 'decor(${decor!.name})';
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

  /// Книги полки по порядку.
  List<String> get bookIds => [
    for (final i in items)
      if (i.bookId != null) i.bookId!,
  ];

  bool contains(String bookId) => items.any((i) => i.bookId == bookId);

  /// Положить книгу в конец полки (если её там ещё нет).
  Shelf withBook(String bookId) =>
      contains(bookId) ? this : copyWith(items: [...items, ShelfItem.book(bookId)]);

  Shelf withoutBook(String bookId) => copyWith(
    items: [
      for (final i in items)
        if (i.bookId != bookId) i,
    ],
  );

  /// Переставить вещь с места [from] на место [to] (номера до перестановки).
  Shelf moved(int from, int to) {
    if (from < 0 || from >= items.length) return this;
    final list = [...items];
    final item = list.removeAt(from);
    final at = (to > from ? to - 1 : to).clamp(0, list.length);
    list.insert(at, item);
    return copyWith(items: list);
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
