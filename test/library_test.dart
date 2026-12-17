import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/library/chapter_content.dart';
import 'package:lumen/library/library_scope.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';

void main() {
  testWidgets('добавленная книга видна в библиотеке и сразу открывается текстом', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = MemoryBookStore();
    final book = parsePlainText(
      'Глава 1\n\nНочь была тиха.\n\nГлава 2\n\nНаступило утро.',
      title: 'Тихая ночь',
    ).toBook('b1', addedAt: DateTime(2026, 11, 27), sourceName: 'Тихая ночь.txt');
    await store.save(book);

    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();
    expect(find.text('Тихая ночь'), findsWidgets);

    // Списка глав нет: сразу текст первой главы.
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    // Книга вылетает с кнопками (как на полке); «Слушать» — текст под голосом.
    await tester.tap(find.text('Слушать').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ночь была тиха.'), findsOneWidget);

    // Вторая глава — через «Главы» в шторке плеера.
    await tester.tap(find.byTooltip('Плеер и настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Главы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Глава 2').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Наступило утро.'), findsOneWidget);
  });

  testWidgets('строки разделов сразу под поиском, даже с «чёлкой» iPhone', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);

    final store = MemoryBookStore();
    await store.save(const Book(id: 'a', title: 'Мёртвые души', author: 'Гоголь'));
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();

    final search = tester.getRect(find.byType(TextField));
    final rows = tester.getRect(find.text('Книги').last);
    // Поле 46 pt, текст в нём по центру: от текста до строк разделов — обычный зазор.
    expect(rows.top - search.bottom, lessThan(50));
  });

  testWidgets('поиск по названию и автору', (tester) async {
    final store = MemoryBookStore();
    await store.save(const Book(id: 'a', title: 'Мёртвые души', author: 'Гоголь'));
    await store.save(const Book(id: 'b', title: 'Капитанская дочка', author: 'Пушкин'));
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'мертвые');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Мёртвые души, Гоголь'), findsOneWidget);
    expect(find.bySemanticsLabel('Капитанская дочка, Пушкин'), findsNothing);

    await tester.enterText(find.byType(TextField), 'пушкин');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Капитанская дочка, Пушкин'), findsOneWidget);
  });

  test('Library.addText сохраняет книгу с главами', () async {
    final library = Library(MemoryBookStore());
    final book = await library.addText('Глава 1\n\nРаз.\n\nГлава 2\n\nДва.', title: 'Счёт');
    final saved = await library.store.book(book.id);
    expect(saved!.title, 'Счёт');
    expect(saved.chapters.map((c) => c.id), ['${book.id}/0', '${book.id}/1']);
    expect(bookFormat(saved), 'Текст');
  });

  test('подписи по-русски', () {
    expect(chaptersLabel(1), '1 глава');
    expect(chaptersLabel(3), '3 главы');
    expect(chaptersLabel(14), '14 глав');
    expect(chaptersLabel(22), '22 главы');
    expect(listeningTime(900 * 90), '1 ч 30 мин');
    expect(listeningTime(100), '< 1 мин');
    expect(BookCover.colorsFor('abc'), BookCover.colorsFor('abc'));
  });

  test('картинки встают между абзацами по месту', () {
    final chapter = Chapter.fromParagraphs(
      title: 'Г',
      paragraphs: ['А', '', 'Б'],
      images: const [
        ChapterImage(position: 0, name: 'a.png'),
        ChapterImage(position: 2, name: 'b.png'),
        ChapterImage(position: 3, name: 'c.png'),
      ],
    );
    // Пустой абзац выпал: картинка «перед третьим» стала «перед вторым».
    final items = chapterItems(chapter);
    expect(
      items.map(
        (i) => switch (i) {
          ParagraphItem(:final text) => text,
          ImageItem(:final image) => image.name,
        },
      ),
      ['a.png', 'А', 'b.png', 'Б', 'c.png'],
    );
  });

  testWidgets('«Обложки»: книга вылетает с кнопками, статистика, удаление в самом низу', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    await store.save(
      parsePlainText(
        'Глава 1\n\nНочь была тиха.\n\nГлава 2\n\nНаступило утро.',
        title: 'Тихая ночь',
      ).toBook('b1'),
    );
    final day = DateTime.now();
    await store.addReadingTime(day, 1500, bookId: 'b1');
    await store.addReadingTime(day, 600, bookId: 'b1', listening: true);

    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    for (final label in ['Читать', 'Слушать', 'Изменить книгу', 'На полку…', 'Статистика книги']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // «Удалить из библиотеки» — ниже всех остальных кнопок.
    final delete = tester.getTopLeft(find.text('Удалить из библиотеки')).dy;
    expect(delete, greaterThan(tester.getTopLeft(find.text('Статистика книги')).dy));

    await tester.tap(find.text('Статистика книги'));
    await tester.pumpAndSettle();
    expect(find.text('35 мин'), findsWidgets); // всего и самый долгий заход
    expect(find.text('25 мин'), findsOneWidget);
    expect(find.text('10 мин'), findsOneWidget);
    expect(find.text('Последние две недели'), findsOneWidget);
    await tester.tap(find.byTooltip('Назад').last);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить из библиотеки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить').last);
    await tester.pumpAndSettle();
    expect(await store.watchBooks().first, isEmpty);
  });

  testWidgets('«Список»: нажатие на строку — та же сцена книги', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    await store.save(parsePlainText('Глава 1\n\nРаз.', title: 'Тихая ночь').toBook('b1'));
    await tester.pumpWidget(LumenApp(store: store));
    await tester.tap(find.bySemanticsLabel(AppTab.library.label));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Вид библиотеки')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Список').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    for (final label in ['Читать', 'Слушать', 'Статистика книги', 'Удалить из библиотеки']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });
}
