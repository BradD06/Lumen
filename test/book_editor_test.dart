import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_editor.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final editorList = find
      .descendant(of: find.byType(BookEditor), matching: find.byType(Scrollable))
      .first;

  Future<MemoryBookStore> library(WidgetTester tester, {Size size = const Size(1179, 2556)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    for (final (id, title) in [('b1', 'Тихая ночь'), ('b2', 'Утро'), ('b3', 'Вечер')]) {
      await store.save(
        parsePlainText(
          'Глава 1\n\nНочь была тиха. Ветер стих.\n\nГлава 2\n\nНаступило утро.',
          title: title,
        ).toBook(id, addedAt: DateTime(2026, 12, 1)),
      );
    }
    return store;
  }

  Future<void> openEditor(WidgetTester tester, MemoryBookStore store) async {
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();
    await tester.longPress(find.bySemanticsLabel('Тихая ночь').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить книгу'));
    await tester.pumpAndSettle();
  }

  testWidgets('«Изменить книгу»: название, статус, оценка, цикл, теги и формат сохраняются', (
    tester,
  ) async {
    final store = await library(tester);
    await openEditor(tester, store);
    expect(find.text('Изменить книгу'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Тихая ночь'), 'Тихая ночь у моря');
    await tester.enterText(find.widgetWithText(TextField, 'Автор'), 'Ирина Лесная');

    // Статус: сам «Хочу прочитать», выбираем «Отложена».
    await tester.tap(find.textContaining('Хочу прочитать'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отложена'));
    await tester.pumpAndSettle();

    // Оценка: полоса до конца — 10, потом «Готово».
    await tester.tap(find.text('Оценка'));
    await tester.pumpAndSettle();
    final bar = find.bySemanticsLabel('Оценка').last;
    await tester.tapAt(tester.getTopRight(bar) + const Offset(-1, 4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Добавить жанры и теги'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Фэнтези'));
    await tester.enterText(find.byType(TextField).last, 'на ночь');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать «на ночь»'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Готово · выбрано 2'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'например, Дюна'), 'Гавань');
    await tester.enterText(find.widgetWithText(TextField, '1'), '2');
    await tester.scrollUntilVisible(find.text('Аудио'), 200, scrollable: editorList);
    await tester.ensureVisible(find.text('Аудио'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Аудио'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle();

    final info = (await store.watchInfos().first)['b1']!;
    expect(info.status, ReadStatus.paused);
    expect(info.rating, 10);
    expect(info.tags, ['Фэнтези', '# на ночь']);
    expect(info.series, 'Гавань');
    expect(info.seriesNumber, 2);
    expect(info.formats, {BookFormat.audio});
    final book = (await store.watchBooks().first).firstWhere((b) => b.id == 'b1');
    expect(book.title, 'Тихая ночь у моря');
    expect(book.author, 'Ирина Лесная');
  });

  testWidgets('«Один мир»: книги цикла встают на полке подряд под табличкой мира', (tester) async {
    final store = await library(tester);
    await store.saveInfo('b2', const BookInfo(series: 'Гавань', seriesNumber: 1));
    await store.saveInfo('b1', const BookInfo(series: 'Гавань', seriesNumber: 2));
    await store.saveShelf(
      const Shelf(
        id: 's',
        name: 'Море',
        items: [ShelfItem.book('b1'), ShelfItem.book('b3'), ShelfItem.book('b2')],
      ),
    );
    await openEditor(tester, store);
    await tester.scrollUntilVisible(
      find.text('Связать с другими циклами'),
      200,
      scrollable: editorList,
    );
    await tester.ensureVisible(find.text('Связать с другими циклами'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Связать с другими циклами'));
    await tester.pumpAndSettle();
    expect(find.text('цикл · 2 книги · эта книга здесь'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'например, Мир Северных морей'), 'Мир');
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect((await store.watchWorlds().first).single.title, 'Мир');
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final shelf = (await store.watchShelves().first).single;
    expect(shelf.bookIds, ['b2', 'b1', 'b3']);
    expect(shelf.groups.single.name, 'Мир');
  });

  testWidgets('«Один мир» без названия: «Готово» сохраняет мир по имени цикла', (tester) async {
    final store = await library(tester);
    await store.saveInfo('b1', const BookInfo(series: 'Гавань', seriesNumber: 1));
    await openEditor(tester, store);
    await tester.scrollUntilVisible(
      find.text('Связать с другими циклами'),
      200,
      scrollable: editorList,
    );
    await tester.ensureVisible(find.text('Связать с другими циклами'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Связать с другими циклами'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('По порядку'), findsNothing);
    expect((await store.watchWorlds().first).single.title, 'Гавань');
  });

  testWidgets('на широком окне — две колонки: обложка слева, поля справа', (tester) async {
    final store = await library(tester, size: const Size(3840, 2400));
    await openEditor(tester, store);
    expect(find.text('Сохранить'), findsOneWidget);
    expect(find.text('Отменить'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Где книга')).dx, greaterThan(700));
    await tester.tap(find.text('Цитаты'));
    await tester.pumpAndSettle();
    expect(find.textContaining('подержите'), findsOneWidget);
    await tester.tap(find.text('Арты'));
    await tester.pumpAndSettle();
    expect(find.text('Добавить арт'), findsOneWidget);
  });
}
