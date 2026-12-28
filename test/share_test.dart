import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/recap/recap_art.dart';
import 'package:lumen/recap/recap_card.dart';
import 'package:lumen/recap/recap_data.dart';
import 'package:lumen/recap/recap_screen.dart';
import 'package:lumen/share/picture_out.dart';
import 'package:lumen/share/picture_page.dart';
import 'package:lumen/share/quote_card.dart';
import 'package:lumen/share/quote_studio.dart';
import 'package:lumen/shell/app_navigator.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Запоминает, что ушло: настоящих «Фото» и окна «Поделиться» в тестах нет.
class _Out extends PictureOut {
  final saved = <String>[];
  final shared = <String>[];
  Uint8List? png;

  @override
  Future<String?> save(Uint8List png, String name) async {
    this.png = png;
    saved.add(name);
    return 'Сохранено';
  }

  @override
  Future<void> share(Uint8List png, String name, Rect origin) async {
    expect(origin.isEmpty, isFalse);
    shared.add(name);
  }
}

void main() {
  late MemoryBookStore store;
  late _Out out;

  Future<void> start(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    out = _Out();
    PictureOut.instance = out;
    addTearDown(() => PictureOut.instance = const PictureOut());
    store = MemoryBookStore();
    for (final (id, title) in [('b1', 'Тихая ночь'), ('b2', 'Утро')]) {
      await store.save(
        parsePlainText(
          'Глава 1\n\nВетер стих. Ночь была тиха. Пели птицы.\n\nГлава 2\n\nНаступило утро.',
          title: title,
        ).toBook(id, addedAt: DateTime(2026, 12)),
      );
    }
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
  }

  /// Картинка рисуется настоящим движком: ему нужно настоящее время.
  Future<void> press(WidgetTester tester, String label) async {
    await tester.runAsync(() async {
      await tester.tap(find.text(label));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(390, 844), const Size(1280, 800), const Size(360, 640)]) {
    testWidgets('Цитата картинкой: вид, размер, подпись и сохранение (${size.width})', (
      tester,
    ) async {
      await start(tester, size: size);
      const quote = Quote(id: 'q', text: 'Ночь была тиха.', chapter: 0);
      showQuotePicture(appNavigator.currentContext!, (await store.book('b1'))!, quote);
      await tester.pumpAndSettle();

      QuoteCard card() => tester.widgetList<QuoteCard>(find.byType(QuoteCard)).first;
      expect(card().style, QuoteStyle.page);
      expect(card().around.before, 'Ветер стих. ');
      expect(card().around.after.first, ' Пели птицы.');

      await tester.tap(find.bySemanticsLabel('Обложка'));
      await tester.tap(find.text('Квадрат'));
      await tester.tap(find.text('Подпись Lumen'));
      await tester.pumpAndSettle();
      expect(card().style, QuoteStyle.cover);
      expect(card().format, PictureFormat.square);
      expect(card().signed, isFalse);

      await press(tester, size.width > 800 ? 'Сохранить картинку' : 'Сохранить');
      expect(out.saved, ['Lumen, цитата']);
      // Ширина картинки 1080: восемь байт размера в заголовке PNG.
      final head = ByteData.sublistView(out.png!);
      expect((head.getUint32(16), head.getUint32(20)), (1080, 1080));
      await press(tester, 'Поделиться');
      expect(out.shared, ['Lumen, цитата']);

      // Выбор помнится до следующей цитаты.
      await tester.tap(find.bySemanticsLabel('Закрыть'));
      await tester.pumpAndSettle();
      showQuotePicture(appNavigator.currentContext!, (await store.book('b1'))!, quote);
      await tester.pumpAndSettle();
      expect(card().style, QuoteStyle.cover);
    });
  }

  Future<void> january() async {
    for (var day = 18; day <= 24; day++) {
      await store.addReadingTime(DateTime(2027, 1, day), 3600, bookId: 'b1', listening: true);
    }
    await store.addReadingTime(DateTime(2027, 1, 3), 1800, bookId: 'b2');
    await store.saveInfo('b2', const BookInfo(finished: LooseDate(2027, 1, 3)));
    await store.saveProgress('b1', 1, 1);
  }

  testWidgets('Итоги: месяц, год, картинка и дата, которой не хватает', (tester) async {
    await start(tester);
    await january();
    showOver(appNavigator.currentContext!, RecapScreen(now: DateTime(2027, 1, 31)));
    await tester.pumpAndSettle();
    expect(find.text('Январь 2027'), findsOneWidget);
    expect(find.text('7 ч 30 мин, 8 дней из 31'), findsOneWidget);
    expect(find.text('7, с 18 по 24 января'), findsOneWidget);
    expect(find.text('Книги месяца', skipOffstage: false), findsOneWidget);

    await press(tester, 'Поделиться картинкой');
    expect(find.text('Мой январь'), findsOneWidget);
    await press(tester, 'Поделиться');
    expect(out.shared, ['Lumen, январь 2027']);
    await tester.tap(find.bySemanticsLabel('Закрыть'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Год'));
    await tester.pumpAndSettle();
    expect(find.text('7 ч 30 мин, дочитано 1 книга'), findsOneWidget);
    expect(find.byType(YearShelves), findsOneWidget);
    // Книга дошла до конца, а когда — неизвестно.
    await tester.scrollUntilVisible(
      find.text('Когда вы дочитали «Тихая ночь»?'),
      200,
      scrollable: find
          .descendant(of: find.byType(RecapScreen), matching: find.byType(Scrollable))
          .first,
    );
  });

  test('Карточка «готов» видна первую неделю месяца', () {
    expect(RecapReadyCard.monthFor(DateTime(2027, 1, 1)), (2026, 12));
    expect(RecapReadyCard.monthFor(DateTime(2027, 2, 7)), (2027, 1));
    expect(RecapReadyCard.monthFor(DateTime(2027, 2, 8)), isNull);
  });

  testWidgets('Карточка ведёт в итоги прошлого месяца; без чтения её нет', (tester) async {
    await start(tester);
    await january();
    Future<void> card(DateTime now) async {
      showOver(appNavigator.currentContext!, Scaffold(body: RecapReadyCard(now: now)));
      await tester.pumpAndSettle();
    }

    await card(DateTime(2027, 1, 2));
    expect(find.textContaining('готов'), findsNothing);
    await card(DateTime(2027, 2, 2));
    expect(find.text('7 ч 30 мин, дочитано 1 книга'), findsOneWidget);
    await tester.tap(find.text('Ваш январь готов'));
    await tester.pumpAndSettle();
    expect(find.text('Январь 2027'), findsOneWidget);
  });

  testWidgets('Пустой месяц и год без данных', (tester) async {
    await start(tester);
    final data = await RecapData.load(store, null);
    expect(RecapData.summary(data.source.month(2027, 1)), 'Дней с книгой пока нет');
    showRecap(appNavigator.currentContext!);
    await tester.pumpAndSettle();
    expect(find.text('Дней с книгой пока нет'), findsOneWidget);
    expect(find.text('Поделиться картинкой'), findsNothing);
    await tester.tap(find.text('Год'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
