import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

void main() {
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  const book = Book(
    id: 'b1',
    title: 'Душа Демона',
    chapters: [Chapter(title: 'Глава 1', text: '— Храм? — спросил Крас.')],
  );

  /// Сервер, который ещё не знает книгу; [state] — что он скажет, когда её получит.
  ({VoiceServer server, List<String> asked, void Function(String) state}) fake({int? fail}) {
    final asked = <String>[];
    var state = 'voicing';
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((request) async {
        asked.add(request.method);
        if (fail != null) return json({'error': 'нет'}, fail);
        if (request.method == 'GET' && !asked.contains('POST') && state == 'voicing') {
          return json({'error': 'не знакомы'}, 404);
        }
        return json({
          'book': 'b1',
          'state': state,
          'progress': state == 'ready' ? 1 : 0.5,
          'step': 'Диктор учится играть: Крас (2 из 8)',
          'version': state == 'ready' ? 'v1' : '',
        });
      }),
    );
    return (server: server, asked: asked, state: (value) => state = value);
  }

  NarrationController controller(VoiceServer server, [Prefs? prefs, bool heroVoices = true]) =>
      NarrationController(
        player: _NoPlayer(),
        speech: _LongSpeech(),
        prefs: prefs,
        heroVoices: heroVoices,
      )..debugUseServer(server, voice: 'h');

  testWidgets('один голос на книгу: голос не ждёт, текст уходит на сервер один раз', (
    tester,
  ) async {
    final prefs = MemoryPrefs();
    final f = fake();
    final n = controller(f.server, prefs, false)
      ..open(book, 0)
      ..play();
    expect(n.preparing('b1'), isFalse);
    expect(n.state.playing, isTrue);
    await tester.pump(const Duration(minutes: 5));
    expect(f.asked, ['GET', 'POST'], reason: 'текст нужен для ударений в именах');
    expect(n.castOf('b1'), isNull, reason: 'строки «Герои» и полосы подготовки нет');
    expect(n.state.playing, isTrue);
    n
      ..pause()
      ..play();
    await tester.pump(const Duration(minutes: 5));
    expect(f.asked, hasLength(2));
    n.dispose();
  });

  testWidgets('герои готовятся только после «Слушать», готово — голос начинает сам', (
    tester,
  ) async {
    final f = fake();
    final n = controller(f.server);
    n.open(book, 0);
    await tester.pump(const Duration(seconds: 30));
    expect(f.asked, isEmpty, reason: 'открыли книгу — сервер не трогаем');

    n.play();
    expect(n.preparing('b1'), isTrue);
    await tester.pump();
    expect(f.asked, ['GET', 'POST']);
    expect(n.castOf('b1')!.step, contains('Крас'));
    expect(n.state.playing, isFalse);

    f.state('ready');
    await tester.pump(const Duration(seconds: 21));
    expect(n.preparing('b1'), isFalse);
    expect(n.state.playing, isTrue);
    expect(f.asked.where((m) => m == 'POST'), hasLength(1));
    n.dispose();
  });

  testWidgets('«Слушать» в окне книги готовит её, но сам голос не начинает', (tester) async {
    final f = fake();
    final n = controller(f.server);
    await n.prepareBook(book);
    await tester.pump();
    expect(n.preparing('b1'), isTrue);
    f.state('ready');
    await tester.pump(const Duration(seconds: 21));
    expect(n.preparing('b1'), isFalse);
    expect(n.state.playing, isFalse);
    n.dispose();
  });

  testWidgets('украинскую книгу героями не готовят: её читает другой голос', (tester) async {
    final f = fake();
    final n = controller(f.server);
    final ukrainian = Book(
      id: 'uk1',
      title: 'Тіні забутих предків',
      chapters: [
        Chapter(title: '1', text: 'Іван був дев’ятнадцятою дитиною в гуцульській родині. ' * 5),
      ],
    );
    await n.prepareBook(ukrainian);
    await tester.pump();
    expect(n.preparing('uk1'), isFalse);
    expect(f.asked, isEmpty);
    n.dispose();
  });

  testWidgets('пауза, пока книга готовится: голос сам не начнёт', (tester) async {
    final f = fake();
    final n = controller(f.server)
      ..open(book, 0)
      ..play();
    await tester.pump();
    n.pause();
    f.state('ready');
    await tester.pump(const Duration(seconds: 21));
    expect(n.preparing('b1'), isFalse);
    expect(n.state.playing, isFalse);
    n.dispose();
  });

  testWidgets('не вышло — второй раз сама не готовится, голос начинает сразу', (tester) async {
    final prefs = MemoryPrefs();
    final f = fake();
    final first = controller(f.server, prefs)
      ..open(book, 0)
      ..play();
    await tester.pump();
    f.state('failed');
    await tester.pump(const Duration(seconds: 21));
    expect(first.state.playing, isTrue);
    first.dispose();

    final again = fake()..state('failed');
    final n = controller(again.server, prefs)
      ..open(book, 0)
      ..play();
    expect(n.state.playing, isTrue, reason: 'ответа сервера не ждём');
    await tester.pump(const Duration(minutes: 5));
    expect(again.asked, ['GET'], reason: 'спросили один раз, заново не готовим');

    n.retryCast();
    await tester.pump();
    expect(again.asked, ['GET', 'GET', 'POST']);
    n.dispose();
  });

  testWidgets('сервер спит: вопросы о героях прекращаются, голос ждёт сервер сам', (tester) async {
    final f = fake(fail: 503);
    final n = controller(f.server)
      ..open(book, 0)
      ..play();
    await tester.pump();
    expect(n.preparing('b1'), isFalse);
    expect(n.state.playing, isTrue);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(minutes: 2));
    }
    expect(f.asked, hasLength(CastWatch.maxErrors));
    n.dispose();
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

/// Читает, пока не остановят.
final class _LongSpeech implements SystemSpeech {
  var _speaking = Completer<bool>();

  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) => _speaking.future;
  @override
  Future<void> stop() async {
    if (!_speaking.isCompleted) _speaking.complete(false);
    _speaking = Completer<bool>();
  }
}
