/// Циклы, миры, жанры, теги и подборки библиотеки (Брэд, 29.12.2026): у каждой книги они записаны
/// в её [BookInfo], а здесь — всё, что делают сразу с несколькими книгами: собрать список,
/// переименовать, убрать, найти.
library;

import 'book.dart';
import 'book_info.dart';

enum BookGroupKind { series, world, genre, collection }

/// Книги с общей подписью: цикл, «Один мир», жанр (или свой тег `# на ночь`) или подборка.
final class BookGroup {
  const BookGroup(this.kind, this.name, this.books, {this.id});

  final BookGroupKind kind;
  final String name;

  /// Id мира: у двух миров может быть одно название. У остальных групп нет.
  final String? id;

  /// Как найти группу снова: мир — по id, остальные — по названию.
  String get key => id ?? labelKey(name);

  /// Id книг: в цикле — по номеру, в мире — по его списку, в остальных — по названию.
  final List<String> books;
}

List<String> _labels(BookInfo info, BookGroupKind kind) => switch (kind) {
  BookGroupKind.series => [if (info.series.trim().isNotEmpty) info.series.trim()],
  // Миры хранятся отдельно, а не в сведениях о книге.
  BookGroupKind.world => const [],
  BookGroupKind.genre => info.tags,
  BookGroupKind.collection => info.collections,
};

bool _has(BookInfo? info, BookGroupKind kind, String key) =>
    info != null && _labels(info, kind).any((l) => labelKey(l) == key);

/// Все группы вида [kind] среди книг [books], по алфавиту; свои теги — после жанров.
List<BookGroup> bookGroups(
  BookGroupKind kind,
  List<Book> books,
  Map<String, BookInfo> infos, {
  List<BookWorld> worlds = const [],
}) {
  if (kind == BookGroupKind.world) {
    final titles = {for (final b in books) b.id: b.title};
    return [for (final w in worlds) BookGroup(kind, w.title, w.order(infos, titles), id: w.id)]
      ..sort((a, b) => labelKey(a.name).compareTo(labelKey(b.name)));
  }
  final names = <String, String>{};
  final members = <String, List<Book>>{};
  for (final book in books) {
    final info = infos[book.id];
    if (info == null) continue;
    final seen = <String>{};
    for (final label in _labels(info, kind)) {
      final key = labelKey(label);
      if (key.isEmpty || !seen.add(key)) continue;
      names.putIfAbsent(key, () => label);
      (members[key] ??= []).add(book);
    }
  }
  int byTitle(Book a, Book b) => labelKey(a.title).compareTo(labelKey(b.title));
  int byNumber(Book a, Book b) {
    final c = (infos[a.id]?.seriesNumber ?? double.infinity).compareTo(
      infos[b.id]?.seriesNumber ?? double.infinity,
    );
    return c != 0 ? c : byTitle(a, b);
  }

  int tag(String key) => key.startsWith('#') ? 1 : 0;
  final keys = names.keys.toList()
    ..sort((a, b) => tag(a) != tag(b) ? tag(a) - tag(b) : a.compareTo(b));
  return [
    for (final key in keys)
      BookGroup(kind, names[key]!, [
        for (final b in members[key]!..sort(kind == BookGroupKind.series ? byNumber : byTitle))
          b.id,
      ]),
  ];
}

/// Сделать так, чтобы в группе были ровно книги [books]. [from] — прежнее название (`null` —
/// группа новая), [to] — новое (`null` — убрать у всех). [numbers] — номера книг в цикле.
/// Возвращает только изменившиеся сведения.
///
/// Когда новое название уже занято, группы сливаются: книги, которые там уже были, остаются.
Map<String, BookInfo> regroup(
  BookGroupKind kind,
  Map<String, BookInfo> infos, {
  String? from,
  String? to,
  Set<String> books = const {},
  Map<String, double?> numbers = const {},
}) {
  assert(kind != BookGroupKind.world, 'Мир меняют через BookWorld');
  final old = from == null ? null : labelKey(from);
  final name = to?.trim();
  final out = <String, BookInfo>{};
  for (final id in {...infos.keys, ...books}) {
    final info = infos[id] ?? BookInfo.none;
    final inside = name != null && name.isNotEmpty && books.contains(id);
    final was = old != null && _has(info, kind, old);
    if (!inside && !was) continue;
    final BookInfo next;
    if (kind == BookGroupKind.series) {
      next = inside
          ? info.copyWith(
              series: name,
              seriesNumber: numbers[id],
              clearSeriesNumber: numbers.containsKey(id) && numbers[id] == null,
            )
          : info.copyWith(series: '', clearSeriesNumber: true);
    } else {
      final labels = <String>[];
      final seen = <String>{};
      for (final l in _labels(info, kind)) {
        final mine = labelKey(l) == old;
        if (mine && !inside) continue;
        final label = mine ? name! : l;
        if (seen.add(labelKey(label))) labels.add(label);
      }
      if (inside && seen.add(labelKey(name))) labels.add(name);
      next = kind == BookGroupKind.genre
          ? info.copyWith(tags: labels)
          : info.copyWith(collections: labels);
    }
    if (next != info) out[id] = next;
  }
  return out;
}

/// «Одни миры» после смены названия цикла [from] на [to] (`null` — цикла больше нет): только
/// изменившиеся; мир без частей — убрать.
List<BookWorld> renameInWorlds(List<BookWorld> worlds, String from, String? to) {
  final old = labelKey(from);
  final out = <BookWorld>[];
  for (final world in worlds) {
    final parts = <WorldPart>[];
    for (final p in world.parts) {
      final mine = p.series != null && labelKey(p.series!) == old;
      if (mine && to == null) continue;
      final part = mine ? WorldPart.series(to!) : p;
      final twin = part.series == null
          ? parts.contains(part)
          : parts.any((x) => x.series != null && labelKey(x.series!) == labelKey(part.series!));
      if (!twin) parts.add(part);
    }
    final next = world.copyWith(parts: parts);
    if (next != world) out.add(next);
  }
  return out;
}

/// Подходит ли книга под запрос: каждое слово есть в названии, авторе, цикле, мире ([worlds]),
/// жанрах, тегах или подборках. Пустому запросу подходит всё.
bool bookMatches(Book book, BookInfo? info, String query, {List<BookWorld> worlds = const []}) {
  final text = labelKey(
    [
      book.title,
      book.author ?? '',
      if (info != null) ...[info.series, ...info.tags, ...info.collections],
      for (final w in worlds)
        if (w.includes(book.id, info)) w.title,
    ].join('\n'),
  );
  return labelKey(query).split(RegExp(r'\s+')).every(text.contains);
}
