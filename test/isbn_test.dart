import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/library/book_editor.dart';
import 'package:lumen/library/book_finder.dart';
import 'package:lumen/library/library_scope.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

final _isbn = Isbn.tryParse('978-5-17-118366-0')!;

/// Картинка с шумом: больше килобайта, как настоящая обложка.
final _cover = () {
  final picture = img.Image(width: 80, height: 120);
  for (final p in picture) {
    p.setRgb(p.x * 37 % 256, p.y * 91 % 256, p.x * p.y % 256);
  }
  return img.encodeJpg(picture);
}();

http.Response _json(Object? body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

/// Ответы Фантлаба, как их отдаёт api.fantlab.ru.
http.Response? _fantlab(http.Request r) => switch (r.url.path) {
  '/search-editions' => _json([
    // Другой номер: поиск у них нестрогий.
    {'edition_id': 1, 'isbn': '978-5-17-087888-8', 'name': 'Анна Каренина', 'correct': 2},
    {
      'edition_id': 504013,
      'isbn': ' 978-5-17-118366-0',
      'name': 'Будущее (доп. тираж)',
      'autors': '',
      'correct': 1,
      'year': 2021,
    },
    {
      'edition_id': 255136,
      'isbn': '978-5-17-118366-0',
      'name': 'Будущее',
      'autors': '[autor=148]Дмитрий Глуховский[/autor]',
      'correct': 2,
      'year': 2019,
    },
  ]),
  '/edition/255136' => _json({'pages': 480, 'image': '/images/editions/big/255136?r=1'}),
  '/images/editions/big/255136' => http.Response.bytes(
    _cover,
    200,
    headers: {'content-type': 'image/jpeg'},
  ),
  '/search-works' => _json([
    {
      'work_id': 7,
      'rusname': 'Такое будущее (рецензия)',
      'all_autor_rusname': 'Дмитрий Глуховский',
    },
    {'work_id': 8, 'rusname': 'Будущее', 'all_autor_rusname': 'Иван Другой'},
    {'work_id': '384361', 'rusname': 'Будущее', 'all_autor_rusname': 'Дмитрий Глуховский'},
  ]),
  '/work/384361' => _json({
    'work_description': 'Они получили [b]вечность[/b].\r\nИ <a href="/work1">потеряли</a> смерть.',
  }),
  _ => null,
};

BookFinder _finder(http.Response? Function(http.Request) answer, [List<Uri>? asked]) => BookFinder(
  client: () => MockClient((r) async {
    asked?.add(r.url);
    return answer(r) ?? http.Response('', 404);
  }),
);

void main() {
  test('Фантлаб: берётся издание с тем же номером, разметка сайта убрана', () async {
    final asked = <Uri>[];
    final found = (await _finder(_fantlab, asked).find(_isbn))!;
    expect(found.title, 'Будущее');
    expect(found.author, 'Дмитрий Глуховский');
    expect(found.year, 2019);
    expect(found.pages, 480);
    expect(found.description, 'Они получили вечность.\nИ потеряли смерть.');
    expect(found.cover, _cover);
    expect(found.sources, ['Фантлаб']);
    expect(asked.where((u) => u.host == 'api.fantlab.ru'), hasLength(4));
  });

  test('Open Library дополняет, а русское название латиницей не берётся', () async {
    http.Response? answer(http.Request r) => r.url.path == '/api/books'
        ? _json({
            r.url.queryParameters['bibkeys']!: {
              'title': 'Bydyshee',
              'authors': [
                {'name': 'Glukhovsky'},
              ],
              'publish_date': 'Oct 13, 2006',
              'number_of_pages': 320,
            },
          })
        : null;
    final russian = (await _finder(answer).find(_isbn))!;
    expect((russian.title, russian.author), ('', ''));
    expect((russian.year, russian.pages), (2006, 320));
    expect(russian.sources, ['Open Library']);
    final foreign = (await _finder(answer).find(Isbn.tryParse('9780547928227')!))!;
    expect((foreign.title, foreign.author), ('Bydyshee', 'Glukhovsky'));
  });

  test('Описание Open Library — из произведения, если у издания его нет', () async {
    final found = await _finder(
      (r) => switch (r.url.path) {
        '/api/books' => _json({
          'ISBN:9780547928227': {'title': 'The Hobbit'},
        }),
        '/isbn/9780547928227.json' => _json({
          'works': [
            {'key': '/works/OL27482W'},
          ],
        }),
        '/works/OL27482W.json' => _json({
          'description': {'type': '/type/text', 'value': 'A tale of high adventure.'},
        }),
        _ => null,
      },
    ).find(Isbn.tryParse('9780547928227')!);
    expect(found!.description, 'A tale of high adventure.');
  });

  test('Нет в базах — null, базы молчат — понятная ошибка', () async {
    expect(await _finder((_) => null).find(_isbn), isNull);
    expect(
      _finder((_) => http.Response('', 500)).find(_isbn),
      throwsA(isA<FinderException>().having((e) => e.message, 'message', contains('интернет'))),
    );
    // Одна не ответила: «такой книги нет» сказать нельзя.
    expect(
      _finder((r) => r.url.host == 'openlibrary.org' ? http.Response('', 503) : null).find(_isbn),
      throwsA(isA<FinderException>().having((e) => e.message, 'message', contains('не ответила'))),
    );
  });

  Future<MemoryBookStore> open(
    WidgetTester tester, {
    BookFinder? finder,
    Future<Isbn?> Function(BuildContext)? scan,
    BookInfo info = BookInfo.none,
  }) async {
    tester.view.physicalSize = const Size(1179, 5400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    final book = parsePlainText('Глава 1\n\nТекст.', title: 'budushee_fb2').toBook('b1');
    await store.save(book);
    await store.saveInfo('b1', info);
    await tester.pumpWidget(
      LibraryScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BookEditor(book: book, finder: finder, scan: scan),
                ),
              ),
              child: const Text('открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('открыть'));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('Штрихкод → книга нашлась → подставлено пустое, своё не затёрто', (tester) async {
    final store = await open(
      tester,
      finder: _finder(_fantlab),
      scan: (_) async => _isbn,
      info: const BookInfo(pages: 500),
    );
    await tester.tap(find.bySemanticsLabel('Сканировать штрихкод'));
    await tester.pumpAndSettle();
    expect(find.text('Нашлась книга'), findsOneWidget);
    expect(find.textContaining('Источник: Фантлаб'), findsOneWidget);
    expect(find.text('сейчас: 500'), findsOneWidget);
    // Название из имени файла меняем сами, страницы оставляем свои.
    await tester.tap(find.bySemanticsLabel('Название: Будущее'));
    await tester.pumpAndSettle();
    // Обложка сжимается в отдельном изоляте: ему нужно настоящее время.
    await tester.runAsync(() async {
      await tester.tap(find.text('Подставить'));
      for (
        var i = 0;
        i < 100 && find.bySemanticsLabel('Обложка как была').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle();

    final book = (await store.watchBooks().first).single;
    expect((book.title, book.author), ('Будущее', 'Дмитрий Глуховский'));
    final info = (await store.watchInfos().first)['b1']!;
    expect(info.isbn, '9785171183660');
    expect((info.year, info.pages), (2019, 500));
    expect(info.description, contains('вечность'));
    final look = (await store.watchLooks().first)['b1']!;
    expect(look.cover, CoverSource.picture);
    expect(await store.readPicture(look.coverPicture!), isNotNull);
  });

  testWidgets('Опечатка в номере и ненайденная книга: сообщение, поля не меняются', (tester) async {
    final asked = <Uri>[];
    await open(tester, finder: _finder((_) => null, asked), scan: (_) async => null);
    final field = find.widgetWithText(TextField, '978-5-…');
    await tester.enterText(field, '978-5-17-118366-1');
    await tester.pump();
    await tester.tap(find.text('Заполнить по номеру'));
    await tester.pumpAndSettle();
    expect(find.textContaining('В номере ошибка'), findsOneWidget);
    expect(asked, isEmpty);
    await tester.enterText(find.byType(TextField).at(4), '978-5-17-118366-0');
    await tester.pump();
    await tester.tap(find.text('Заполнить по номеру'));
    await tester.pumpAndSettle();
    expect(find.textContaining('этой книги нет'), findsOneWidget);
    expect(find.text('Нашлась книга'), findsNothing);
    expect(find.text('Заполнить по номеру'), findsOneWidget);
  });
}
