import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, Opacity, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/screens/book_screen.dart';
import 'package:lumen/shell/island.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen/theme/graphite.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';

void main() {
  testWidgets('остров переключает разделы, профиль — кружок в углу', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const LumenApp());
    await tester.pumpAndSettle();
    for (final tab in AppTab.values) {
      expect(find.bySemanticsLabel(tab.label), findsOneWidget);
    }
    expect(find.text('Здесь будет ваша книга'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    expect(find.text('Профиль и настройки'), findsOneWidget);
    expect(find.text('Сервер голоса'), findsOneWidget);
    // В интерфейсе нет слова «ПК», только «сервер».
    expect(find.textContaining('ПК'), findsNothing);
  });

  testWidgets('кнопка на главной открывает «Добавить книгу»', (tester) async {
    await tester.pumpWidget(const LumenApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить книгу').first);
    await tester.pumpAndSettle();
    expect(find.text('Выбрать файл'), findsOneWidget);
  });

  testWidgets('Ctrl+5 открывает «Голоса» (на Mac — ⌘5)', (tester) async {
    await tester.pumpWidget(const LumenApp());
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    // Сервер голоса только в настройках (Брэд, 21.12.2026), здесь — ссылка туда.
    expect(find.text('Сервер голоса'), findsNothing);
    await tester.tap(find.text('Открыть настройки'));
    await tester.pumpAndSettle();
    expect(find.text('Сервер голоса'), findsOneWidget);
  });

  /// Середина песочного кружка против середины подписи раздела.
  double bubbleOff(WidgetTester tester, AppTab tab) =>
      tester.getCenter(find.byKey(const Key('island-bubble'))).dx -
      tester.getCenter(find.bySemanticsLabel(tab.label)).dx;

  testWidgets('кружок выбранного раздела плавно едет по острову', (tester) async {
    await tester.pumpWidget(const LumenApp());
    await tester.pumpAndSettle();
    expect(bubbleOff(tester, AppTab.home), closeTo(0, 1));

    await tester.tap(find.bySemanticsLabel(AppTab.voices.label));
    await tester.pump();
    await tester.pump(IslandMetrics.move ~/ 2);
    expect(bubbleOff(tester, AppTab.home), greaterThan(5));
    expect(bubbleOff(tester, AppTab.voices), lessThan(-5));

    await tester.pumpAndSettle();
    expect(bubbleOff(tester, AppTab.voices), closeTo(0, 1));
  });

  testWidgets('в профиле кружок прячется в остров и возвращается', (tester) async {
    await tester.pumpWidget(const LumenApp());
    double opacity() => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byKey(const Key('island-bubble')),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(opacity(), 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Профиль и настройки'), findsOneWidget);
    expect(opacity(), 0);

    await tester.tap(find.bySemanticsLabel(AppTab.add.label));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    expect(bubbleOff(tester, AppTab.add), closeTo(0, 1));
  });

  testWidgets('порядок острова', (tester) async {
    await tester.pumpWidget(const LumenApp());
    final order = ['Главная', 'Каталог', 'Библиотека', 'Добавить', 'Голоса'];
    expect(AppTab.island.map((t) => t.label), order);
    final xs = [for (final label in order) tester.getCenter(find.bySemanticsLabel(label)).dx];
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThan(xs[i - 1]));
    }
  });

  testWidgets('цель дня — в профиле', (tester) async {
    final store = MemoryBookStore();
    await store.addReadingTime(DateTime.now(), 60 * 12);
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    expect(find.text('12 из 30 мин сегодня'), findsOneWidget);
  });

  testWidgets('стиль приложения переключается в профиле', (tester) async {
    addTearDown(() => Graphite.palette = Palette.dark);
    await tester.pumpWidget(const LumenApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Светлый'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Светлый'));
    await tester.pumpAndSettle();
    expect(Graphite.isLight, isTrue);
    expect(Graphite.background, Palette.light.background);
    await tester.tap(find.text('Тёмный'));
    await tester.pumpAndSettle();
    expect(Graphite.background, Palette.dark.background);
  });

  for (final (what, size) in [('Mac', Size(1708, 960)), ('телефон', Size(390, 844))]) {
    testWidgets('обложка на главной видна целиком и открывает книгу: $what', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = MemoryBookStore();
      await store.save(
        Book(
          id: 'b1',
          title: 'World of Warcraft. Трилогия Войны Древних',
          author: 'Ричард Кнаак',
          chapters: [
            Chapter.fromParagraphs(
              id: 'b1/0',
              index: 0,
              title: 'Глава 1',
              paragraphs: ['Ночь была тиха.'],
            ),
          ],
        ),
      );
      await store.saveProgress('b1', 0, .3);
      await tester.pumpWidget(LumenApp(store: store));
      await tester.pumpAndSettle();

      final hero = tester.getRect(find.byKey(const Key('home-hero')));
      expect(hero.height, lessThan(size.height / 2));
      // Размытый фон — первая обложка баннера, сама книга — вторая.
      final cover = tester.getRect(find.byType(BookCover).at(1));
      expect(cover.width / cover.height, closeTo(2 / 3, .01));
      expect(hero.contains(cover.topLeft) && hero.contains(cover.bottomRight), isTrue);

      await tester.tapAt(cover.center);
      await tester.pumpAndSettle();
      expect(find.byType(BookScreen), findsOneWidget);
    });
  }

  testWidgets('«Продолжить» — книга, которую слушали последней, а не последняя добавленная', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    Book book(String id, String chapter, DateTime added) => Book(
      id: id,
      title: 'Книга $id',
      addedAt: added,
      chapters: [
        Chapter.fromParagraphs(id: '$id/0', title: chapter, paragraphs: ['Текст главы.']),
      ],
    );
    // Как после перезапуска: ничего не играет, место сохранено в базе.
    final store = MemoryBookStore();
    await store.save(book('old', 'Утро', DateTime(2026, 12, 1)));
    await store.save(book('new', 'Вечер', DateTime(2026, 12, 18)));
    await store.saveProgress('new', 0, 0.2);
    await store.saveProgress('old', 0, 0.5);

    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Открыть книгу «Книга old»'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Книга new, ')), findsOneWidget);
    // Баннер невысокий (Брэд, 25.12.2026): следующая книга видна в верхней половине экрана.
    expect(tester.getBottomLeft(find.text('Книга new').last).dy, lessThan(844 / 2));
  });
}
