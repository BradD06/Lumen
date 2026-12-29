import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_look_art.dart' show BookSpine;
import 'package:lumen/shelves/hang_art.dart';
import 'package:lumen/shelves/plaque_art.dart';
import 'package:lumen/shelves/shelf_art.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// Брэд, 29.12.2026: на широком экране полка — стеллаж с ячейками, стенки которых двигают
/// в «Украсить».
void main() {
  Future<MemoryBookStore> open(
    WidgetTester tester, {
    int books = 12,
    Size size = const Size(1300, 1400),
    Shelf? shelf,
    int series = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    HangArt.animate = false;
    final store = MemoryBookStore();
    for (var i = 1; i <= books; i++) {
      await store.save(
        Book(
          id: 'b$i',
          title: 'Книга $i',
          addedAt: DateTime(2026, 1, i),
          chapters: [
            Chapter.fromParagraphs(id: 'b$i/0', index: 0, title: 'Глава', paragraphs: ['Текст.']),
          ],
        ),
      );
      if (i <= series) {
        await store.saveInfo('b$i', BookInfo(series: 'Море', seriesNumber: i.toDouble()));
      }
    }
    if (shelf != null) await store.saveShelf(shelf);
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    return store;
  }

  Future<Shelf> saved(MemoryBookStore store) async =>
      (await store.watchShelves().first).firstWhere((s) => s.id == Shelf.commonId);

  Rect spine(WidgetTester t, String id) =>
      t.getRect(find.byWidgetPredicate((w) => w is BookSpine && w.id == id));
  Finder walls() => find.bySemanticsLabel('Стенка: двигать');
  Rect wall(WidgetTester t, int id) => t.getRect(find.byKey(ValueKey('wall-$id')));

  Future<void> decorate(WidgetTester t) async {
    await t.tap(find.bySemanticsLabel('Украсить полку'));
    await t.pumpAndSettle();
  }

  Shelf plan(List<ShelfItem> items, BookcasePlan plan, {List<ShelfHang> hangs = const []}) =>
      Shelf(id: Shelf.commonId, name: 'Библиотека', items: items, plan: plan, hangs: hangs);

  testWidgets('в библиотеке стеллаж стоит неподвижно, просмотр ничего не записывает', (t) async {
    final store = await open(t);
    expect(t.widget<ShelfArt>(find.byType(ShelfArt)).bookcase, isTrue);
    expect(find.byType(BookSpine), findsNWidgets(12));
    expect(walls(), findsNothing);
    expect(await store.watchShelves().first, isEmpty);
    // Книги стоят в клетках от поля до поля.
    final art = t.getRect(find.byType(ShelfArt));
    expect((art.left, art.right), (52, 1248));
  });

  testWidgets('на телефоне и узком окне полка прежняя', (t) async {
    await open(t, size: const Size(800, 1200));
    expect(t.widget<ShelfArt>(find.byType(ShelfArt)).bookcase, isFalse);
    await decorate(t);
    expect(find.text('Стеллаж'), findsNothing);
    expect(find.text('Отменить'), findsNothing);
  });

  testWidgets('стенку тянут вбок, книги перестраиваются; «Отменить» возвращает', (t) async {
    final store = await open(t);
    await decorate(t);
    expect(walls(), findsNWidgets(6));
    final before = wall(t, 1);
    final books = [for (var i = 1; i <= 12; i++) spine(t, 'b$i')];
    final moved = await t.startGesture(before.center);
    await moved.moveBy(const Offset(-60, 0));
    await moved.moveBy(const Offset(-60, 0));
    await t.pump();
    // Пока палец едет, ничего не записано.
    expect(await store.watchShelves().first, isEmpty);
    expect(wall(t, 1).center.dx, closeTo(before.center.dx - 120, .5));
    await moved.up();
    await t.pumpAndSettle();
    expect((await saved(store)).plan!.rows.first.walls.first.x, closeTo(.25 - 120 / 1196, .001));
    expect(find.byType(BookSpine), findsNWidgets(12));
    for (var i = 1; i <= 12; i++) {
      final book = spine(t, 'b$i');
      for (final w in [1, 2, 3]) {
        final side = wall(t, w);
        expect(
          book.overlaps(Rect.fromLTRB(side.left + 8, side.top, side.right - 8, side.bottom)),
          isFalse,
        );
      }
    }
    await t.tap(find.text('Отменить'));
    await t.pumpAndSettle();
    expect((await saved(store)).plan, isNull);
    expect([for (var i = 1; i <= 12; i++) spine(t, 'b$i')], books);
  });

  testWidgets('стенку переносят в другой ряд, убирают крестиком и Delete', (t) async {
    final store = await open(t);
    await decorate(t);
    final from = wall(t, 2);
    final g = await t.startGesture(from.center);
    await g.moveBy(const Offset(70, 160));
    await g.moveBy(const Offset(70, 160));
    await g.up();
    await t.pumpAndSettle();
    var plan = (await saved(store)).plan!;
    expect([for (final r in plan.rows) r.walls.length], [2, 4]);
    expect(plan.rows.last.cells, contains(2));

    await t.tap(find.bySemanticsLabel('Убрать стенку').first);
    await t.pumpAndSettle();
    plan = (await saved(store)).plan!;
    expect([for (final r in plan.rows) r.walls.length], [1, 4]);

    Focus.of(t.element(find.descendant(of: walls().first, matching: find.byType(AnimatedOpacity))))
        .requestFocus();
    await t.pump();
    final x = plan.rows.first.walls.single.x;
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect((await saved(store)).plan!.rows.first.walls.single.x, greaterThan(x));
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    expect((await saved(store)).plan!.rows.first.walls, isEmpty);
    expect(find.byType(BookSpine), findsNWidgets(12));
  });

  testWidgets('доска меняет высоту ряда; кнопки добавляют стенку и ряд, ровняют', (t) async {
    final store = await open(t);
    await decorate(t);
    await t.drag(find.bySemanticsLabel('Доска 1: высота ряда'), const Offset(0, 60));
    await t.pumpAndSettle();
    expect((await saved(store)).plan!.rows.first.height, greaterThan(1.1));

    await t.tap(find.text('Стеллаж'));
    await t.pumpAndSettle();
    await t.tap(find.text('Добавить стенку'));
    await t.pumpAndSettle();
    await t.tap(find.text('Добавить ряд'));
    await t.pumpAndSettle();
    var plan = (await saved(store)).plan!;
    expect([for (final r in plan.rows) r.cells.length], unorderedEquals([5, 4, 4]));
    await t.tap(find.bySemanticsLabel('Убрать пустой ряд').last);
    await t.pumpAndSettle();
    expect((await saved(store)).plan!.rows, hasLength(2));
    await t.tap(find.text('Ровные клетки'));
    await t.pumpAndSettle();
    plan = (await saved(store)).plan!;
    expect(plan, BookcasePlan.even(columns: 4, rows: 2));
  });

  testWidgets('книгу зажали и поставили в пустую ячейку прямо в библиотеке', (t) async {
    final store = await open(t, books: 3);
    final art = t.getRect(find.byType(ShelfArt));
    final g = await t.startGesture(spine(t, 'b1').center);
    await t.pump(const Duration(milliseconds: 400));
    await g.moveTo(Offset(art.right - 150, art.top + 150));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    final shelf = await saved(store);
    expect(shelf.bookIds, ['b2', 'b3', 'b1']);
    expect(shelf.items.last.cell, 3);
    expect(spine(t, 'b1').left, greaterThan(art.right - 300));
    expect(spine(t, 'b2').left, lessThan(art.left + 60));
  });

  testWidgets('что не поместилось, уходит в следующую ячейку, но своё место помнит', (t) async {
    final even = BookcasePlan.even(columns: 4, rows: 2);
    final items = [for (var i = 1; i <= 6; i++) ShelfItem.book('b$i', cell: i <= 5 ? 0 : 1)];
    final store = await open(t, books: 6, shelf: plan(items, even.withWallAt(1, .09)));
    final cell = t.getRect(find.byType(ShelfArt)).left + .09 * 1196;
    expect(spine(t, 'b1').right, lessThan(cell));
    expect(spine(t, 'b5').left, greaterThan(cell));
    expect(spine(t, 'b6').left, greaterThan(spine(t, 'b5').left));
    await store.saveShelf(plan(items, even));
    await t.pumpAndSettle();
    final wide = t.getRect(find.byType(ShelfArt)).left + .25 * 1196;
    expect(spine(t, 'b5').right, lessThan(wide));
    expect(spine(t, 'b6').left, greaterThan(wide));
  });

  testWidgets('цикл не режется стенкой и переезжает целиком, табличка под ним', (t) async {
    final items = [for (var i = 1; i <= 5; i++) ShelfItem.book('b$i', cell: 0)];
    await open(
      t,
      books: 5,
      series: 3,
      shelf: plan(items, BookcasePlan.even(columns: 4, rows: 2).withWallAt(1, .1)),
    );
    // Три книги цикла не помещаются в узкую ячейку: весь цикл в следующей.
    final wall = t.getRect(find.byType(ShelfArt)).left + .1 * 1196;
    for (final id in ['b1', 'b2', 'b3']) {
      expect(spine(t, id).left, greaterThan(wall));
      expect(spine(t, id).top, closeTo(spine(t, 'b1').top, 1));
    }
    final books = spine(t, 'b1').expandToInclude(spine(t, 'b3'));
    expect(t.getRect(find.byType(Plaque)).center.dx, closeTo(books.center.dx, 1));
  });

  testWidgets('пустое место стоит в ячейке: широкое не шире клетки, ручка тянет, крупное уходит', (
    t,
  ) async {
    final even = BookcasePlan.even(columns: 4, rows: 2);
    final store = await open(
      t,
      books: 2,
      shelf: plan(const [
        ShelfItem.book('b1', cell: 0),
        ShelfItem.gap(.35, cell: 0),
        ShelfItem.book('b2', cell: 0),
        ShelfItem.gap(9, cell: 5),
      ], even),
    );
    // Просвет в .35 ряда (210 pt) между книгами одной ячейки.
    expect(spine(t, 'b2').left - spine(t, 'b1').right, closeTo(.35 * 210, 3));
    await decorate(t);
    final gaps = find.bySemanticsLabel('Пустое место: настроить');
    expect(gaps, findsNWidgets(2));
    expect(t.getSize(gaps.last).width, lessThan(299));
    expect(t.getRect(gaps.last).left, greaterThan(wall(t, 5).right - 20));
    await t.tap(gaps.first);
    await t.pumpAndSettle();
    await t.drag(find.bySemanticsLabel('Ширина пустого места'), const Offset(42, 0));
    await t.pumpAndSettle();
    final shelf = await saved(store);
    expect(shelf.items[1].gap, closeTo(.55, .02));
    expect(shelf.items[1].cell, 0);
    expect(shelf.plan, even);
    expect(t.takeException(), isNull);
  });

  testWidgets('на телефоне книгу переставили — в стеллаже она в ячейке соседа', (t) async {
    final items = [for (var i = 1; i <= 3; i++) ShelfItem.book('b$i', cell: i - 1)];
    final even = BookcasePlan.even(columns: 4, rows: 2);
    final store = await open(t, books: 3, size: const Size(800, 1200), shelf: plan(items, even));
    final g = await t.startGesture(spine(t, 'b1').center);
    await t.pump(const Duration(milliseconds: 400));
    await g.moveTo(spine(t, 'b3').centerRight + const Offset(4, 0));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    final shelf = await saved(store);
    expect(shelf.plan, even);
    expect([for (final i in shelf.items) (i.bookId, i.cell)], [('b2', 1), ('b3', 2), ('b1', 2)]);
  });

  testWidgets('поиск показывает найденное в ровных клетках', (t) async {
    await open(t, shelf: plan(const [], BookcasePlan.even(columns: 4, rows: 2).withWallAt(1, .1)));
    await t.tap(find.byTooltip('Поиск'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Книга 12');
    await t.pumpAndSettle();
    expect(find.byType(BookSpine), findsOneWidget);
    expect(spine(t, 'b12').left, lessThan(100));
  });

  testWidgets('гирлянда провисает в каждой ячейке отдельно', (t) async {
    await open(
      t,
      shelf: plan(
        const [],
        BookcasePlan.even(columns: 4, rows: 2),
        hangs: const [ShelfHang(id: 'l', kind: HangKind.lights, x: 0, length: 1)],
      ),
    );
    expect(find.byType(HangArt), findsNWidgets(4));
    expect(t.takeException(), isNull);
  });
}
