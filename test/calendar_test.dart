import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_stats.dart';
import 'package:lumen/recap/calendar_screen.dart';
import 'package:lumen/share/picture_page.dart';
import 'package:lumen/shell/app_navigator.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late MemoryBookStore store;

  Future<void> start(WidgetTester tester, {Size size = const Size(390, 1400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = MemoryBookStore();
    for (final (id, title) in [('b1', 'Тихая ночь'), ('b2', 'Утро')]) {
      await store.save(
        Book(
          id: id,
          title: title,
          addedAt: DateTime(2026, 10),
          chapters: [
            Chapter.fromParagraphs(id: '$id/0', title: 'Глава', paragraphs: ['Текст главы.']),
          ],
        ),
      );
    }
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, DateTime now) async {
    showOver(appNavigator.currentContext!, CalendarScreen(now: now));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Pattern label) async {
    await tester.tap(find.bySemanticsLabel(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Дни месяца, книги дня и соседние месяцы', (tester) async {
    await start(tester);
    // До записи по книгам: день есть, книги нет.
    await store.addReadingTime(DateTime(2026, 10, 14), 1200);
    await store.addReadingTime(DateTime(2026, 12, 28), 600, bookId: 'b2');
    await store.addReadingTime(DateTime(2026, 12, 28), 1800, bookId: 'b1', listening: true);
    await store.addReadingTime(DateTime(2026, 12, 29), 300, bookId: 'b1');
    await store.saveInfo('b2', const BookInfo(finished: LooseDate(2026, 12, 28)));
    await open(tester, DateTime(2026, 12, 29, 15));

    expect(find.text('Декабрь 2026'), findsOneWidget);
    expect(find.text('2 дня с книгой, 45 мин'), findsOneWidget);
    expect(find.text('Сегодня'), findsOneWidget);
    expect(find.text('читали 5 мин'), findsOneWidget);

    await tap(tester, '28 декабря, 40 мин, цель дня выполнена, дочитана книга');
    expect(find.text('28 декабря, понедельник'), findsOneWidget);
    expect(find.text('слушали 30 мин'), findsOneWidget);
    expect(find.text('читали 10 мин, дочитана'), findsOneWidget);
    await tap(tester, '27 декабря, не читали');
    expect(find.text('В этот день не читали'), findsOneWidget);
    // Завтра ещё не наступило.
    await tap(tester, '30 декабря');
    expect(find.text('27 декабря, воскресенье'), findsOneWidget);

    // Пустой ноябрь не пропускается.
    await tap(tester, 'Раньше');
    expect(find.text('Ноябрь 2026'), findsOneWidget);
    expect(find.text('Дней с книгой нет'), findsOneWidget);
    await tap(tester, 'Раньше');
    expect(find.text('14 октября, среда'), findsOneWidget);
    expect(find.text('С какой книгой, не записано.'), findsOneWidget);
    await tap(tester, '13 октября, не читали');
    expect(find.text('Минуты считаются с 14 октября'), findsOneWidget);
    // Раньше первого дня идти некуда.
    await tap(tester, 'Раньше');
    expect(find.text('Октябрь 2026'), findsOneWidget);
  });

  testWidgets('Открывается с карточки цели, книга ведёт в свою статистику', (tester) async {
    await start(tester, size: const Size(1280, 900));
    await store.addReadingTime(DateTime.now(), 2400, bookId: 'b1');
    await tap(tester, AppTab.profile.label);
    await tap(tester, RegExp('^Цель дня'));
    expect(find.byType(CalendarScreen), findsOneWidget);
    await tap(tester, 'Тихая ночь: читали 40 мин');
    expect(find.byType(BookStatsScreen), findsOneWidget);
  });

  testWidgets('Без единого дня чтения', (tester) async {
    await start(tester);
    await open(tester, DateTime(2026, 12, 29));
    expect(find.text('Сегодня ещё не читали'), findsOneWidget);
    await tap(tester, 'Раньше');
    expect(find.text('Декабрь 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
