import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen/reader/full_player.dart';
import 'package:lumen/reading/reader_look.dart';
import 'package:lumen/reading/spread.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

const _laptop = Size(1440, 900);

/// Две колонки под голосом на широком окне (Брэд, 27.12.2026).
void main() {
  late _Speech speech;
  late NarrationController n;
  late MemoryBookStore store;

  Future<void> open(WidgetTester tester, {Size size = _laptop}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final text = [
      for (var c = 1; c <= 3; c++) ...[
        'Глава $c',
        for (var p = 0; p < 90; p++) 'Абзац $p главы $c. Ночь была тиха, и город спал.',
      ],
    ].join('\n\n');
    store = MemoryBookStore();
    await store.save(parsePlainText(text, title: 'Тихая ночь').toBook('b1'));
    speech = _Speech();
    n = NarrationController(player: _NoPlayer(), speech: speech, prefs: MemoryPrefs());
    await tester.pumpWidget(LumenApp(store: store, narration: n));
    await openBooks(tester);
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Слушать').last);
    await tester.pumpAndSettle();
  }

  SpreadPages spread(WidgetTester tester) =>
      tester.widget<SpreadView>(find.byType(SpreadView)).spread;

  /// Какие абзацы подсвечены голосом.
  List<VoiceLinesPainter> marked(WidgetTester tester) => [
    for (final p in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
      if (p.painter case final VoiceLinesPainter v when v.marks != null) v,
  ];

  testWidgets('на ноутбуке текст в две колонки почти во всё окно, плеер в одну строку', (
    tester,
  ) async {
    await open(tester);
    final g = tester.widget<SpreadView>(find.byType(SpreadView)).geometry;
    expect(g.width, greaterThan(_laptop.width * .85));
    final lines = [
      for (final e in find.byType(CustomPaint).evaluate())
        if ((e.widget as CustomPaint).painter is VoiceLinesPainter)
          tester.getRect(find.byWidget(e.widget)),
    ];
    // Строки есть и слева, и справа от середины, и ни одна не под плеером.
    expect(lines.where((r) => r.right < 720), isNotEmpty);
    expect(lines.where((r) => r.left > 720), isNotEmpty);
    final player = tester.getRect(find.byType(TextPlayerPanel));
    expect(player.height, TextPlayerPanel.wideHeight);
    expect(lines.every((r) => r.bottom <= player.top), isTrue);
    expect(find.text(spread(tester).pagesText), findsOneWidget);
  });

  testWidgets('стрелки, колесо и поля у краёв листают; за концом — следующая глава', (
    tester,
  ) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(spread(tester).spread, 1);
    await tester.tap(find.byTooltip('Предыдущий разворот  ←'));
    await tester.pumpAndSettle();
    expect(spread(tester).spread, 0);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(700, 400));
    await tester.sendEventToBinding(
      mouse.scroll(const Offset(0, 100), timeStamp: const Duration(seconds: 5)),
    );
    await tester.pumpAndSettle();
    expect(spread(tester).spread, 1);

    final count = spread(tester).spreads;
    for (var i = 1; i < count; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(find.text('Глава 2'), findsOneWidget);
    expect(spread(tester).spread, 0);
    // Назад — конец предыдущей главы.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Глава 1'), findsOneWidget);
    expect(spread(tester).isLast, isTrue);
  });

  testWidgets('голос подсвечивает слово и сам перелистывает разворот', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(marked(tester), isNotEmpty);
    expect(marked(tester).first.marks!.word, isNotNull);
    var guard = 0;
    while (spread(tester).spread == 0 && guard++ < 400) {
      await speech.next(tester);
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(spread(tester).spread, 1);
    expect(marked(tester), isNotEmpty, reason: 'звучащее видно на новом развороте');

    // Место в книге — там, где голос, и книга открывается на нём же.
    final at = n.state.offset;
    await tester.tap(find.byTooltip('Пауза  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Назад').last);
    await tester.pumpAndSettle();
    final place = (await store.progress('b1')).places[0];
    expect((offsetOfPlace(n.book!.chapters.first, place) - at).abs(), lessThan(3));
  });

  testWidgets('на паузе ушёл на другой разворот — «Слушать» читает с него', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('Пауза  Пробел'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final from = spread(tester).offset;
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(n.state.offset, greaterThanOrEqualTo(from));
    expect(spread(tester).spread, 1);
    n.pause();
    await tester.pumpAndSettle();
  });

  testWidgets('нажатие на текст — голос читает отсюда', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    final right = find
        .byWidgetPredicate((w) => w is CustomPaint && w.painter is VoiceLinesPainter)
        .last;
    final block = (tester.widget<CustomPaint>(right).painter! as VoiceLinesPainter).block;
    await tester.tapAt(tester.getRect(right).centerLeft + const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 100));
    final range = n.book!.chapters.first.paragraphs[block.paragraph];
    expect(n.state.offset, inInclusiveRange(range.start, range.end));
    n.pause();
    await tester.pumpAndSettle();
  });

  testWidgets('окно стало узким и снова широким — то же место; можно вернуть одну колонку', (
    tester,
  ) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final offset = spread(tester).offset;
    tester.view.physicalSize = const Size(700, 900);
    await tester.pumpAndSettle();
    expect(find.byType(SpreadView), findsNothing);
    tester.view.physicalSize = _laptop;
    await tester.pumpAndSettle();
    expect(spread(tester).shows(offset), isTrue);

    await tester.tap(find.text('Текст'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поля'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Одна колонка'));
    await tester.pumpAndSettle();
    expect(find.byType(SpreadView), findsNothing);
    expect(ReaderLook.of(n.prefs).twoColumns, isFalse);
  });

  test('две колонки — только на широком окне', () {
    final look = ReaderLook(MemoryPrefs());
    expect(look.spreadFor(const Size(390, 844), 600), isNull);
    expect(look.spreadFor(const Size(844, 390), 200), isNull);
    expect(look.spreadFor(const Size(1024, 1366), 900), isNull);
    for (final size in const [Size(1280, 720), Size(1440, 900), Size(1920, 1080)]) {
      final usual = look.spreadFor(size, 500)!;
      look.width = 0;
      expect(look.spreadFor(size, 500)!.width, lessThan(usual.width));
      look.width = 1;
      expect(look.spreadFor(size, 500)!.width, greaterThan(usual.width));
      look.width = .5;
    }
  });
}

/// Голос, который договаривает фразу, когда скажет тест.
final class _Speech implements SystemSpeech, VoiceVolume {
  Completer<bool>? _done;

  Future<void> next(WidgetTester tester) async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) {
    onWord?.call(0, 5);
    return (_done = Completer<bool>()).future;
  }

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
}

final class _NoPlayer implements PhrasePlayer, VoiceVolume {
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async =>
      false;
  @override
  Duration get position => Duration.zero;
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}
