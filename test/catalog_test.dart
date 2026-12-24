import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/screens/catalog_book_screen.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _card = {
  'id': 'srv1',
  'title': 'Белые ночи',
  'author': 'Фёдор Достоевский',
  'year': '1848',
  'genre': 'Русская классика',
  'voice': 'anna',
  'voiceName': 'Анна',
  'readyChapters': 2,
  'seconds': 6600,
  'complete': true,
};

/// Сервер с двумя жанрами. [access] — что можно этому слушателю: `full` или `sample`.
http.Client _server(String access) => MockClient((request) async {
  switch (request.url.path) {
    case '/v1/catalog':
      return _json({
        'access': access,
        'week': 'srv1',
        'genres': [
          {
            'id': 'classic',
            'name': 'Русская классика',
            'books': [
              {..._card, 'chapters': 2},
            ],
          },
          {
            'id': 'sf',
            'name': 'Фантастика',
            'books': [
              {'id': 'srv2', 'title': 'Аэлита', 'chapters': 1, 'readyChapters': 1, 'seconds': 60},
            ],
          },
        ],
      });
    case '/v1/catalog/srv1':
      return _json({
        ..._card,
        'access': access,
        'about': 'Четыре ночи и одно утро.',
        'excerpt': 'Была чудная ночь.',
        'excerptKind': 'Вступление',
        'chapters': [
          {
            'title': 'Ночь первая',
            'state': 'ready',
            'parts': [
              {'text': 'Была чудная ночь.', 'p': 0, 'ready': true, 'free': true},
            ],
          },
          {
            'title': 'Ночь вторая',
            'state': 'ready',
            'parts': [
              {'text': access == 'full' ? 'Вот я и дожил!' : '', 'p': 0, 'ready': true},
            ],
          },
        ],
      });
    case '/v1/voices':
      return _json({
        'voices': [
          {'id': 'anna', 'name': 'Анна'},
        ],
      });
  }
  return _json({'error': 'нет'}, 404);
});

void main() {
  Future<MemoryBookStore> open(WidgetTester tester, String access) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final folder = Directory.systemTemp.createTempSync('lumen-catalog');
    addTearDown(() => folder.deleteSync(recursive: true));
    final narration = NarrationController.silent()
      ..debugUseServer(
        VoiceServer(
          ServerLink.parse('https://voice.example.ts.net/#key=k')!,
          client: _server(access),
        ),
        voice: 'anna',
        cache: PhraseCache(folder),
      );
    addTearDown(narration.dispose);
    final store = MemoryBookStore();
    await tester.pumpWidget(LumenApp(store: store, narration: narration));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> openBook(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel(AppTab.catalog.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogBookScreen), findsOneWidget);
  }

  testWidgets('жанры карусели — и на главной, и в каталоге; жанр открывается целиком', (
    tester,
  ) async {
    await open(tester, 'full');
    expect(find.text('Русская классика'), findsOneWidget);
    expect(find.text('Фантастика'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(AppTab.catalog.label).last);
    await tester.pumpAndSettle();
    expect(find.text('Открыть'), findsOneWidget);
    await tester.tap(find.text('Русская классика').hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.text('1 книга'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Аэлита')).hitTestable(), findsNothing);
  });

  testWidgets('страница книги: автор, год, о чём и вступление; «Слушать» ставит в библиотеку', (
    tester,
  ) async {
    final store = await open(tester, 'full');
    await openBook(tester);
    expect(find.text('Фёдор Достоевский, 1848'), findsOneWidget);
    expect(find.text('Четыре ночи и одно утро.'), findsOneWidget);
    expect(find.text('1 ч 50 мин, 2 главы'), findsOneWidget);
    expect(find.text('Вступление'), findsOneWidget);
    expect(find.text('Послушать'), findsNothing);

    await tester.tap(find.text('Слушать'));
    await tester.pumpAndSettle();
    final book = (await store.watchBooks().first).single;
    expect((book.catalog!.id, book.catalog!.voice), ('srv1', 'Анна'));
    final full = (await store.book(book.id))!;
    expect(full.chapters.map((c) => c.title), ['Ночь первая', 'Ночь вторая']);
    expect(find.textContaining('Была чудная ночь.'), findsOneWidget);
  });

  testWidgets('без подписки: отрывок и способы купить, в библиотеку книга не попадает', (
    tester,
  ) async {
    final store = await open(tester, 'sample');
    await openBook(tester);
    expect(find.text('Послушать'), findsOneWidget);
    expect(find.text('Слушать'), findsNothing);
    // Магазина на этом устройстве нет — и цены отдельной книги нет.
    expect(find.textContaining('Купить навсегда'), findsNothing);

    await tester.tap(find.text('Слушать по подписке'));
    await tester.pumpAndSettle();
    expect(find.text('Как слушать'), findsOneWidget);
    expect(await store.watchBooks().first, isEmpty);
  });
}
