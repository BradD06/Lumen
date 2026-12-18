import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

void main() {
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  testWidgets('первое открытие: книга готовится, слушать нельзя; готово — можно', (tester) async {
    var sent = 0;
    var state = 'voicing';
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((request) async {
        if (request.url.path != '/v1/books/b1/cast') return json({'error': 'нет'}, 404);
        if (request.method == 'POST') {
          sent++;
          return json({'book': 'b1', 'state': 'reading', 'progress': 0.1}, 202);
        }
        if (sent == 0) return json({'error': 'не знакомы'}, 404);
        return json({
          'book': 'b1',
          'state': state,
          'progress': state == 'ready' ? 1 : 0.5,
          'step': 'Диктор учится играть: Крас (2 из 8)',
        });
      }),
    );
    final n = NarrationController(player: _NoPlayer(), speech: _NoSpeech());
    n.debugUseServer(server, voice: 'h');
    const book = Book(
      id: 'b1',
      title: 'Душа Демона',
      chapters: [Chapter(title: 'Глава 1', text: '— Храм? — спросил Крас.')],
    );

    await n.prepareBook(book);
    await tester.pump();
    expect(sent, 1, reason: 'незнакомая книга уходит на сервер один раз');
    expect(n.preparing('b1'), isTrue);
    expect(n.castOf('b1')!.progress, .1);

    await tester.pump(const Duration(seconds: 21));
    expect(n.preparing('b1'), isTrue);
    expect(n.castOf('b1')!.step, contains('Крас'));

    // Книгу открыли в плеере, пока готовится: голос не начинает.
    n.open(book, 0);
    n.play();
    expect(n.state.playing, isFalse);

    state = 'ready';
    await tester.pump(const Duration(seconds: 21));
    expect(n.preparing('b1'), isFalse);
    expect(sent, 1);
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
