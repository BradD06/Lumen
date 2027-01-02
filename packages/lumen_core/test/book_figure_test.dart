import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  BookFigure figure(List<String> titles, [String author = '']) =>
      BookFigure(id: 'f', name: 'Фигурка', titles: titles, author: author, hash: 'a1');

  test('книга узнаётся, как бы её ни записали в файле', () {
    final sails = figure(['Алые паруса', 'Scarlet Sails'], 'Александр Грин');
    for (final (title, author) in [
      ('Алые паруса', 'Александр Грин'),
      ('АЛЫЕ ПАРУСА', 'Грин А. С.'),
      ('«Алые паруса» (феерия)', 'Грин Александр Степанович'),
      ('Александр Грин - Алые паруса', null),
      ('Алые паруса', ''),
      ('Scarlet Sails', 'Alexander Grin'),
    ]) {
      expect(sails.isFor(title, author), isTrue, reason: '$title / $author');
    }
    expect(figure(['Елка']).isFor('Ёлка', 'кто угодно'), isTrue);
    expect(
      figure(['Анна Каренина'], 'Лев Толстой').isFor('Анна Каренина', 'Л. Н. Толстой'),
      isTrue,
    );
  });

  test('за чужую книгу фигурки нет', () {
    final dune = figure(['Дюна'], 'Фрэнк Герберт');
    expect(dune.isFor('Мессия Дюны', 'Фрэнк Герберт'), isFalse);
    expect(dune.isFor('Дюна. Мессия Дюны', 'Фрэнк Герберт'), isFalse);
    expect(dune.isFor('Дюна', 'Брайан Герберт'), isFalse, reason: 'однофамилец');
    expect(dune.isFor('Дюна', 'Иван Петров'), isFalse);
    expect(
      figure(['...']).isFor('?!', null),
      isFalse,
      reason: 'пустое название ни к чему не подходит',
    );
  });

  test('список с сервера: лишнее и кривое не мешает', () {
    final list = BookFigure.parseList(
      '{"figures":[{"id":"a-1","name":"Корабль","titles":["Алые паруса",5],"author":"Грин",'
      '"hash":"0f","width":200,"height":400},{"id":"../x","name":"","titles":[],"hash":"1"},7]}',
    );
    expect(list.single.titles, ['Алые паруса']);
    expect(list.single.aspect, .5);
    expect(BookFigure.parseList('не json'), isEmpty);
    expect(BookFigure.parseList(null), isEmpty);
  });
}
