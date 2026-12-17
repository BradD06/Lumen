import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/library/book_transitions.dart';
import 'package:lumen/reader/full_player.dart';
import 'package:lumen/reader/narration_controls.dart';
import 'package:lumen/reader/player_sheet.dart';
import 'package:lumen/reader/reading_panel.dart';
import 'package:lumen/reader/vinyl_view.dart';
import 'package:lumen/screens/book_screen.dart';
import 'package:lumen/shell/island.dart';
import 'package:lumen/theme/fading_glass.dart';
import 'package:lumen/shell/profile_button.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';

Future<void> _openChapter(WidgetTester tester, String chapter) async {
  final store = MemoryBookStore();
  final text = [
    for (var c = 1; c <= 3; c++) ...[
      'Глава $c',
      for (var p = 0; p < 40; p++) 'Абзац $p главы $c. Ночь была тиха, и город спал.',
    ],
  ].join('\n\n');
  await store.save(parsePlainText(text, title: 'Тихая ночь').toBook('b1'));
  await tester.pumpWidget(LumenApp(store: store));
  await tester.tap(find.bySemanticsLabel(AppTab.library.label));
  await tester.pumpAndSettle();
  // Книга сразу открывается текстом (впервые — с первой главы); другая глава —
  // через «Главы» в плеере.
  await tester.tap(find.bySemanticsLabel('Тихая ночь'));
  await tester.pumpAndSettle();
  if (chapter != 'Глава 1') {
    await _openSheet(tester);
    await tester.tap(find.text('Главы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(chapter).last);
    await tester.pumpAndSettle();
    await _closeSheet(tester);
  }
}

/// Шторка плеера: нажать на чёрточку капсулы.
Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Плеер и настройки'));
  await tester.pumpAndSettle();
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Закрыть').last);
  await tester.pumpAndSettle();
}

/// Сколько главы прочитано, по подписи в шторке: «45 %».
Future<int> _percent(WidgetTester tester) async {
  await _openSheet(tester);
  final label = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .firstWhere((t) => RegExp(r'^\d+ %$').hasMatch(t));
  await _closeSheet(tester);
  return int.parse(label.split(' ').first);
}

Rect _rect(WidgetTester tester, Finder f) => tester.getRect(f);

/// Во сколько раз виджет увеличен на экране (обложка в полёте масштабируется).
double _scaleOf(Element e) {
  final box = e.renderObject! as RenderBox;
  final a = box.localToGlobal(Offset.zero);
  final b = box.localToGlobal(Offset(box.size.width, 0));
  return (b - a).distance / box.size.width;
}

void main() {
  for (final (name, size) in [('телефон', Size(390, 844)), ('окно', Size(1280, 800))]) {
    testWidgets('$name: в книге профиля нет, «Назад» на его месте', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _openChapter(tester, 'Глава 2');

      Finder profile() => find.byTooltip('Профиль  Ctrl+,');
      expect(profile().hitTestable(), findsNothing);
      expect(find.byType(NavIsland).hitTestable(), findsNothing);
      final back = _rect(tester, find.byTooltip('Назад').last);
      // На месте кружка профиля (на телефоне) или левее колонки текста нет ничего.
      expect(back.top, closeTo(_rect(tester, find.byType(ProfileButton)).top, 1));

      // «Назад» из текста — сразу к списку книг, профиль снова виден.
      await tester.tap(find.byTooltip('Назад').last);
      await tester.pumpAndSettle();
      expect(profile().hitTestable(), findsOneWidget);
      expect(find.byType(NavIsland).hitTestable(), findsOneWidget);
    });
  }

  testWidgets(
    'во весь экран «Назад» и заголовок по началу текста, в узком окне — на месте профиля',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _openChapter(tester, 'Глава 2');

      final back = tester.getRect(find.byTooltip('Назад').last);
      final text = tester.getRect(find.textContaining('Абзац 0 главы 2.'));
      expect(back.left, closeTo(text.left, 1));

      tester.view.physicalSize = const Size(700, 900);
      await tester.pumpAndSettle();
      final narrowBack = tester.getRect(find.byTooltip('Назад').last);
      expect(narrowBack.left, ProfileButton.left);
    },
  );

  test('с какой главы открыть книгу', () {
    const none = ReadingProgress.empty;
    expect(BookScreen.startChapter(none, 5), 0);
    final mid = none.withChapter(2, .4);
    expect(BookScreen.startChapter(mid, 5), 2);
    expect(BookScreen.startChapter(none.withChapter(2, 1), 5), 3, reason: 'дочитана — следующая');
    expect(BookScreen.startChapter(none.withChapter(4, 1), 5), 4, reason: 'последняя остаётся');
    expect(BookScreen.startChapter(mid, 5, 1), 1, reason: 'мини-плеер просит свою главу');
    expect(BookScreen.startChapter(mid, 0), 0);
  });

  for (final (name, size) in [('телефон', Size(390, 844)), ('окно', Size(1440, 900))]) {
    testWidgets('$name: шапка главы закреплена сверху, глава рядом с обложкой', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _openChapter(tester, 'Глава 2');

      Rect back() => tester.getRect(find.byTooltip('Назад').last);
      final before = back();
      // Глава и книга — рядом с обложкой правее «Назад», как над словами песни.
      final title = tester.getRect(find.text('Глава 2').last);
      expect(title.left, greaterThan(before.right));
      expect(title.center.dy, closeTo(before.center.dy, 12));

      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(back(), before);
      expect(tester.getRect(find.text('Глава 2').last), title);
    });
  }

  testWidgets('подпись в шапке не вылезает за полосу при крупном шрифте системы', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openChapter(tester, 'Глава 1');
    // Шрифт крупнее вдвое (как «Масштаб 200 %» в Windows): строки шапки не шире полосы.
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();

    final back = tester.getRect(find.byTooltip('Назад').last);
    final header = find.bySemanticsLabel('Плеер: Глава 1');
    final title = tester.getRect(find.descendant(of: header, matching: find.text('Глава 1')));
    final book = tester.getRect(
      find.descendant(of: header, matching: find.text('Тихая ночь')).last,
    );
    expect(title.top, greaterThanOrEqualTo(back.top));
    expect(book.bottom, lessThanOrEqualTo(back.bottom));
  });

  testWidgets('книга снова открывается там, где остановился', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openChapter(tester, 'Глава 2');

    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    final a = await _percent(tester);
    expect(a, isNot(0));

    await tester.tap(find.byTooltip('Назад').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    expect(find.text('Глава 2'), findsOneWidget);
    final b = await _percent(tester);
    expect((a - b).abs(), lessThanOrEqualTo(5));
  });

  for (final (name, size) in [('телефон', Size(390, 844)), ('окно', Size(1440, 900))]) {
    testWidgets('$name: начало и конец главы не прячутся под шапку и плеер', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      addTearDown(tester.view.reset);
      await _openChapter(tester, 'Глава 2');

      // Шапка вместе со стеклянной кромкой и панель плеера.
      final header = tester.getRect(find.byType(FadingGlass).first);
      final player = tester.getRect(find.byType(TextPlayerPanel));
      final first = tester.getRect(find.textContaining('Абзац 0 главы 2.'));
      expect(first.top, greaterThanOrEqualTo(header.bottom));

      // Длина списка уточняется по мере прокрутки: листаем до упора.
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -5000));
        await tester.pumpAndSettle();
      }
      final last = tester.getRect(find.textContaining('Абзац 39 главы 2.'));
      expect(last.bottom, lessThanOrEqualTo(player.top));
    });
  }

  testWidgets('внизу панель плеера, как в Apple Music; в шторке прогресс и главы', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openChapter(tester, 'Глава 2');

    // Остров спрятан; в панели полоса со временем, −15 с, фразы, пауза и +15 с.
    expect(find.byType(NavIsland).hitTestable(), findsNothing);
    final panel = _rect(tester, find.byType(TextPlayerPanel));
    expect(panel.center.dx, closeTo(195, 1));
    final labels = [
      'Назад на 15 секунд',
      'Предыдущая фраза',
      'Слушать  Пробел',
      'Следующая фраза',
      'Вперёд на 15 секунд',
    ];
    final xs = [for (final l in labels) tester.getCenter(find.byTooltip(l)).dx];
    expect(xs, orderedEquals([...xs]..sort()));
    expect(find.text('1,0×'), findsOneWidget);
    // Ряд значков: «Пластинка» и вкладки шторки.
    for (final label in ['Пластинка', 'Голос', 'Музыка', 'Главы', 'Сон']) {
      expect(find.byTooltip(label), findsOneWidget, reason: label);
    }
    // Стекло под шапкой и под панелью: уходящий текст размывается.
    expect(find.byType(FadingGlass), findsNWidgets(2));

    await _openSheet(tester);
    expect(find.text('Глава 2 из 3'), findsOneWidget);
    expect(find.text('0 %'), findsOneWidget);
    await tester.tap(find.text('Главы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Глава 3').last);
    await tester.pumpAndSettle();
    expect(find.text('Глава 3 из 3'), findsOneWidget);
    expect(find.textContaining('главы 3.'), findsWidgets);

    // Потянуть шторку вниз — закрыть.
    await tester.fling(find.byType(PlayerSheet), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerSheet), findsNothing);
  });

  testWidgets('нажатие на полосу в шторке переносит по главе', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openChapter(tester, 'Глава 1');

    await _openSheet(tester);
    final r = _rect(tester, find.byType(ReadingProgressBar));
    await tester.tapAt(Offset(r.left + r.width / 2, r.center.dy));
    await tester.pumpAndSettle();
    await _closeSheet(tester);
    // Длина списка уточняется по мере прокрутки: около середины.
    expect(await _percent(tester), inInclusiveRange(40, 60));
  });

  testWidgets('шторка: скорость, музыка, таймер сна, вид', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openChapter(tester, 'Глава 1');

    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Пауза  Пробел'), findsOneWidget);

    await _openSheet(tester);
    await tester.tap(find.text('Голос'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Системный голос'), findsOneWidget);
    await tester.tap(find.text('1,5×'));
    await tester.pumpAndSettle();
    // Выбранная скорость — в стеклянной таблетке.
    expect(
      find.ancestor(of: find.text('1,5×'), matching: find.byType(HairlineGlass)),
      findsOneWidget,
    );

    await tester.tap(find.text('Музыка'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('Сон'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В конце главы'));
    await tester.pumpAndSettle();
    expect(find.text('Пауза в конце этой главы.'), findsOneWidget);

    // Пауза: крутящаяся пластинка не даёт экрану «успокоиться».
    await _closeSheet(tester);
    await tester.tap(find.byTooltip('Пауза  Пробел'));
    await tester.pumpAndSettle();
    await _openSheet(tester);
    await tester.tap(find.text('Текст').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пластинка'));
    await tester.pumpAndSettle();
    await _closeSheet(tester);
    expect(find.byType(FullPlayer), findsOneWidget);
  });

  for (final (name, size) in [('телефон', Size(390, 844)), ('окно', Size(1280, 800))]) {
    testWidgets('$name: вид «Пластинка» — полноэкранный плеер с обложкой на пластинке', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _openChapter(tester, 'Глава 2');

      await tester.tap(find.byTooltip('Пластинка'));
      await tester.pumpAndSettle();
      expect(find.byType(Turntable), findsOneWidget);
      expect(find.byTooltip('Текст'), findsOneWidget);
      // Под пластинкой глава и книга, полоса со временем, кнопки и громкость.
      expect(find.text('Глава 2'), findsWidgets);
      expect(find.text('Тихая ночь'), findsWidgets);
      expect(find.bySemanticsLabel('Громкость диктора'), findsOneWidget);
      expect(find.byType(FadingGlass), findsNothing);
      // Текста страницей не видно; на широком окне справа от пластинки —
      // предложение с места чтения.
      expect(find.textContaining('Абзац 1 главы 2.'), findsNothing);
      final deck = _rect(tester, find.byType(Turntable));
      // Последнее «Тихая ночь» — подпись под пластинкой (первое — на наклейке).
      Finder inPlayer(Finder f) => find.descendant(of: find.byType(FullPlayer), matching: f);
      final titles = _rect(tester, inPlayer(find.text('Тихая ночь')).last);
      if (size.width >= FullPlayer.wideFrom) {
        final line = _rect(tester, inPlayer(find.textContaining('Абзац 0 главы 2.')).last);
        expect(line.left, greaterThan(deck.right));
        expect(titles.left, greaterThan(deck.right));
      } else {
        expect(titles.top, greaterThan(deck.bottom));
      }

      // Нажатие на пластинку — «Слушать».
      await tester.tap(find.byType(Turntable));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byTooltip('Пауза  Пробел'), findsOneWidget);
      await tester.tap(find.byTooltip('Пауза  Пробел'));
      await tester.pumpAndSettle();

      // Книга запоминает вид.
      await tester.tap(find.byTooltip('Назад').last);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Тихая ночь'));
      await tester.pumpAndSettle();
      expect(find.byType(Turntable), findsOneWidget);
      await tester.tap(find.byTooltip('Текст'));
      await tester.pumpAndSettle();
      expect(find.byType(Turntable), findsNothing);
      expect(find.textContaining('Абзац 1 главы 2.'), findsOneWidget);
    });
  }

  test('обложка при открытии — 85 % экрана по центру, не шире экрана', () {
    final tall = bigCoverRect(const Size(1440, 900));
    expect(tall.height, closeTo(900 * .85, 1e-6));
    expect(tall.center, const Offset(720, 450));
    final phone = bigCoverRect(const Size(390, 844));
    expect(phone.width, closeTo(390 * .85, 1e-6));
    expect(phone.height / phone.width, closeTo(1.5, 1e-6));
  });

  testWidgets(
    'книга открывается с перелётом обложки сразу в текст, библиотека под ним не ловит нажатия',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = MemoryBookStore();
      await store.save(parsePlainText('Глава 1\n\nРаз.', title: 'Тихая ночь').toBook('b1'));
      await tester.pumpWidget(LumenApp(store: store));
      await tester.tap(find.bySemanticsLabel(AppTab.library.label));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Тихая ночь'));
      await tester.pump();
      // Пока обложка летит, текст не виден.
      expect(find.textContaining('Раз.').hitTestable(), findsNothing);
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // Посреди перехода обложка большая и по центру.
      final widths = [
        for (final e in find.byType(BookCover).evaluate())
          (e.renderObject! as RenderBox).size.width * _scaleOf(e),
      ];
      expect(widths.reduce((a, b) => a > b ? a : b), greaterThan(250));
      await tester.pumpAndSettle();
      expect(find.textContaining('Раз.'), findsOneWidget);
      expect(find.bySemanticsLabel('Тихая ночь'), findsNothing);
    },
  );

  test('подписи скорости как в макете', () {
    expect(NarrationView.speedLabel(1), '1,0×');
    expect(NarrationView.speedLabel(0.75), '0,75×');
    expect(NarrationView.speedLabel(1.5), '1,5×');
  });
}
