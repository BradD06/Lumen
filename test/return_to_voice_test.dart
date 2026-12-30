import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/chapter_content.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/reader/full_player.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import 'open_books.dart';

/// Кнопка «К месту, где читает голос» (Брэд, 30.12.2026): пролистал — и место потерялось.
void main() {
  late _WordSpeech speech;
  late NarrationController c;

  /// Глава как в настоящей книге: сначала короткие реплики, потом длинные абзацы.
  Future<void> open(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    const long =
        'Ночной эльф не без труда пробирался через поле в ту сторону, где видел спутника. ';
    final text = [
      'Глава 1',
      for (var p = 0; p < 120; p++) 'Реплика $p.',
      for (var p = 0; p < 40; p++) 'Абзац $p, ${long * 12}',
      'Глава 2',
      for (var p = 0; p < 30; p++) 'Другая глава $p. $long',
    ].join('\n\n');
    await store.save(parsePlainText(text, title: 'Тихая ночь').toBook('b1'));
    speech = _WordSpeech();
    c = NarrationController(player: _NoPlayer(), speech: speech);
    await tester.pumpWidget(LumenApp(store: store, narration: c));
    await openBooks(tester);
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Слушать').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Видна ли на экране, между шапкой и плеером, строка под голосом.
  bool voiceShown(WidgetTester tester) {
    for (final e in find.byType(NarrationMarks).evaluate()) {
      final m = e.widget as NarrationMarks;
      if (m.sentence == null && m.word == null) continue;
      final box = e.renderObject! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.bottom > 110 && rect.top < 560) return true;
    }
    return false;
  }

  Future<void> say(WidgetTester tester, int words) async {
    for (var i = 0; i < words; i++) {
      speech.word(i);
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }
  }

  testWidgets('текст сам догоняет голос, даже когда его абзац далеко', (tester) async {
    await open(tester);
    c.jumpTo(c.text!.text.indexOf('Абзац 3,'));
    await tester.pump(const Duration(milliseconds: 100));
    // Раньше экран прыгал мимо и ждал следующих слов.
    await say(tester, 2);
    expect(voiceShown(tester), isTrue);
    c.pause();
    await tester.pumpAndSettle();
  });

  final button = find.byTooltip(ReturnToVoiceButton.label);

  testWidgets('пролистал — над плеером кнопка, она возвращает к голосу', (tester) async {
    await open(tester);
    expect(button, findsNothing, reason: 'голос на экране — кнопки нет');
    for (var i = 0; i < 12; i++) {
      await tester.fling(find.byType(ListView).last, const Offset(0, -400), 6000);
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(voiceShown(tester), isFalse);
    expect(button.hitTestable(), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    final player = tester.getRect(find.byType(TextPlayerPanel));
    expect(tester.getRect(button).bottom, lessThan(player.top));

    await tester.tap(button);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(voiceShown(tester), isTrue);
    expect(button, findsNothing);
    expect(c.state.playing, isTrue);
    c.pause();
    await tester.pumpAndSettle();
  });

  testWidgets('на паузе кнопка тоже возвращает, и чтение идёт с прежнего места', (tester) async {
    await open(tester);
    c.jumpTo(c.text!.text.indexOf('Абзац 20,'));
    await tester.pump(const Duration(milliseconds: 100));
    await say(tester, 5);
    expect(voiceShown(tester), isTrue);
    c.pause();
    await tester.pumpAndSettle();
    final at = c.state.sentence!.start;
    for (var i = 0; i < 12; i++) {
      await tester.fling(find.byType(ListView).last, const Offset(0, 400), 6000);
      await tester.pumpAndSettle();
    }
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(voiceShown(tester), isTrue);
    expect(button, findsNothing);
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(c.state.offset, at);
    c.pause();
    await tester.pumpAndSettle();
  });

  testWidgets('в две колонки кнопка открывает разворот под голосом', (tester) async {
    await open(tester, size: const Size(1280, 800));
    expect(button, findsNothing);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Следующий разворот  →'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('7–8 из'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.textContaining('1–2 из'), findsOneWidget);
    expect(button, findsNothing);
    c.pause();
    await tester.pumpAndSettle();
  });
}

final class _NoPlayer implements PhrasePlayer {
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

/// Голос, который говорит слово, когда скажет тест.
final class _WordSpeech implements SystemSpeech {
  Completer<bool>? _done;
  void Function(int start, int end)? _onWord;

  void word(int i) => _onWord?.call(i * 2, i * 2 + 2);

  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) {
    _onWord = onWord;
    onWord?.call(0, 3);
    return (_done = Completer<bool>()).future;
  }

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
}
