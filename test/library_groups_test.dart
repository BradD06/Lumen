import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_editor.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// Поиск по полке, свои жанры, подборки и правка всего цикла (Брэд, 29.12.2026).
void main() {
  Future<MemoryBookStore> library(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    for (final (id, title, author) in [
      ('b1', 'Мессия', 'Герберт'),
      ('b2', 'Пески', 'Герберт'),
      ('b3', 'Вечер', 'Чехов'),
    ]) {
      await store.save(Book(id: id, title: title, author: author));
    }
    await store.saveInfo('b1', const BookInfo(series: 'Дюна', seriesNumber: 2));
    await store.saveInfo('b2', const BookInfo(series: 'Дюна', seriesNumber: 1));
    return store;
  }

  Future<Map<String, BookInfo>> infos(MemoryBookStore store) => store.watchInfos().first;

  final titleField = find.byWidgetPredicate(
    (w) => w is TextField && (w.decoration?.hintText?.startsWith('например') ?? false),
  );
  Finder numberOf(String id) =>
      find.descendant(of: find.byKey(ValueKey(id)), matching: find.byType(TextField));

  testWidgets('поиск находит книги по циклу и ведёт на страницу цикла', (tester) async {
    final store = await library(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);
    await tester.tap(find.byTooltip('Поиск'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'дюна');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Мессия, Герберт'), findsOneWidget);
    expect(find.bySemanticsLabel('Пески, Герберт'), findsOneWidget);
    expect(find.bySemanticsLabel('Вечер, Чехов'), findsNothing);

    await tester.tap(find.text('Дюна · 2'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Изменить весь цикл'), findsOneWidget);
    // По номерам в цикле.
    expect(
      tester.getTopLeft(find.bySemanticsLabel('Пески, Герберт')).dx,
      lessThan(tester.getTopLeft(find.bySemanticsLabel('Мессия, Герберт')).dx),
    );
    await tester.tap(find.text('‹ Поиск'));
    await tester.pumpAndSettle();
    expect(find.text('дюна'), findsOneWidget);
  });

  testWidgets('поиск на полках показывает только найденные книги', (tester) async {
    final store = await library(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(find.byTooltip('Поиск'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Вечер')), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'дюна');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Вечер')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Мессия')), findsOneWidget);
  });

  testWidgets('табличка на полке: цикл правится сразу у всех книг', (tester) async {
    final store = await library(tester);
    await store.saveWorld(
      const BookWorld(id: 'w', title: 'Мир', parts: [WorldPart.series('Дюна')]),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openLibrary(tester);
    await tester.tap(find.bySemanticsLabel('Табличка «Дюна»: изменить'));
    await tester.pumpAndSettle();

    await tester.enterText(titleField, 'Хроники Дюны');
    await tester.enterText(numberOf('b1'), '3');
    await tester.tap(find.text('Вечер').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово · 3'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final now = await infos(store);
    expect(
      {for (final id in now.keys) id: (now[id]!.series, now[id]!.seriesNumber)},
      {'b1': ('Хроники Дюны', 3), 'b2': ('Хроники Дюны', 1), 'b3': ('Хроники Дюны', 4)},
    );
    expect((await store.watchWorlds().first).single.parts, const [
      WorldPart.series('Хроники Дюны'),
    ]);
  });

  testWidgets('мир: найти поиском, открыть из библиотеки, создать', (tester) async {
    final store = await library(tester);
    await store.saveWorld(
      const BookWorld(
        id: 'w',
        title: 'Арракис',
        parts: [WorldPart.book('b3'), WorldPart.series('Дюна')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);
    // Кнопка мира под видами библиотеки; книги — по списку мира.
    await tester.tap(find.text('Арракис · 3'));
    await tester.pumpAndSettle();
    double left(String label) => tester.getTopLeft(find.bySemanticsLabel(label)).dx;
    expect(left('Вечер, Чехов'), lessThan(left('Пески, Герберт')));
    await tester.tap(find.byTooltip('Изменить мир'));
    await tester.pumpAndSettle();
    await tester.enterText(titleField, 'Мир песков');
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('Мир песков'), findsOneWidget);
    await tester.tap(find.text('‹ Библиотека'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Поиск'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'песков');
    await tester.pumpAndSettle();
    expect(find.text('Мир песков · 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Вечер, Чехов'), findsOneWidget);
    await tester.tap(find.text('‹ Библиотека'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Миры'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Миры'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Новый мир'));
    await tester.pumpAndSettle();
    await tester.enterText(titleField, 'Другой');
    await tester.tap(find.text('Добавить цикл или книгу'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вечер').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Изменить мир'), findsOneWidget);
    expect((await store.watchWorlds().first).last.parts, const [WorldPart.book('b3')]);

    // Удалить из списка миров: с вопросом, книги и циклы остаются.
    await tester.tap(find.text('‹ Миры'));
    await tester.pumpAndSettle();
    final trash = find.byTooltip('Удалить «Мир песков»');
    await tester.tap(trash);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect((await store.watchWorlds().first).length, 2);
    await tester.tap(trash);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(trash, findsNothing);
    expect((await store.watchWorlds().first).single.title, 'Другой');
    expect((await store.watchBooks().first).length, 3);
    expect((await infos(store))['b1']!.series, 'Дюна');
  });

  testWidgets('подборка: создать, открыть с библиотеки, удалить', (tester) async {
    final store = await library(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);
    await tester.scrollUntilVisible(
      find.text('Подборки'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подборки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать'));
    await tester.pumpAndSettle();
    await tester.enterText(titleField, 'На отпуск');
    await tester.tap(find.byKey(const ValueKey('b3')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово · 1'));
    await tester.pumpAndSettle();
    expect((await infos(store))['b3']!.collections, ['На отпуск']);
    expect(find.bySemanticsLabel('Вечер, Чехов'), findsOneWidget);
    expect(find.bySemanticsLabel('Пески, Герберт'), findsNothing);

    await tester.tap(find.byTooltip('Изменить подборку'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить').last);
    await tester.pumpAndSettle();
    expect((await infos(store))['b3']?.collections ?? const [], isEmpty);
    expect(find.text('Подборок пока нет'), findsOneWidget);
    expect((await store.watchBooks().first).length, 3);
  });

  testWidgets('«Изменить книгу»: свой жанр, подборка и весь цикл, не теряя правок', (tester) async {
    final store = await library(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);
    await tester.longPress(find.bySemanticsLabel('Мессия, Герберт'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить книгу'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Добавить жанры и теги'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Космоопера');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать жанр «Космоопера»'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово · выбрано 1'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Добавить в подборку'));
    await tester.pumpAndSettle();
    await tester.enterText(titleField.last, 'На отпуск');
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();

    final list = find
        .descendant(of: find.byType(BookEditor), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(find.text('Изменить весь цикл'), 200, scrollable: list);
    await tester.ensureVisible(find.text('Изменить весь цикл'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить весь цикл'));
    await tester.pumpAndSettle();
    await tester.enterText(titleField.last, 'Арракис');
    await tester.tap(find.text('Готово · 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 1));

    final now = await infos(store);
    expect(now['b1']!.tags, ['Космоопера']);
    expect(now['b1']!.collections, ['На отпуск']);
    expect((now['b1']!.series, now['b1']!.seriesNumber), ('Арракис', 2));
    expect(now['b2']!.series, 'Арракис');
  });
}
