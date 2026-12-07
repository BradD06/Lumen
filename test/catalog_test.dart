import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Сервер с одной книгой: первая глава озвучена, вторая озвучивается, третья нет.
VoiceServer catalogServer() => VoiceServer(
  ServerLink.parse('https://voice.example.ts.net/#key=k')!,
  client: MockClient((request) async {
    final path = request.url.path;
    if (path == '/v1/catalog') {
      return _json({
        'visible': true,
        'categories': [
          {
            'id': 'classic',
            'name': 'Русская классика',
            'books': [
              {
                'id': 'srv1',
                'title': 'Белые ночи',
                'author': 'Достоевский',
                'voice': 'anna',
                'voiceName': 'Анна',
                'chapters': 3,
                'readyChapters': 1,
                'seconds': 610,
                'complete': false,
              },
            ],
          },
        ],
      });
    }
    if (path == '/v1/catalog/srv1') {
      return _json({
        'id': 'srv1',
        'title': 'Белые ночи',
        'author': 'Достоевский',
        'voice': 'anna',
        'chapters': [
          {
            'title': 'Ночь первая',
            'state': 'ready',
            'seconds': 610,
            'parts': [
              {'text': 'Была чудная ночь.', 'p': 0, 'ready': true},
            ],
          },
          {
            'title': 'Ночь вторая',
            'state': 'working',
            'seconds': 0,
            'parts': [
              {'text': 'Вот я и дожил!', 'p': 0},
            ],
          },
          {
            'title': 'Ночь третья',
            'state': 'none',
            'seconds': 0,
            'parts': [
              {'text': 'Сегодня был грустный день.', 'p': 0},
            ],
          },
        ],
      });
    }
    return _json({'error': 'нет'}, 404);
  }),
);

void main() {
  testWidgets('каталог: видно, какие главы озвучены; неозвученные не открываются', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = MemoryBookStore();
    final narration = NarrationController.silent()..attachServer(catalogServer());
    await tester.pumpWidget(LumenApp(store: store, narration: narration));
    await tester.tap(find.bySemanticsLabel(AppTab.catalog.label));
    await tester.pumpAndSettle();
    expect(find.text('Русская классика'), findsOneWidget);
    expect(find.text('Глав готово: 1 из 3'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^Белые ночи')));
    await tester.pumpAndSettle();
    expect(find.text('Ночь первая'), findsOneWidget);
    expect(find.text('10 мин'), findsOneWidget);
    expect(find.text('Озвучивается'), findsOneWidget);
    expect(find.text('Не озвучена'), findsOneWidget);
    expect(find.textContaining('Озвучено глав: 1 из 3'), findsOneWidget);

    // Неозвученная глава не нажимается.
    await tester.tap(find.text('Ночь третья'));
    await tester.pumpAndSettle();
    expect(await store.watchBooks().first, isEmpty);

    await tester.tap(find.text('Слушать'));
    await tester.pumpAndSettle();
    final books = await store.watchBooks().first;
    expect(books.single.catalog, const CatalogSource(id: 'srv1', voice: 'anna'));
    expect(find.text('Была чудная ночь.'), findsOneWidget);

    // В «Главах» плеера неозвученные главы видны, но не открываются.
    await tester.tap(find.byTooltip('Плеер и настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Главы'));
    await tester.pumpAndSettle();
    expect(find.text('Не озвучена'), findsOneWidget);
    await tester.tap(find.text('Ночь третья').last);
    await tester.pumpAndSettle();
    expect(find.text('Была чудная ночь.'), findsWidgets);
    expect(find.text('Сегодня был грустный день.'), findsNothing);
    expect(narration.chapterAvailable(books.single, 0), isTrue);
    expect(narration.chapterAvailable(books.single, 1), isFalse);
  });
}
