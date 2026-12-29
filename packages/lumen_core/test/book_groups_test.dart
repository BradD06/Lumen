import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  const books = [
    Book(id: 'a', title: 'Мессия Дюны', author: 'Фрэнк Герберт'),
    Book(id: 'b', title: 'Дюна', author: 'Фрэнк Герберт'),
    Book(id: 'c', title: 'Мёртвые души', author: 'Николай Гоголь'),
  ];
  const infos = {
    'a': BookInfo(series: 'Хроники Арракиса', seriesNumber: 2, tags: ['Фантастика', '# на ночь']),
    'b': BookInfo(series: 'хроники арракиса ', seriesNumber: 1, tags: ['Фантастика']),
    'c': BookInfo(tags: ['Плутовской роман'], collections: ['На зиму']),
  };

  List<(String, List<String>)> groups(BookGroupKind kind, Map<String, BookInfo> infos) => [
    for (final g in bookGroups(kind, books, infos)) (g.name, g.books),
  ];

  test('циклы, жанры и подборки собираются из книг', () {
    expect(groups(BookGroupKind.series, infos).single.$2, ['b', 'a']);
    expect(groups(BookGroupKind.genre, infos).map((g) => g.$1), [
      'Плутовской роман',
      'Фантастика',
      '# на ночь',
    ]);
    expect(groups(BookGroupKind.collection, infos).single.$1, 'На зиму');
  });

  test('поиск: по циклу, жанру и подборке, слова в любом порядке, ё = е', () {
    List<String> found(String q) => [
      for (final b in books)
        if (bookMatches(b, infos[b.id], q)) b.id,
    ];
    expect(found('арракис'), ['a', 'b']);
    expect(found('герберт мессия'), ['a']);
    expect(found('мертвые'), ['c']);
    expect(found('на зиму'), ['c']);
    expect(found('плутовской'), ['c']);
    expect(found(' '), ['a', 'b', 'c']);
    expect(found('нет такой'), isEmpty);
  });

  test('цикл правится у всех книг: название, номера, состав', () {
    final changed = regroup(
      BookGroupKind.series,
      infos,
      from: 'Хроники Арракиса',
      to: 'Дюна',
      books: {'b', 'c'},
      numbers: {'b': 1.5, 'c': null},
    );
    expect(changed['a']!.series, '');
    expect(changed['a']!.seriesNumber, isNull);
    expect(changed['a']!.tags, infos['a']!.tags);
    expect((changed['b']!.series, changed['b']!.seriesNumber), ('Дюна', 1.5));
    expect((changed['c']!.series, changed['c']!.seriesNumber), ('Дюна', null));
  });

  test('жанр: переименовать на том же месте, слить с готовым, убрать', () {
    final renamed = regroup(
      BookGroupKind.genre,
      infos,
      from: 'Фантастика',
      to: 'Космос',
      books: {'a', 'b'},
    );
    expect(renamed['a']!.tags, ['Космос', '# на ночь']);
    expect(renamed.containsKey('c'), isFalse);

    final merged = regroup(
      BookGroupKind.genre,
      const {
        'a': BookInfo(tags: ['Космос', 'Фантастика']),
        'b': BookInfo(tags: ['Космос']),
      },
      from: 'Фантастика',
      to: 'Космос',
      books: {'a'},
    );
    expect(merged.keys, ['a']);
    expect(merged['a']!.tags, ['Космос']);

    expect(regroup(BookGroupKind.genre, infos, from: '# на ночь')['a']!.tags, ['Фантастика']);
  });

  test('новая подборка: книга без сведений тоже входит, повтор ничего не меняет', () {
    final made = regroup(BookGroupKind.collection, const {}, to: 'Отпуск', books: {'a'});
    expect(made['a']!.collections, ['Отпуск']);
    expect(BookInfo.fromJson(made['a']!.toJson()), made['a']);
    expect(
      regroup(BookGroupKind.collection, made, from: 'Отпуск', to: 'Отпуск', books: {'a'}),
      isEmpty,
    );
  });

  test('«Один мир» идёт за названием цикла', () {
    const world = BookWorld(
      id: 'w',
      title: 'Мир',
      parts: [WorldPart.series('Дюна'), WorldPart.book('c')],
    );
    expect(renameInWorlds([world], 'дюна', 'Арракис').single.parts.first.series, 'Арракис');
    expect(renameInWorlds([world], 'Дюна', null).single.parts, const [WorldPart.book('c')]);
    expect(renameInWorlds([world], 'Другой', null), isEmpty);
  });
}
