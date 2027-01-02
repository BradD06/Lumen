import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/reader/voice_problem.dart';
import 'package:lumen/screens/server_card.dart';
import 'package:lumen/shell/mini_player.dart';
import 'package:lumen/shell/island.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// Голос молчит — приложение целиком говорит почему (Брэд, 02.01.2027).
void main() {
  /// Книга открыта и ждёт голос, а сервер на озвучку отвечает [answer].
  Future<NarrationController> listen(
    WidgetTester tester, {
    required Map<String, Object> answer,
    int status = 503,
    String key = 'lu_1',
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    await store.save(
      parsePlainText(
        'Глава 1\n\n${'Был тёплый вечер, и море молчало.\n\n' * 30}',
        title: 'Тихая ночь',
      ).toBook('b1'),
    );
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=$key')!,
      client: MockClient(
        (r) async => r.url.path == '/v1/speak'
            ? http.Response.bytes(utf8.encode(jsonEncode(answer)), status)
            : http.Response('{}', 404),
      ),
    );
    final folder = Directory.systemTemp.createTempSync('lumen-problem');
    addTearDown(() => folder.deleteSync(recursive: true));
    final n = NarrationController(player: _NoPlayer(), speech: _NoSpeech())
      ..debugUseServer(server, voice: 'h', cache: PhraseCache(folder));
    await tester.pumpWidget(LumenApp(store: store, narration: n));
    await openBooks(tester);
    await tester.tap(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Слушать').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Слушать  Пробел'));
    for (var i = 0; i < 20 && n.problem == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 300));
    return n;
  }

  /// Повторы и опросы сервера доходят до конца, чтобы не мешать следующему тесту.
  Future<void> finish(WidgetTester tester, NarrationController n) async {
    await tester.pumpWidget(const SizedBox());
    n.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Назад').last);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder inside(Type place, Finder what) => find.descendant(of: find.byType(place), matching: what);

  /// Текст в [place] виден весь: не обрезан ни строкой, ни краем экрана.
  void fits(WidgetTester tester, String start, {Type place = VoiceProblemCard}) {
    final text = inside(place, find.textContaining(start));
    expect(text, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    final screen = Offset.zero & tester.view.physicalSize;
    expect(screen.contains(tester.getTopLeft(text)), isTrue);
    expect(screen.contains(tester.getBottomRight(text)), isTrue);
  }

  const stopped = {'error': 'Голос Lumen временно недоступен', 'code': 'paused', 'stopped': true};

  for (final size in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('озвучку остановили: причина целиком (${size.width.toInt()} px)', (tester) async {
      final n = await listen(tester, answer: stopped, size: size);
      expect(inside(VoiceProblemCard, find.text('Озвучка остановлена')), findsOneWidget);
      fits(tester, 'Озвучку остановили на сервере Lumen.');

      await leave(tester);
      expect(inside(MiniPlayer, find.text('Озвучка остановлена')), findsOneWidget);
      fits(tester, 'Озвучку остановили на сервере Lumen.', place: MiniPlayer);
      expect(
        tester.getRect(find.byType(MiniPlayer)).bottom,
        lessThan(tester.getRect(find.byType(NavIsland)).top),
      );

      n.pause();
      await tester.pumpAndSettle();
      expect(find.byType(VoiceProblemText), findsNothing);
      await finish(tester, n);
    });
  }

  testWidgets('у своего сервера сказано, где включить, и «Подключён» не обманывает', (
    tester,
  ) async {
    final n = await listen(tester, answer: stopped, key: 'k');
    fits(tester, 'Озвучку остановили в панели сервера.');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ServerCard(narration: n)),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Подключён'), findsNothing);
    expect(find.text('Озвучка остановлена'), findsNWidgets(2));
    await finish(tester, n);
  });

  testWidgets('кончились деньги на видеокарту: слушателю — без денег', (tester) async {
    final n = await listen(tester, answer: const {'error': '', 'code': 'paused'});
    expect(inside(VoiceProblemCard, find.text('Озвучка недоступна')), findsOneWidget);
    fits(tester, 'Сервер голоса не смог включиться.');
    expect(find.textContaining('деньги'), findsNothing);
    await finish(tester, n);
  });

  testWidgets('часы кончились: чтение встало, и причина осталась на экране', (tester) async {
    final n = await listen(tester, status: 402, answer: const {'error': '', 'code': 'limit'});
    expect(n.state.playing, isFalse);
    fits(tester, 'Часы озвучки на этот месяц закончились.');
    await finish(tester, n);
  });
}

final class _NoPlayer implements PhrasePlayer {
  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async =>
      true;
  @override
  Duration get position => Duration.zero;
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}

final class _NoSpeech implements SystemSpeech {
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
