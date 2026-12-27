import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen/library/chapter_content.dart';
import 'package:lumen/shell/island.dart' show NavIsland;
import 'package:lumen/shell/mini_player.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import 'open_books.dart';

Future<MemoryBookStore> _openChapter(WidgetTester tester, {NarrationController? narration}) async {
  final store = MemoryBookStore();
  final text = [
    for (var c = 1; c <= 2; c++) ...[
      'Глава $c',
      for (var p = 0; p < 30; p++) 'Абзац $p главы $c. Ночь была тиха, и город спал.',
    ],
  ].join('\n\n');
  await store.save(parsePlainText(text, title: 'Тихая ночь').toBook('b1'));
  await tester.pumpWidget(LumenApp(store: store, narration: narration));
  await openBooks(tester);
  // Книга сразу открывается текстом первой главы.
  await tester.tap(find.bySemanticsLabel('Тихая ночь'));
  await tester.pumpAndSettle();
  // Книга вылетает с кнопками (как на полке); «Слушать» — текст под голосом.
  await tester.tap(find.text('Слушать').last);
  await tester.pumpAndSettle();
  return store;
}

/// Есть ли в тексте подсветка голоса.
bool _highlighted(WidgetTester tester) => tester
    .widgetList<NarrationMarks>(find.byType(NarrationMarks))
    .any((m) => m.word != null || m.sentence != null);

void main() {
  testWidgets('«Слушать» подсвечивает предложение, после выхода из книги — мини-плеер', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openChapter(tester);
    expect(_highlighted(tester), isFalse);

    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_highlighted(tester), isTrue);
    // Кнопки перемотки работают, когда глава играет.
    await tester.tap(find.byTooltip('Вперёд на 15 секунд'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Пауза  Пробел'), findsOneWidget);

    // Выходим к списку книг: книга играет дальше, над островом мини-плеер.
    await tester.tap(find.byTooltip('Назад').last);
    await tester.pumpAndSettle();
    expect(find.byType(MiniPlayer).hitTestable(), findsOneWidget);
    expect(find.byTooltip('Пауза'), findsOneWidget);
    await tester.tap(find.byTooltip('Пауза'));
    await tester.pump();
    expect(find.byTooltip('Слушать'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pump();
    expect(find.text('Абзац 0 главы 1. Ночь была тиха, и город спал.'), findsNothing);
    expect(find.byTooltip('Слушать'), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('Мини-плеер стоит над островом (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _openChapter(tester);
      await tester.tap(find.byTooltip('Слушать  Пробел'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('Назад').last);
      await tester.pumpAndSettle();
      final player = tester.getRect(find.byType(MiniPlayer));
      final island = tester.getRect(find.byType(NavIsland));
      expect(player.bottom, lessThan(island.top), reason: 'плеер над островом, а не рядом');
      expect(player.center.dx, closeTo(island.center.dx, 1));
      // На широком окне есть «предыдущая фраза».
      expect(find.byTooltip('Предыдущая фраза'), size.width >= 960 ? findsOneWidget : findsNothing);
      await tester.tap(find.byTooltip('Пауза'));
      await tester.pump();
      await tester.tap(find.byTooltip('Закрыть'));
      await tester.pump();
    });
  }

  testWidgets('сервер голоса в настройках: не ссылка — понятная ошибка', (tester) async {
    await tester.pumpWidget(const LumenApp());
    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    expect(find.text('Сервер голоса'), findsOneWidget);
    expect(find.text('Не подключён'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'просто текст');
    await tester.ensureVisible(find.text('Подключить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подключить'));
    await tester.pumpAndSettle();
    expect(find.text('Нет адреса сервера'), findsOneWidget);
    expect(find.text('Системный голос'), findsWidgets);
  });

  test('место экрана текста и место голоса переводятся друг в друга', () {
    final chapter = Chapter.fromParagraphs(
      title: 'Глава',
      paragraphs: ['Первый абзац текста.', 'Второй абзац, подлиннее первого.', 'Третий.'],
      images: [const ChapterImage(position: 1, name: 'a.png')],
    );
    // Пункты экрана: абзац 0, картинка, абзац 1, абзац 2.
    final second = chapter.paragraphs[1];
    final offset = second.start + 7;
    final place = placeOfOffset(chapter, offset)!;
    expect(place.item, 2);
    expect(offsetOfPlace(chapter, place), offset);
    // Место на картинке — голос начинает со следующего абзаца.
    expect(offsetOfPlace(chapter, const ChapterPlace(item: 1, within: .5)), second.start);
    expect(offsetOfPlace(chapter, null), 0);
  });

  testWidgets('озвучка с музыкой и тишиной собирается (на iPhone падала при запуске)', (
    tester,
  ) async {
    final controller = NarrationController(
      player: _NoPlayer(),
      speech: _NoSpeech(),
      music: LoopPlayer(),
      silence: LoopPlayer(),
      keepAwake: true,
    );
    expect(controller.startupError, isNull);
    controller.setSpeed(1.5);
    controller.setMusicVolume(0.4);
    expect(controller.speed, 1.5);
    controller.dispose();
  });

  testWidgets('таймер сна: дочитывает фразу, стихает, пауза; «Слушать» — с места затухания', (
    tester,
  ) async {
    final speech = _HeldSpeech();
    final c = _sleepy(speech);
    c.setVoiceVolume(0.8);
    c.play();
    await tester.pump(const Duration(milliseconds: 100));
    c.startSleep(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    // Время вышло посреди фразы: она звучит как звучала.
    expect(c.fallingAsleep, isTrue);
    expect(c.state.playing, isTrue);
    await tester.pump(const Duration(seconds: 20));
    expect(speech.volume, 0.8);
    expect(speech.said, 1);

    await speech.next(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(speech.volume, inExclusiveRange(0.1, 0.4));
    expect(c.state.playing, isTrue);
    await speech.next(tester);
    await tester.pump(const Duration(seconds: 7));
    // Системный голос встаёт на границе фразы.
    expect(c.state.playing, isTrue);
    await speech.next(tester);
    expect(c.state.playing, isFalse);
    expect(c.fallingAsleep, isFalse);
    expect(speech.said, 3);
    expect(speech.volume, 0.8, reason: 'громкость вернулась для следующего раза');
    expect(c.state.offset, c.text!.sentences[1].start);
    expect(c.chapterIndex, 0);
    c.dispose();
  });

  testWidgets('таймер сна: перемотка и «Слушать» возвращают громкость', (tester) async {
    final speech = _HeldSpeech();
    final c = _sleepy(speech);
    c.play();
    await tester.pump(const Duration(milliseconds: 100));
    c.startSleep(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    await speech.next(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(speech.volume, lessThan(0.5));
    c.nextPhrase();
    await tester.pump(const Duration(milliseconds: 100));
    expect(speech.volume, 1);
    expect(c.fallingAsleep, isTrue);
    await speech.next(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(speech.volume, lessThan(0.5));
    c.pause();
    c.play();
    await tester.pump(const Duration(seconds: 30));
    expect(speech.volume, 1);
    expect(c.fallingAsleep, isFalse);
    expect(c.state.playing, isTrue);
    c.dispose();
  });

  testWidgets('таймер сна: глава кончилась раньше — следующая сама не начинается', (tester) async {
    for (final faded in [false, true]) {
      final speech = _HeldSpeech();
      final c = _sleepy(speech);
      c.play();
      await tester.pump(const Duration(milliseconds: 100));
      // Предпоследняя или последняя фраза главы.
      final sentences = c.text!.sentences;
      final last = sentences.last.start;
      c.jumpTo(faded ? sentences[sentences.length - 2].start : last);
      await tester.pump(const Duration(milliseconds: 100));
      c.startSleep(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));
      await speech.next(tester);
      if (faded) {
        await tester.pump(const Duration(seconds: 3));
        await speech.next(tester);
      }
      expect(c.state.playing, isFalse, reason: 'стихал: $faded');
      expect(c.fallingAsleep, isFalse);
      // Конец главы звучал тихо — его дослушают; иначе ждёт следующая глава.
      expect(c.chapterIndex, faded ? 0 : 1);
      expect(c.state.offset, faded ? last : 0);
      await tester.pump(const Duration(seconds: 30));
      expect(c.state.playing, isFalse);
      c.dispose();
    }
  });

  // Брэд, 27.12.2026: глава дочитана, а на экране оставалась старая.
  for (final stops in [false, true]) {
    testWidgets('глава дочитана — экран переходит к следующей (таймер сна: $stops)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final speech = _HeldSpeech();
      final c = NarrationController(player: _NoPlayer(), speech: speech);
      final store = await _openChapter(tester, narration: c);
      await tester.tap(find.byTooltip('Слушать  Пробел'));
      await tester.pump(const Duration(milliseconds: 100));
      c.jumpTo(c.text!.sentences.last.start);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('главы 1.'), findsWidgets);
      if (stops) c.sleepAtChapterEnd();

      await speech.next(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(c.chapterIndex, 1);
      expect(c.state.playing, !stops);
      expect(find.textContaining('главы 1.'), findsNothing);
      expect(find.textContaining('Абзац 0 главы 2.'), findsOneWidget);
      final progress = await store.progress('b1');
      expect(progress.current, 1);
      expect(progress.finished(0), isTrue);
      // Голос и экран на одной главе: кнопка управляет им, а не открывает старую главу.
      expect(_highlighted(tester), isTrue);
      expect(find.byTooltip(stops ? 'Слушать  Пробел' : 'Пауза  Пробел'), findsOneWidget);
      c.pause();
      await tester.pumpAndSettle();
    });
  }

  test('громкость диктора отдельно от музыки и запоминается', () {
    final prefs = MemoryPrefs();
    final player = _NoPlayer();
    final speech = _NoSpeech();
    final controller = NarrationController(player: player, speech: speech, prefs: prefs);
    expect(controller.voiceVolume, 1);
    expect(player.volume, 1);
    controller.setVoiceVolume(0.6);
    controller.setMusicVolume(0.2);
    expect(player.volume, 0.6);
    expect(speech.volume, 0.6);
    expect(controller.mix.musicVolume, 0.2);
    controller.dispose();

    final again = NarrationController(player: _NoPlayer(), speech: _NoSpeech(), prefs: prefs);
    expect(again.voiceVolume, 0.6);
    again.dispose();
  });
}

final class _NoPlayer implements PhrasePlayer, VoiceVolume {
  double volume = -1;
  @override
  Future<void> setVolume(double volume) async => this.volume = volume;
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

final class _NoSpeech implements SystemSpeech, VoiceVolume {
  double volume = -1;
  @override
  Future<void> setVolume(double volume) async => this.volume = volume;
  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) async => false;
  @override
  Future<void> stop() async {}
}

/// Книга из двух коротких глав.
NarrationController _sleepy(_HeldSpeech speech) {
  final book = parsePlainText(
    [
      for (var c = 1; c <= 2; c++) ...[
        'Глава $c',
        for (var p = 0; p < 6; p++) 'Фраза номер $p главы $c звучит спокойно.',
      ],
    ].join('\n\n'),
    title: 'Сон',
  ).toBook('sleep');
  return NarrationController(player: _NoPlayer(), speech: speech)..open(book, 0);
}

/// Голос, который договаривает фразу, когда скажет тест.
final class _HeldSpeech implements SystemSpeech, VoiceVolume {
  double volume = -1;
  var said = 0;
  Completer<bool>? _done;

  Future<void> next(WidgetTester tester) async {
    _done!.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;
  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) {
    said++;
    onWord?.call(0, 3);
    return (_done = Completer<bool>()).future;
  }

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
}
