import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/app.dart';
import 'package:lumen/figures/book_figures.dart';
import 'package:lumen/figures/figure_views.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

const _ship = BookFigure(
  id: 'ship',
  name: 'Корабль',
  titles: ['Алые паруса'],
  author: 'Александр Грин',
  hash: 'a1',
  aspect: .5,
);

Book _book(String id, String title, [String? author]) => Book(
  id: id,
  title: title,
  author: author,
  chapters: [
    Chapter.fromParagraphs(id: '$id/0', title: 'I', paragraphs: const ['Текст.']),
  ],
);

final _png = Uint8List.fromList(img.encodePng(img.Image(width: 10, height: 20, numChannels: 4)));

void main() {
  late MemoryBookStore store;
  late MemoryPrefs prefs;
  late List<String> asked;
  late bool online;
  Directory? folder;

  setUp(() async {
    store = MemoryBookStore();
    prefs = MemoryPrefs();
    asked = [];
    online = true;
    folder = await Directory.systemTemp.createTemp('figures');
    await store.save(_book('dune', 'Дюна', 'Фрэнк Герберт'));
    await store.save(_book('sails', 'Алые паруса', 'Грин А. С.'));
  });
  tearDown(() => folder?.delete(recursive: true));

  final server = VoiceServer(
    ServerLink(baseUrl: Uri.parse('http://x')),
    isOnline: () async => true,
    client: MockClient((request) async {
      asked.add(request.url.path);
      if (!online) throw http.ClientException('нет сети');
      if (request.url.path == '/v1/figures/ship/a1') return http.Response.bytes(_png, 200);
      if (request.url.path != '/v1/figures') return http.Response('{}', 404);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'figures': [
              {
                'id': _ship.id,
                'name': _ship.name,
                'titles': _ship.titles,
                'author': _ship.author,
                'hash': _ship.hash,
                'width': 10,
                'height': 20,
              },
            ],
          }),
        ),
        200,
      );
    }),
  );

  BookFigures figures({bool Function()? hold}) {
    final made = BookFigures(
      prefs: prefs,
      server: () => server,
      folder: Future.value(folder),
      hold: hold ?? () => false,
      delay: Duration.zero,
    );
    addTearDown(made.dispose);
    return made;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 120));

  /// Дождаться, сколько бы ни заняло: на загруженной машине файлы пишутся небыстро.
  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 250 && !ready(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(ready(), isTrue);
  }

  Future<List<ShelfItem>> items() async =>
      Shelf.common(await store.watchShelves().first, await store.watchBooks().first).items;

  Future<void> finish(String id) async {
    await store.saveProgress(id, 0, 1);
    await store.noteFinished(id);
  }

  test('дочитали выбранную книгу — фигурка встаёт на полку рядом с ней, один раз', () async {
    final f = figures()..attach(store);
    await until(() => f.picture(_ship) != null);
    expect(f.of(_book('x', 'Дюна')), isNull);
    expect(f.picture(f.of(_book('x', 'Алые паруса'))!), _png, reason: 'видно заранее');
    expect(f.arrived.value, isEmpty);

    await finish('dune');
    await settle();
    expect((await items()).any((i) => i.figure != null), isFalse, reason: 'за эту книгу не дают');

    await finish('sails');
    await until(() => f.arrived.value.isNotEmpty);
    final given = f.arrived.value.single;
    expect((given.$1.name, given.$2.id), ('Корабль', 'sails'));
    var shelf = await items();
    final at = shelf.indexWhere((i) => i.figure != null);
    expect(shelf[at - 1].bookId, 'sails');
    expect(shelf[at].figure!.aspect, .5);
    await until(() => f.isOnShelf(_ship));
    expect(asked.where((p) => p.endsWith('/a1')).length, 1);

    // Убрали с полки: сама не возвращается, даже после перезапуска; по кнопке — да.
    final common = Shelf.common(await store.watchShelves().first, await store.watchBooks().first);
    await store.saveShelf(
      common.copyWith(
        items: [
          for (final i in shelf)
            if (i.figure == null) i,
        ],
      ),
    );
    final again = figures()..attach(store);
    await until(() => again.picture(_ship) != null);
    await settle();
    expect(again.arrived.value, isEmpty);
    expect((await items()).any((i) => i.figure != null), isFalse);
    expect((again.isGiven(_ship), again.isOnShelf(_ship)), (true, false));
    expect(await again.putBack(_ship, _book('sails', 'Алые паруса')), isTrue);
    shelf = await items();
    expect(shelf.where((i) => i.figure != null).length, 1);
  });

  test('без сети фигурку дают из того, что уже скачано', () async {
    final first = figures(hold: () => true)..attach(store);
    await until(() => first.picture(_ship) != null);
    online = false;
    // Вторая копия — приложение после перезапуска.
    await store.saveProgress('sails', 0, 1);
    final later = figures()..attach(store);
    await until(() => later.arrived.value.length == 1);
  });

  test('картинка ещё не скачалась — фигурка приходит, когда появится сеть', () async {
    await finish('sails');
    online = false;
    final f = figures()..attach(store);
    await settle();
    expect(f.arrived.value, isEmpty);
    online = true;
    await f.refresh();
    await until(() => f.arrived.value.length == 1);
  });

  test('своя отметка «Дочитана» фигурку не даёт', () async {
    final f = figures()..attach(store);
    await store.saveInfo('sails', const BookInfo(status: ReadStatus.finished));
    await settle();
    expect(f.arrived.value, isEmpty);
  });

  test('пока полка с других устройств не пришла, ничего не вручается', () async {
    await finish('sails');
    final f = figures(hold: () => true)..attach(store);
    await settle();
    expect(f.arrived.value, isEmpty);
    expect(prefs.keys, isEmpty);
    expect(await store.watchShelves().first, isEmpty);
  });

  testWidgets('на книге видно обещанную фигурку, за дочитанную — поздравление', (tester) async {
    late BookFigures f;
    await tester.runAsync(() async {
      f = figures()..attach(store);
      await until(() => f.picture(_ship) != null);
    });
    final book = _book('sails', 'Алые паруса', 'Грин А. С.');
    Widget bar() => MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: f,
          builder: (_, _) => FigureBar.of(f, book) ?? const Text('пусто'),
        ),
      ),
    );
    await tester.pumpWidget(bar());
    expect(find.text('За эту книгу есть фигурка'), findsOneWidget);
    await tester.runAsync(() async {
      await finish('sails');
      await until(() => f.arrived.value.isNotEmpty && f.isOnShelf(_ship));
    });
    await tester.pump();
    expect(find.text('пусто'), findsOneWidget);

    final narration = NarrationController.silent();
    await tester.pumpWidget(LumenApp(store: store, narration: narration));
    await tester.pump(const Duration(seconds: 1));
    narration.figures.arrived.value = f.arrived.value;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Корабль'), findsOneWidget);
    expect(find.textContaining('«Алые паруса» пройдена до конца'), findsOneWidget);
    await tester.tap(find.text('Показать на полке'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Корабль'), findsNothing);
    expect(narration.figures.arrived.value, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
