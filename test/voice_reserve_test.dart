import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

/// Запас озвучки в приложении: через главы, только после «Слушать», а потом — без сервера.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('lumen_reserve'));
  tearDown(() => dir.delete(recursive: true));

  // Глава — около четырёх минут речи: в запас на 20 минут входит шесть глав из десяти.
  String words(int chapter) => 'Глава номер $chapter идёт дальше своим чередом. ' * 80;
  final book = Book(
    id: 'b1',
    title: 'Книга',
    chapters: [for (var i = 0; i < 10; i++) Chapter(title: '$i', text: words(i))],
  );

  ({VoiceServer server, List<String> spoken, List<String> paths}) fake({required bool awake}) {
    final spoken = <String>[];
    final paths = <String>[];
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      isOnline: () async => true,
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (!awake) return http.Response('{}', 503);
        if (request.url.path == '/health') return http.Response('{"ok": true}', 200);
        if (request.url.path == '/v1/speak') {
          spoken.add((jsonDecode(request.body) as Map)['text'] as String);
          return http.Response.bytes(utf8.encode('звук'), 200);
        }
        return http.Response(
          jsonEncode({'book': 'b1', 'state': 'ready', 'version': ''}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    return (server: server, spoken: spoken, paths: paths);
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('запас ложится на устройство, и книга звучит, пока сервер спит', () async {
    final prefs = MemoryPrefs();
    final first = fake(awake: true);
    final n = NarrationController(player: _LongPlayer(), speech: _NoSpeech(), prefs: prefs)
      ..debugUseServer(first.server, voice: 'h', cache: PhraseCache(dir))
      ..open(book, 0);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(first.paths, isEmpty, reason: 'открыли книгу — ничего не озвучиваем');

    n.play();
    await until(() => first.spoken.any((s) => s.contains('номер 4 ')));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final all = first.spoken.join();
    expect(all, contains('номер 4 '));
    expect(all, isNot(contains('номер 8 ')), reason: 'не вся книга, а около 20 минут');
    expect(first.spoken.toSet(), hasLength(first.spoken.length), reason: 'ничего не дважды');
    n.dispose();

    // Другой день: сервер спит, а голос звучит сразу.
    final asleep = fake(awake: false);
    final player = _LongPlayer();
    final again = NarrationController(player: player, speech: _NoSpeech(), prefs: prefs)
      ..debugUseServer(asleep.server, voice: 'h', cache: PhraseCache(dir))
      ..open(book, 0)
      ..play();
    await until(() => again.state.sounding);
    expect(again.state.sounding, isTrue);
    expect(player.played, 1);
    expect(again.state.waiting, isNull);
    // Сдвинулись вперёд — запасу не хватает конца, и сервер будят проверкой, а не фразой.
    again.goToChapter(2);
    await until(() => asleep.paths.contains('/health'));
    expect(asleep.paths, contains('/health'));
    expect(asleep.paths, isNot(contains('/v1/speak')));
    expect(again.state.waiting, isNull);
    again.dispose();
  });
}

final class _LongPlayer implements PhrasePlayer {
  Completer<bool>? _done;
  var played = 0;

  @override
  Duration position = Duration.zero;

  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) {
    played++;
    return (_done = Completer<bool>()).future;
  }

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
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
