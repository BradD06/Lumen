import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/reader/full_player.dart';
import 'package:lumen/reading/reader_controls.dart';
import 'package:lumen/library/book_look_art.dart' show BookSpine;
import 'package:image/image.dart' as img;
import 'package:lumen/shelves/figure.dart';
import 'package:lumen/library/widgets.dart' show ThickSlider;
import 'package:lumen/shelves/gap_art.dart';
import 'package:lumen/shelves/hang_art.dart';
import 'package:lumen/shelves/plaque_art.dart';
import 'package:lumen/shelves/shelf_art.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// Предметы на второй ряд полки.
const _plants = [
  ShelfItem.decor(Decor.plant),
  ShelfItem.decor(Decor.plant),
  ShelfItem.decor(Decor.plant),
  ShelfItem.decor(Decor.plant),
  ShelfItem.decor(Decor.plant),
  ShelfItem.decor(Decor.plant),
];

void main() {
  Future<MemoryBookStore> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    await store.save(
      parsePlainText(
        'Глава 1\n\nНочь была тиха.\n\nГлава 2\n\nНаступило утро.',
        title: 'Тихая ночь',
      ).toBook('b1', addedAt: DateTime(2026, 12, 1)),
    );
    return store;
  }

  /// Общая полка, как её сохранили.
  Future<Shelf> common(MemoryBookStore store) async =>
      (await store.watchShelves().first).firstWhere((s) => s.id == Shelf.commonId);

  testWidgets('в библиотеке одна общая полка со всеми книгами, её украшают', (tester) async {
    final store = await phone(tester);
    await store.save(
      parsePlainText('Глава 1\n\nТекст.', title: 'Вторая').toBook('b2', addedAt: DateTime(2026)),
    );
    const old = Shelf(
      id: 's1',
      name: 'На лето',
      wood: ShelfWood.oak,
      items: [ShelfItem.book('b1', group: 'g')],
      groups: [ShelfGroup(id: 'g', name: 'Фэнтези')],
    );
    await store.saveShelf(old);
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);

    // Ни названий полок, ни табличек; книга, которой не было на полке, стоит там же.
    for (final gone in ['На лето', 'Без полки', 'Фэнтези']) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.byType(ShelfArt), findsOneWidget);
    expect(find.byType(BookSpine), findsNWidgets(2));
    // Просмотр ничего не записывает.
    expect((await store.watchShelves().first).single.id, 's1');

    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    expect(find.text('2 книги · Дуб'), findsOneWidget);
    expect(find.text('Группы'), findsNothing);
    // Убрать книгу с полки нельзя: на ней все книги библиотеки.
    expect(find.bySemanticsLabel(RegExp('^Убрать')), findsNothing);
    await tester.tap(find.bySemanticsLabel('Растение'));
    await tester.pumpAndSettle();
    expect((await common(store)).items, const [
      ShelfItem.book('b1'),
      ShelfItem.book('b2'),
      ShelfItem.decor(Decor.plant),
    ]);
    // Прежняя полка осталась в базе, как была.
    final kept = (await store.watchShelves().first).firstWhere((x) => x.id == 's1');
    expect(kept.items, old.items);
    expect(kept.groups, old.groups);

    await tester.tap(find.text('Полка'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Графит'));
    await tester.pumpAndSettle();
    expect((await common(store)).wood, ShelfWood.graphite);

    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('Библиотека'), findsWidgets);
  });

  testWidgets('книги цикла рядом, по номерам, табличка под серединой', (tester) async {
    final store = await phone(tester);
    for (final (id, title) in [('b2', 'Прилив'), ('b3', 'Отлив'), ('b4', 'Чужая')]) {
      await store.save(
        parsePlainText('Глава 1\n\nТекст.', title: title).toBook(id, addedAt: DateTime(2026)),
      );
    }
    await store.saveInfo('b1', const BookInfo(series: 'Море', seriesNumber: 3));
    await store.saveInfo('b2', const BookInfo(series: 'Море', seriesNumber: 2));
    await store.saveInfo('b3', const BookInfo(series: 'Море', seriesNumber: 1));
    await store.saveShelf(
      const Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [
          ShelfItem.book('b1'),
          ShelfItem.book('b4'),
          ShelfItem.book('b2'),
          ShelfItem.book('b3'),
        ],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);

    Rect spine(String id) =>
        tester.getRect(find.byWidgetPredicate((w) => w is BookSpine && w.id == id));
    final books = spine('b3').expandToInclude(spine('b1'));
    expect(spine('b3').left, lessThan(spine('b2').left));
    expect(spine('b2').left, lessThan(spine('b1').left));
    expect(spine('b1').right, lessThan(spine('b4').left));
    final plaque = tester.getRect(find.byType(Plaque));
    expect(find.text('Море'), findsOneWidget);
    expect(plaque.center.dx, closeTo(books.center.dx, 1));
    expect(plaque.top, greaterThanOrEqualTo(books.bottom));
    // Новый порядок сохранён, группа — нет.
    expect((await common(store)).bookIds, ['b3', 'b2', 'b1', 'b4']);
    expect((await common(store)).groups, isEmpty);

    // Номер поменяли — книги переставились сами.
    await store.saveInfo('b1', const BookInfo(series: 'Море', seriesNumber: .5));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(spine('b1').left, lessThan(spine('b3').left));

    // В «Украсить» группы тоже не попадают на диск.
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    expect(find.byType(Plaque), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Растение'));
    await tester.pumpAndSettle();
    final saved = await common(store);
    expect(saved.bookIds, ['b1', 'b3', 'b2', 'b4']);
    expect(saved.items.last.decor, Decor.plant);
    expect(saved.groups, isEmpty);
  });

  /// Книги цикла «Море» (b2, b3 — по номерам) между одиночными b1 и b4.
  Future<MemoryBookStore> cycleBetween(WidgetTester tester) async {
    final store = await phone(tester);
    for (final (id, title) in [('b2', 'Прилив'), ('b3', 'Отлив'), ('b4', 'Чужая')]) {
      await store.save(
        parsePlainText('Глава 1\n\nТекст.', title: title).toBook(id, addedAt: DateTime(2026)),
      );
    }
    await store.saveInfo('b2', const BookInfo(series: 'Море', seriesNumber: 1));
    await store.saveInfo('b3', const BookInfo(series: 'Море', seriesNumber: 2));
    await store.saveShelf(
      Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [for (var i = 1; i <= 4; i++) ShelfItem.book('b$i')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    return store;
  }

  Finder spineOfBook(String id) => find.byWidgetPredicate((w) => w is BookSpine && w.id == id);

  /// Зажать в [from] и перенести в [to].
  Future<void> holdAndMove(WidgetTester tester, Offset from, Offset to) async {
    final finger = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 350));
    await finger.moveTo(Offset.lerp(from, to, .5)!);
    await tester.pump();
    await finger.moveTo(to);
    await tester.pump();
    await finger.up();
    await tester.pumpAndSettle();
  }

  testWidgets('книгу зажали и переставили прямо в библиотеке; за книгой цикла едет весь цикл', (
    tester,
  ) async {
    final store = await cycleBetween(tester);
    Rect at(String id) => tester.getRect(spineOfBook(id));

    // Одиночная книга — в конец.
    await holdAndMove(tester, at('b1').center, at('b4').centerRight + const Offset(30, 0));
    expect((await common(store)).bookIds, ['b2', 'b3', 'b4', 'b1']);
    // Внутрь цикла книгу не поставить: встаёт с ближнего края.
    await holdAndMove(tester, at('b1').center, at('b2').centerRight - const Offset(4, 0));
    expect((await common(store)).bookIds, isNot(['b2', 'b1', 'b3', 'b4']));
    expect(at('b3').left - at('b2').right, lessThan(12));

    // Вторая книга цикла берёт с собой первую.
    await holdAndMove(tester, at('b3').center, Offset(385, at('b3').center.dy));
    expect((await common(store)).bookIds.skip(2), ['b2', 'b3']);
    // За табличку — тоже весь цикл.
    await holdAndMove(tester, tester.getCenter(find.byType(Plaque)), Offset(5, at('b3').center.dy));
    final saved = await common(store);
    expect(saved.bookIds.take(2), ['b2', 'b3']);
    expect(saved.groups, isEmpty);

    // Короткое нажатие открывает книгу, как раньше.
    await tester.tap(spineOfBook('b4'));
    await tester.pumpAndSettle();
    expect(find.text('Читать'), findsOneWidget);
  });

  /// Циклы «Море» (b1, b2) и «Горы» (b3, b4), потом одиночная b5.
  Future<MemoryBookStore> twoCycles(WidgetTester tester, List<BookWorld> worlds) async {
    final store = await phone(tester);
    for (final (id, title) in [('b2', 'Прилив'), ('b3', 'Пик'), ('b4', 'Склон'), ('b5', 'Одна')]) {
      await store.save(
        parsePlainText('Глава 1\n\nТекст.', title: title).toBook(id, addedAt: DateTime(2026)),
      );
    }
    for (final (id, series, n) in [
      ('b1', 'Море', 1.0),
      ('b2', 'Море', 2.0),
      ('b3', 'Горы', 1.0),
      ('b4', 'Горы', 2.0),
    ]) {
      await store.saveInfo(id, BookInfo(series: series, seriesNumber: n));
    }
    for (final w in worlds) {
      await store.saveWorld(w);
    }
    await store.saveShelf(
      Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [for (var i = 1; i <= 5; i++) ShelfItem.book('b$i')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    return store;
  }

  testWidgets('цикл за табличку встаёт сбоку от другого цикла', (tester) async {
    final store = await twoCycles(tester, const []);
    final to = tester.getRect(spineOfBook('b1')).centerLeft;
    await holdAndMove(tester, tester.getCenter(find.byType(Plaque).last), to);
    expect((await common(store)).bookIds, ['b3', 'b4', 'b1', 'b2', 'b5']);
  });

  testWidgets('циклы одного мира стоят как в его списке, перестановка на полке меняет список', (
    tester,
  ) async {
    const sea = WorldPart.series('Море'), hills = WorldPart.series('Горы');
    final store = await twoCycles(tester, const [
      BookWorld(id: 'w', title: 'Мир', parts: [hills, sea]),
    ]);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect((await common(store)).bookIds, ['b3', 'b4', 'b1', 'b2', 'b5']);

    final to = tester.getRect(spineOfBook('b3')).centerLeft;
    await holdAndMove(tester, tester.getCenter(find.byType(Plaque).last), to);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect((await common(store)).bookIds, ['b1', 'b2', 'b3', 'b4', 'b5']);
    expect((await store.watchWorlds().first).single.parts, [sea, hills]);

    // За пределы мира уезжает весь мир.
    final end = tester.getRect(spineOfBook('b5')).centerRight + const Offset(20, 0);
    await holdAndMove(tester, tester.getCenter(find.byType(Plaque).first), end);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect((await common(store)).bookIds, ['b5', 'b1', 'b2', 'b3', 'b4']);
  });

  testWidgets('пустое место: ставят из «Украсить», ширину меняют ручкой и ползунком', (
    tester,
  ) async {
    final store = await cycleBetween(tester);
    double left(String id) => tester.getRect(spineOfBook(id)).left;
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    // Перетащили внутрь цикла «Море», между b2 и b3: там и осталось.
    final between = tester.getRect(spineOfBook('b2')).centerRight;
    await holdAndMove(tester, tester.getCenter(find.bySemanticsLabel('Пустое место')), between);
    expect((await common(store)).items, const [
      ShelfItem.book('b1'),
      ShelfItem.book('b2'),
      ShelfItem.gap(ShelfItem.gapNew),
      ShelfItem.book('b3'),
      ShelfItem.book('b4'),
    ]);
    expect(find.byType(GapPanel), findsOneWidget);

    // Ручка тянет правый край.
    final before = left('b3');
    await tester.drag(find.byKey(const ValueKey('gap-handle')), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(left('b3'), closeTo(before + 40, 1));
    final wide = (await common(store)).items[2].gap!;
    expect(wide, greaterThan(ShelfItem.gapNew));
    // Ползунок — во всю доску: ничего не вылезает.
    await tester.tapAt(tester.getRect(find.byType(ThickSlider)).centerRight - const Offset(1, 0));
    await tester.pumpAndSettle();
    expect((await common(store)).items[2].gap, greaterThan(wide));
    expect(tester.takeException(), isNull);
    await tester.tapAt(tester.getRect(find.byType(ThickSlider)).centerLeft + const Offset(80, 0));
    await tester.pumpAndSettle();

    // В библиотеке его не видно, но книги раздвинуты, а табличка одна.
    await tester.tap(find.text('Готово').first);
    await tester.pumpAndSettle();
    if (find.byType(GapFrame).evaluate().isNotEmpty) {
      await tester.tap(find.text('Готово').first);
      await tester.pumpAndSettle();
    }
    expect(find.byType(GapFrame), findsNothing);
    expect(left('b3') - tester.getRect(spineOfBook('b2')).right, greaterThan(12));
    expect(find.byType(Plaque), findsOneWidget);
    // Пустое место можно зажать и переставить прямо здесь, одно, без цикла.
    final gap = Offset(left('b3') - 8, tester.getRect(spineOfBook('b3')).center.dy);
    await holdAndMove(tester, gap, tester.getRect(spineOfBook('b1')).centerLeft);
    final moved = (await common(store)).items;
    expect(moved.first.gap, isNotNull);
    expect((await common(store)).bookIds, ['b1', 'b2', 'b3', 'b4']);

    // Убирают в настройке.
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Пустое место: настроить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Убрать'));
    await tester.pumpAndSettle();
    expect((await common(store)).items.every((i) => i.isBook), isTrue);
    expect(find.byType(GapPanel), findsNothing);
  });

  testWidgets('книга ложится на бок из меню, лежащие рядом — стопкой', (tester) async {
    final store = await cycleBetween(tester);
    final before = tester.getSize(spineOfBook('b4'));
    Future<void> pose(String id, String action) async {
      await tester.tap(spineOfBook(id));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await pose('b4', 'Положить на бок');
    expect((await common(store)).items.last, const ShelfItem.book('b4', lying: true));
    final one = tester.getRect(spineOfBook('b4'));
    expect(one.width, greaterThan(before.height * .7));
    expect(one.height, closeTo(before.width, 1));

    // Книги цикла — своя стопка: первая сверху, табличка под серединой стопки.
    await pose('b2', 'Положить на бок');
    await pose('b3', 'Положить на бок');
    final (first, second) = (tester.getRect(spineOfBook('b2')), tester.getRect(spineOfBook('b3')));
    expect(first.bottom, closeTo(second.top, 1));
    expect(tester.getRect(spineOfBook('b4')).overlaps(first.expandToInclude(second)), isFalse);
    expect(find.byType(Plaque), findsOneWidget);

    // Одиночную b1 тоже положили и вложили под b4 — вторая стопка.
    await pose('b1', 'Положить на бок');
    final b4 = tester.getRect(spineOfBook('b4'));
    await holdAndMove(
      tester,
      tester.getCenter(spineOfBook('b1')),
      b4.bottomCenter - const Offset(0, 2),
    );
    expect((await common(store)).bookIds, ['b2', 'b3', 'b4', 'b1']);
    expect(
      tester.getRect(spineOfBook('b4')).bottom,
      closeTo(tester.getRect(spineOfBook('b1')).top, 1),
    );

    await pose('b4', 'Поставить корешком');
    expect(tester.getSize(spineOfBook('b4')), before);
  });

  testWidgets('на маленьком телефоне до последней кнопки книги можно докрутить', (tester) async {
    final store = await phone(tester);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(spineOfBook('b1'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Удалить из библиотеки'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить из библиотеки').hitTestable(), findsOneWidget);
    // Мимо кнопок — сцена закрывается.
    await tester.tapAt(const Offset(10, 60));
    await tester.pumpAndSettle();
    expect(find.text('Удалить из библиотеки'), findsNothing);
  });

  testWidgets('в «Украсить» предмет переставляется, нажатие меняет положение книги', (
    tester,
  ) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [ShelfItem.book('b1'), ShelfItem.decor(Decor.plant)],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    final book = tester.getRect(spineOfBook('b1'));
    await holdAndMove(
      tester,
      book.bottomRight + const Offset(25, -20),
      book.centerLeft - const Offset(4, 0),
    );
    expect((await common(store)).items.first.decor, Decor.plant);
    for (final (front, lying) in [(true, false), (false, true), (false, false)]) {
      final item = find.descendant(
        of: find.byType(ShelfArt),
        matching: find.bySemanticsLabel(RegExp('^Тихая ночь: ')),
      );
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect((await common(store)).items.last, ShelfItem.book('b1', front: front, lying: lying));
    }
  });

  testWidgets('цикл не поместился на доску — табличка под каждой частью', (tester) async {
    final store = await phone(tester);
    for (var i = 2; i <= 10; i++) {
      await store.save(
        parsePlainText('Глава 1\n\nТекст.', title: 'Том $i').toBook('b$i', addedAt: DateTime(2026)),
      );
    }
    for (var i = 1; i <= 10; i++) {
      await store.saveInfo('b$i', BookInfo(series: 'Море', seriesNumber: i.toDouble()));
    }
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    final spines = tester.widgetList<BookSpine>(find.byType(BookSpine));
    expect([for (final s in spines) s.id], [for (var i = 1; i <= 10; i++) 'b$i']);
    final rows = <double, Rect>{};
    for (final e in find.byType(BookSpine).evaluate()) {
      final r = tester.getRect(find.byWidget(e.widget));
      rows.update(r.bottom.roundToDouble(), (all) => all.expandToInclude(r), ifAbsent: () => r);
    }
    expect(rows.length, greaterThan(1));
    final plaques = [
      for (final e in find.byType(Plaque).evaluate()) tester.getRect(find.byWidget(e.widget)),
    ];
    expect(plaques.length, rows.length);
    for (final (i, row) in rows.values.indexed) {
      expect(plaques[i].center.dx, closeTo(row.center.dx, 1));
    }
  });

  testWidgets('«Список» и «Карточки» показывают те же книги', (tester) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    expect(find.byType(ShelfArt), findsOneWidget);
    for (final view in ['Список', 'Карточки']) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
      expect(find.byType(ShelfArt), findsNothing);
      expect(find.bySemanticsLabel('Тихая ночь'), findsOneWidget);
    }
    await tester.tap(find.text('Полки'));
    await tester.pumpAndSettle();
    expect(find.byType(ShelfArt), findsOneWidget);
  });

  testWidgets('из раздела библиотека возвращается на то же место прокрутки', (tester) async {
    final store = await phone(tester);
    for (var i = 0; i < 4; i++) {
      await store.saveShelf(
        Shelf(
          id: 's$i',
          name: 'Полка $i',
          position: i,
          items: [for (var k = 0; k < 9; k++) const ShelfItem.decor(Decor.plant)],
        ),
      );
    }
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.ensureVisible(find.text('Авторы'));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('Авторы')).dy;
    await tester.tap(find.text('Авторы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('‹ Библиотека'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Авторы')).dy, before);
  });

  testWidgets('таблички групп одной высоты, украшения — за книгами', (tester) async {
    const shelf = Shelf(
      id: 's1',
      name: 'Полка',
      items: [
        ShelfItem.book('b1', group: 'a'),
        ShelfItem.book('b2', group: 'b'),
      ],
      groups: [
        ShelfGroup(id: 'a', name: 'Раз', size: .2),
        ShelfGroup(id: 'b', name: 'Два', size: .9),
      ],
      hangs: [ShelfHang(id: 'h', kind: HangKind.ivy, row: -1, x: 0, length: 1, sag: 1)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShelfArt(
            shelf: shelf,
            things: [for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item)],
          ),
        ),
      ),
    );
    final sizes = [for (final e in find.byType(Plaque).evaluate()) e.size!.height];
    expect(sizes.first, sizes.last);
    // Что в дереве раньше, то нарисовано ниже.
    final order = [
      for (final w in tester.allWidgets)
        if (w is HangArt || w is BookSpine) w.runtimeType,
    ];
    expect(order.first, HangArt);
  });

  testWidgets('«Читать» открывает книгу страницами; касание посередине — панель как под голосом', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);

    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    // Ничего лишнего: внизу только глава и номер страницы.
    expect(find.text('1 из 1'), findsOneWidget);
    expect(find.byTooltip('Главы').hitTestable(), findsNothing);

    // Касание посередине — шапка как под голосом, а внизу вместо плеера настройки читалки.
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Главы').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Слушать отсюда').hitTestable(), findsOneWidget);
    expect(find.byType(ReaderSettingsPanel), findsOneWidget);
    expect(find.byType(TextPlayerPanel), findsNothing);
    expect(find.text('Стр. 1 из 1'), findsOneWidget);
    // Переключатель режима стоит там же, где «Читать страницами» под голосом: слева от «⋯».
    final more = tester.getRect(find.byTooltip('Главы'));
    final listen = tester.getRect(find.byTooltip('Слушать отсюда'));
    expect(listen.right, lessThan(more.left));
    expect(more.left - listen.right, lessThan(12));

    // «Шрифт» в панели — карточка над ней, повторное нажатие закрывает.
    await tester.tap(find.bySemanticsLabel('Шрифт'));
    await tester.pumpAndSettle();
    expect(find.byType(TypeCard), findsOneWidget);
    expect(find.text('Сбросить'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Шрифт'));
    await tester.pumpAndSettle();
    expect(find.byType(TypeCard), findsNothing);

    // «Поля» — ширина и поля сверху-снизу; «⋯» — список глав.
    await tester.tap(find.bySemanticsLabel('Поля'));
    await tester.pumpAndSettle();
    expect(find.byType(WidthCard), findsOneWidget);
    await tester.tap(find.byTooltip('Главы'));
    await tester.pumpAndSettle();
    expect(find.byType(WidthCard), findsNothing);

    // Касание посередине закрывает карточку, ещё одно — прячет всё, остаётся только текст.
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Главы').hitTestable(), findsNothing);
  });

  test('«Слушаю» и «Читаю» считают минуты в один день', () async {
    final store = MemoryBookStore();
    final day = DateTime(2026, 12, 14);
    await store.addReadingTime(day, 90);
    await store.addReadingTime(day, 60);
    expect((await store.readingDays()).minutesOn(day), 2);
  });

  testWidgets('«Изменить книгу» → вид: нарисованная обложка своего цвета и корешок из кожи', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);

    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить книгу'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Вид обложки'));
    await tester.pumpAndSettle();
    expect(find.text('Вид книги'), findsOneWidget);

    await tester.tap(find.text('Нарисовать'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Цвет 1'));
    await tester.tap(find.text('Рамка'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Корешок'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Кожа'));
    await tester.tap(find.text('Золото'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle();

    final look = (await store.watchLooks().first)['b1']!;
    expect(look.cover, CoverSource.drawn);
    expect(look.coverColor, 0xFF1C1C1F);
    expect(look.pattern, CoverPattern.frame);
    expect(look.binding, SpineBinding.leather);
    expect(look.emboss, Emboss.gold);
  });

  testWidgets('своя фигурка стоит на полке; в «Украсить» нажатие — редактор', (tester) async {
    final store = await phone(tester);
    const figure = Figure(picture: '0123456789abcdef.png', aspect: .5, size: .4);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        items: [ShelfItem.book('b1'), ShelfItem.figure(figure)],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    expect(find.byType(FigureArt), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Своё украшение'), findsOneWidget);
    await tester.tap(find.byType(FigureArt).first);
    await tester.pumpAndSettle();
    // Между книгами наклона нет, пока фигурку не сняли с доски.
    expect(find.text('Ставить где угодно'), findsOneWidget);
    expect(find.text('Наклон'), findsNothing);
    await tester.tap(find.text('Фото'));
    await tester.pumpAndSettle();
    // Рамка «Золото» и толщина: фигурка шире на рамку.
    await tester.ensureVisible(find.text('Золото'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Золото'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово').last);
    await tester.pumpAndSettle();
    final saved = (await common(store)).items.last.figure!;
    expect(saved.frame?.style, FrameStyle.gold);
    expect(saved.widthFor(100), greaterThan(figure.widthFor(100)));
  });

  testWidgets('гирлянда висит на краю полки: нажатие — длина, провисание, цвет', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'Зима',
        // Старая гирлянда между книгами переезжает на край верхней полки.
        items: [ShelfItem.book('b1'), ShelfItem.decor(Decor.garland), ..._plants],
      ),
    );
    final old = (await store.watchShelves().first).single;
    expect(old.items, const [ShelfItem.book('b1'), ..._plants]);
    expect(old.hangs.single.kind, HangKind.lights);

    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
    expect(find.byType(HangArt), findsOneWidget);

    // Нажатие на гирлянду открывает её настройку.
    await tester.tap(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Двигайте пальцем'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('Цвет 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Цвет 3'));
    await tester.pumpAndSettle();
    expect((await common(store)).hangs.single.color, hangColors[2]);
    await tester.tap(find.text('Готово').last);
    await tester.pumpAndSettle();

    // «На край» → разноцветная гирлянда: висит поверх первой.
    await tester.tap(find.text('На край'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Разноцветная'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Двигайте пальцем'), findsOneWidget);
    var shelf = (await common(store));
    expect([for (final h in shelf.hangs) h.kind], [HangKind.lights, HangKind.rainbow]);
    expect(shelf.hangs.last.row, -1);
    await tester.ensureVisible(find.text('Снять'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Снять'));
    await tester.pumpAndSettle();
    shelf = (await common(store));
    expect(shelf.hangs.single.kind, HangKind.lights);

    // Пальцем, без ползунков: выбранная гирлянда едет по полке…
    await tester.tap(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')));
    await tester.pumpAndSettle();
    final before = shelf.hangs.single;
    await tester.drag(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')), const Offset(-30, 0));
    await tester.pumpAndSettle();
    var moved = (await common(store)).hangs.single;
    expect(moved.x, lessThan(before.x));
    expect(moved.length, before.length);
    // …кружок на правом конце её укорачивает…
    await tester.drag(find.bySemanticsLabel('Правый край'), const Offset(-80, 0));
    await tester.pumpAndSettle();
    final shorter = (await common(store)).hangs.single;
    expect(shorter.length, lessThan(moved.length));
    expect(shorter.x, closeTo(moved.x, .001));
    // …а вниз — на доску между рядами (под нижней доской ничего не висит).
    expect(shorter.row, -1);
    await tester.drag(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')), const Offset(0, 160));
    await tester.pumpAndSettle();
    moved = (await common(store)).hangs.single;
    expect(moved.row, 0);
  });

  testWidgets('невыбранное украшение тащится вдоль полки и становится выбранным', (tester) async {
    String? selected;
    ShelfHang? dropped;
    const shelf = Shelf(
      id: 's1',
      name: 'Сад',
      items: [ShelfItem.book('b1')],
      hangs: [ShelfHang(id: 'p', kind: HangKind.pot, row: 0, x: .3, length: .4)],
      crown: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: ShelfArt(
              shelf: shelf,
              things: [
                for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item),
              ],
              editing: true,
              onHang: (id) => selected = id,
              onHangMove: (_) {},
              onHangDrop: (h) => dropped = h,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(HangArt), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(dropped!.x, greaterThan(.3));
    expect(dropped!.row, 0);
    expect(selected, 'p');
  });

  test('картинка фигурки с прозрачным фоном: PNG без пустых краёв', () async {
    final picture = img.Image(width: 100, height: 80, numChannels: 4);
    img.fillRect(picture, x1: 30, y1: 10, x2: 49, y2: 79, color: img.ColorRgba8(200, 50, 50, 255));
    final (bytes, ext, aspect) = (await shrinkFigure(img.encodePng(picture)))!;
    expect(ext, 'png');
    expect(aspect, closeTo(20 / 70, .01));
    expect(img.decodePng(bytes)!.width, 20);
  });

  test('табличка не шире книг группы, кроме одного длинного слова', () {
    const g = ShelfGroup(id: 'g', name: 'Очень длинное название группы');
    final one = plaqueSize(g, 1);
    final fit = plaqueSize(g, 1, fit: 130);
    expect(fit.width, 130);
    expect(fit.height, greaterThan(one.height));
    const word = ShelfGroup(id: 'w', name: 'Достоевщина');
    final wide = plaqueSize(word, 1, fit: 30);
    expect(wide.width, greaterThan(30));
    expect(wide.height, plaqueSize(word, 1).height);
    // Короткая надпись не растягивается на всю группу.
    expect(plaqueSize(const ShelfGroup(id: 's', name: 'Я'), 1, fit: 300).width, lessThan(300));
  });

  testWidgets('нажатие на книгу на полке: она подлетает, под ней кнопки', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        wood: ShelfWood.oak,
        wall: ShelfWall.graphite,
        items: [ShelfItem.book('b1')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(find.byType(BookSpine));
    await tester.pumpAndSettle();
    for (final label in ['Читать', 'Слушать', 'Изменить книгу', 'Повернуть обложкой']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('На полку…'), findsNothing);
    await tester.tap(find.text('Повернуть обложкой'));
    await tester.pumpAndSettle();
    expect((await common(store)).items.single.front, isTrue);
  });

  testWidgets('табличка под доской видна поверх сосулек и нажимается', (tester) async {
    ShelfGroup? tapped;
    String? hang;
    const shelf = Shelf(
      id: 's1',
      name: 'Зима',
      items: [
        ShelfItem.book('b1', group: 'g'),
        ShelfItem.book('b2', group: 'g'),
      ],
      groups: [ShelfGroup(id: 'g', name: 'Трилогия')],
      hangs: [ShelfHang(id: 'h', kind: HangKind.icicles, row: 0, x: 0, length: 1, sag: .45)],
      crown: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: ShelfArt(
              shelf: shelf,
              things: [
                for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item),
              ],
              editing: true,
              onGroup: (g) => tapped = g,
              onHang: (id) => hang = id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plaque = find.byType(Plaque);
    final icicles = find.byType(HangArt);
    expect(plaque, findsOneWidget);
    // Табличка и сосульки на одном месте под доской, табличка — сверху.
    expect(tester.getRect(icicles).overlaps(tester.getRect(plaque)), isTrue);
    await tester.tap(plaque);
    expect(tapped?.id, 'g');
    expect(hang, isNull);
  });

  testWidgets('в библиотеке полка видна всеми рядами, украшения — каждое на своей доске', (
    tester,
  ) async {
    final store = await phone(tester);
    // Предметы шире экрана: полка в несколько рядов.
    await store.saveShelf(
      Shelf(
        id: 's1',
        name: 'Длинная',
        onHome: true,
        items: [
          const ShelfItem.book('b1'),
          for (var i = 0; i < 16; i++) const ShelfItem.decor(Decor.plant),
        ],
        hangs: const [
          ShelfHang(id: 'top', kind: HangKind.lights, row: 0, x: 0, length: 1),
          ShelfHang(id: 'low', kind: HangKind.lights, row: 1, x: 0, length: 1),
          // Такой доски нет: не видно, а не поверх остальных на нижней.
          ShelfHang(id: 'gone', kind: HangKind.ivy, row: 9, x: 0, length: 1),
        ],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    // Огоньки мерцают без конца: pumpAndSettle не дождётся.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final shelf = find.byWidgetPredicate((w) => w is ShelfArt && w.shelf.id == Shelf.commonId);
    final hangs = find.descendant(of: shelf, matching: find.byType(HangArt));
    expect(hangs, findsNWidgets(2));
    final tops = [for (final e in hangs.evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy];
    // Между досками — целый ряд полки.
    expect(tops[1] - tops[0], greaterThan(150 * 1.15));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('в превью украшения скрытых рядов не вешаются на последний видимый', (tester) async {
    final shelf = Shelf(
      id: 's1',
      name: 'Длинная',
      items: [for (var i = 0; i < 60; i++) const ShelfItem.decor(Decor.plant)],
      hangs: const [
        ShelfHang(id: 'top', kind: HangKind.pot, row: 0, x: .3, length: .4),
        ShelfHang(id: 'low', kind: HangKind.pot, row: 1, x: .3, length: .4),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShelfArt(
            shelf: shelf,
            things: [for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item)],
            maxRows: 1,
          ),
        ),
      ),
    );
    expect([for (final h in tester.widgetList<HangArt>(find.byType(HangArt))) h.hang.id], ['top']);
  });
}
