import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('полка видна в «Полках», открывается и украшается предметом', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        wood: ShelfWood.oak,
        wall: ShelfWall.warm,
        items: [ShelfItem.book('b1')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Полки'));
    await tester.pumpAndSettle();
    expect(find.text('На лето'), findsOneWidget);

    await tester.tap(find.text('На лето'));
    await tester.pumpAndSettle();
    expect(find.text('1 книга · Дуб'), findsOneWidget);

    await tester.tap(find.text('Украсить'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Растение'));
    await tester.pumpAndSettle();
    final shelf = (await store.watchShelves().first).single;
    expect(shelf.items, [const ShelfItem.book('b1'), const ShelfItem.decor(Decor.plant)]);

    // Вид полки: стена и подсветка.
    await tester.tap(find.text('Полка'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Стена: Ночь'));
    await tester.pumpAndSettle();
    expect((await store.watchShelves().first).single.wall, ShelfWall.night);
  });

  testWidgets('«Читать» открывает книгу страницами; касание посередине — строка настроек', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();

    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    // Ничего лишнего: внизу только глава и номер страницы.
    expect(find.text('1 из 1'), findsOneWidget);
    expect(find.byTooltip('Шрифт и размер').hitTestable(), findsNothing);

    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Шрифт и размер').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Шрифт и размер'));
    await tester.pumpAndSettle();
    expect(find.text('Сбросить'), findsOneWidget);
  });

  test('«Слушаю» и «Читаю» считают минуты в один день', () async {
    final store = MemoryBookStore();
    final day = DateTime(2026, 12, 14);
    await store.addReadingTime(day, 90);
    await store.addReadingTime(day, 60);
    expect((await store.readingDays()).minutesOn(day), 2);
  });
}
