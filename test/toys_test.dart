import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/app.dart';
import 'package:lumen/library/book_look_art.dart' show BookSpine;
import 'package:lumen/shelves/cutout.dart';
import 'package:lumen/shelves/shelf_art.dart';
import 'package:lumen/shelves/toy_art.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

const _toy = ShelfToy(
  id: 't',
  figure: Figure(picture: '0123456789abcdef.png', aspect: .8),
  size: .6,
  book: 'b2',
  dy: -.5,
);

void main() {
  Future<MemoryBookStore> shelf(
    WidgetTester tester, {
    int books = 3,
    List<ShelfToy> toys = const [_toy],
  }) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    for (var i = 1; i <= books; i++) {
      await store.save(
        parsePlainText(
          'Глава 1\n\nТекст.',
          title: 'Книга $i',
        ).toBook('b$i', addedAt: DateTime(2026, 12, i)),
      );
    }
    await store.saveShelf(
      Shelf(
        id: Shelf.commonId,
        name: 'Библиотека',
        items: [for (var i = 1; i <= books; i++) ShelfItem.book('b$i')],
        toys: toys,
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    return store;
  }

  Future<ShelfToy> saved(MemoryBookStore store) async =>
      (await store.watchShelves().first).single.toys.single;

  Finder spine(String id) => find.byWidgetPredicate((w) => w is BookSpine && w.id == id);

  Future<void> decorate(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Украсить полку'));
    await tester.pumpAndSettle();
  }

  testWidgets('украшение сидит на своей книге и не мешает её открыть', (tester) async {
    await shelf(tester);
    expect(
      tester.getCenter(find.byType(ToyArt)).dx,
      moreOrLessEquals(tester.getCenter(spine('b2')).dx, epsilon: 1),
    );
    await tester.tapAt(tester.getCenter(find.byType(ToyArt)));
    await tester.pumpAndSettle();
    expect(find.text('Читать'), findsWidgets);
  });

  testWidgets('украшение тащат куда угодно, хоть ногами ниже доски', (tester) async {
    final store = await shelf(tester);
    await decorate(tester);
    // От книги: страница сама прокручивается, если украшение ушло под шторку.
    Offset place() => tester.getCenter(find.byType(ToyArt)) - tester.getCenter(spine('b2'));
    final before = place();
    await tester.timedDragFrom(
      tester.getCenter(find.byType(ToyArt)),
      const Offset(90, 110),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    final after = place();
    expect(after.dx - before.dx, moreOrLessEquals(90, epsilon: 2));
    expect(after.dy - before.dy, moreOrLessEquals(110, epsilon: 2));
    // Низ украшения ниже досок: книги стоят выше.
    expect(
      tester.getBottomLeft(find.byType(ToyArt)).dy,
      greaterThan(tester.getBottomLeft(spine('b1')).dy + 20),
    );
    final toy = await saved(store);
    expect(toy.y, greaterThan(0));

    // После перетаскивания открыта настройка.
    expect(find.text('Наклон'), findsOneWidget);
    final wide = tester.getSize(find.byType(ToyArt)).width;
    final handle = tester.getCenter(find.byKey(const ValueKey('toy-handle')));
    await tester.timedDragFrom(handle, const Offset(20, 24), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect((await saved(store)).size, greaterThan(toy.size));
    expect(tester.getSize(find.byType(ToyArt)).width, greaterThan(wide));
    expect((place() - after).distance, lessThan(1), reason: 'размер меняется вокруг середины');
  });

  testWidgets('отразить, поставить между книгами, убрать', (tester) async {
    final store = await shelf(tester, toys: [_toy, _toy.copyWith().withId('u')]);
    await decorate(tester);
    Future<Shelf> now() async => (await store.watchShelves().first).single;
    Future<void> press(String label) async {
      await tester.dragUntilVisible(
        find.text(label),
        find.descendant(of: find.byType(ToyPanel), matching: find.byType(ListView)),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(ToyArt).last);
    await tester.pumpAndSettle();
    await press('Отразить');
    expect((await now()).toys.last.flip, isTrue);
    await press('Ещё такое же');
    final three = (await now()).toys;
    expect(three, hasLength(3));
    expect(three.last.flip, isTrue);
    expect(three.last.id, isNot('u'));
    await press('Убрать');
    await tester.tap(find.byType(ToyArt).last);
    await tester.pumpAndSettle();
    await press('Между книгами');
    expect((await now()).toys.single.id, 't');
    expect((await now()).items[2].figure?.picture, _toy.figure.picture);
    await tester.tap(find.byType(ToyArt));
    await tester.pumpAndSettle();
    await press('Убрать');
    expect((await now()).toys, isEmpty);
    expect(find.byType(ToyArt), findsNothing);
  });

  testWidgets('на другой ширине книга переехала на другую доску — украшение с ней', (tester) async {
    await shelf(
      tester,
      books: 24,
      toys: [
        const ShelfToy(
          id: 't',
          figure: Figure(picture: 'a.png'),
          size: .5,
          book: 'b20',
          dy: -1,
        ),
      ],
    );
    Offset from() => tester.getCenter(find.byType(ToyArt)) - tester.getBottomLeft(spine('b20'));
    final phone = from();
    tester.view.physicalSize = const Size(3600, 2556);
    await tester.pumpAndSettle();
    final wide = from();
    final scale = tester.widget<ShelfArt>(find.byType(ShelfArt)).scale / 1.15;
    expect(wide.dy, moreOrLessEquals(phone.dy * scale, epsilon: 2));
  });

  testWidgets('книгу удалили — украшение осталось у своей доски', (tester) async {
    await shelf(
      tester,
      toys: [
        const ShelfToy(
          id: 't',
          figure: Figure(picture: 'a.png'),
          book: 'нет',
          row: 9,
          x: .5,
          y: -.35,
        ),
      ],
    );
    final art = tester.getRect(find.byType(ShelfArt));
    expect(tester.getCenter(find.byType(ToyArt)).dx, moreOrLessEquals(art.center.dx, epsilon: 1));
    expect(
      tester.getBottomLeft(find.byType(ToyArt)).dy,
      moreOrLessEquals(tester.getBottomLeft(spine('b1')).dy, epsilon: 1),
    );
  });

  group('фон', () {
    /// Красный круг на сером фоне.
    img.Image ball({int w = 200, int h = 300}) {
      final p = img.Image(width: w, height: h)..clear(img.ColorRgb8(150, 155, 160));
      img.fillCircle(p, x: 100, y: 100, radius: 60, color: img.ColorRgb8(220, 30, 30));
      return p;
    }

    testWidgets('нейросеть находит предмет', (tester) async {
      await tester.runAsync(() async {
        final picture = (await openPicture(img.encodeJpg(ball())))!;
        expect(picture.transparent, isFalse);
        final alpha = (await findSubject(picture))!;
        expect(alpha[100 * 200 + 100], 255);
        expect(alpha[280 * 200 + 100], 0);
        expect(alpha[5 * 200 + 5], 0);
        final cut = (await saveCutout(picture, alpha))!;
        expect(cut.aspect, moreOrLessEquals(1, epsilon: .1));
      });
    });

    testWidgets('PNG: цвет стёртого фона остаётся, его можно вернуть', (tester) async {
      await tester.runAsync(() async {
        final photo = (await openPicture(img.encodeJpg(ball())))!;
        final alpha = Uint8List(200 * 300)..fillRange(0, 200 * 150, 255);
        alpha[0] = 0;
        final cut = (await saveCutout(photo, alpha))!;
        final again = (await openPicture(cut.bytes))!;
        expect((again.width, again.height), (200, 150));
        expect(again.transparent, isTrue);
        expect(again.rgba[3], 0);
        expect(again.rgba[0], closeTo(150, 6));
        expect(await saveCutout(photo, Uint8List(200 * 300)), isNull);
      });
    });

    testWidgets('фото с телефона, повёрнутое камерой, открывается прямо', (tester) async {
      await tester.runAsync(() async {
        final p = ball();
        p.exif.imageIfd.orientation = 6;
        final opened = (await openPicture(img.encodeJpg(p)))!;
        expect((opened.width, opened.height), (300, 200));
      });
    });

    testWidgets('ластик стирает, «Отменить мазок» возвращает', (tester) async {
      late OpenedPicture photo;
      await tester.runAsync(() async => photo = (await openPicture(img.encodeJpg(ball())))!);
      CutoutFile? cut;
      await tester.pumpWidget(LumenApp(store: MemoryBookStore()));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      showCutout(
        context,
        photo,
        find: (_) async => Uint8List(200 * 300)..fillRange(0, 200 * 200, 255),
      ).then((v) => cut = v);
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await settle();
      expect(find.text('Убираю фон…'), findsNothing);
      final canvas = tester.getRect(find.bySemanticsLabel(RegExp('^Картинка: водите')));
      await tester.dragFrom(canvas.center, const Offset(30, 0));
      await tester.pump();
      await tester.tap(find.text('Отменить мазок'));
      await tester.pump();
      expect(find.text('Отменить мазок'), findsNothing);
      // Предмет показан крупно посередине; стереть всё, что выше середины.
      for (var y = canvas.top + 4; y < canvas.center.dy - 20; y += 14) {
        await tester.dragFrom(Offset(canvas.left + 2, y), Offset(canvas.width - 4, 0));
      }
      await tester.pump();
      await tester.tap(find.text('Готово'));
      await settle();
      expect(cut, isNotNull);
      // Было 200 × 200, сверху стёрта примерно половина.
      expect(cut!.aspect, inInclusiveRange(1.6, 3.2));
    });
  });
}

extension on ShelfToy {
  ShelfToy withId(String id) => ShelfToy(id: id, figure: figure, size: size, book: book, dy: dy);
}
