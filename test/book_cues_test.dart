import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/book_cues.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/narration_scope.dart';
import 'package:lumen/narration/preparing_bar.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

Book _book(String id, int chapters) => Book(
  id: id,
  title: 'Книга $id',
  chapters: [
    for (var i = 0; i < chapters; i++)
      Chapter.fromParagraphs(
        index: i,
        title: 'Глава $i',
        paragraphs: ['— $id$i! — крикнул он.', 'слово ' * 300],
      ),
  ],
);

http.Response _json(int status, Object data) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late MemoryPrefs prefs;
  late List<String> asked;
  late List<Duration> waited;
  late List<String> told;
  late FutureOr<http.Response> Function(int turn) reply;
  setUp(() {
    prefs = MemoryPrefs();
    asked = [];
    waited = [];
    told = [];
    reply = (_) => _json(200, {'done': 1});
  });

  VoiceServer server() => VoiceServer(
    ServerLink(baseUrl: Uri.parse('http://x')),
    client: MockClient((request) async {
      if (request.url.path == '/v1/marks') {
        asked.add((jsonDecode(request.body) as Map)['parts'][0] as String);
        return reply(asked.length);
      }
      return _json(404, {'error': 'Нет такой страницы'});
    }),
    isOnline: () async => true,
  );

  BookCues cues() {
    final link = server();
    return BookCues(
      prefs: prefs,
      book: (id) async => id == 'нет' ? null : _book(id, 3),
      server: () => link,
      allowed: () => true,
      textOf: (book, i, _) => (language: 'ru', parts: book.chapters[i].paragraphTexts),
      onReady: (book, _) => told.add(book.id),
      pause: (time) async => waited.add(time),
    );
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

  test('книга размечается один раз и целиком', () async {
    final c = cues()..add('b');
    expect(c.isMarking('b'), isTrue);
    await settle();
    expect(asked, ['— b0! — крикнул он.', '— b1! — крикнул он.', '— b2! — крикнул он.']);
    expect(c.isReady('b'), isTrue);
    expect(c.isMarking('b'), isFalse);
    expect(told, ['b']);
    c.add('b');
    await settle();
    expect(asked.length, 3);
  });

  test('открыли другую книгу: сначала она, потом прежняя с того же места', () async {
    final gate = Completer<void>();
    reply = (turn) async {
      if (turn == 2) await gate.future;
      return _json(200, {'done': 1});
    };
    final c = cues()..add('a');
    await settle();
    c.add('b');
    gate.complete();
    await settle();
    expect(told, ['b', 'a']);
    expect(asked.map((s) => s.substring(2, 4)), ['a0', 'a1', 'b0', 'b1', 'b2', 'a1', 'a2']);
  });

  test('сервер просыпается — ждём; кусок не даётся — дальше без него', () async {
    reply = (turn) => turn <= 2 || turn >= 4 && turn <= 8
        ? _json(503, {'error': 'Загружается'})
        : _json(200, {'done': 1});
    final c = cues()..add('b');
    await settle();
    expect(waited.take(2), [const Duration(seconds: 5), const Duration(seconds: 10)]);
    expect(c.isReady('b'), isTrue);
  });

  test('сервер книг не размечает: спросили один раз и «Слушать» не держим', () async {
    reply = (_) => _json(404, {'error': 'Нет такой страницы'});
    final c = cues()..add('b');
    await settle();
    c.add('b');
    await settle();
    expect(asked.length, 1);
    expect(c.isMarking('b'), isFalse);
    expect(told, isEmpty);
  });

  test('сервер молчит: «Слушать» не держим; всё время не стучимся', () async {
    reply = (_) => throw http.ClientException('нет связи');
    final c = cues();
    var held = true;
    c
      ..addListener(() => held = c.isMarking('b'))
      ..add('b');
    await settle();
    expect(held, isFalse);
    expect(asked.length, 9);
  });

  NarrationController controller() =>
      NarrationController(player: _NoPlayer(), speech: _LongSpeech(), prefs: prefs)
        ..debugUseServer(server(), voice: 'h');

  testWidgets('«Слушать» ждёт, пока книга готовится, и голос начинает сам', (tester) async {
    final gate = Completer<void>();
    reply = (turn) async {
      if (turn == 2) await gate.future;
      return _json(200, {'done': 1});
    };
    final n = controller();
    addTearDown(n.dispose);
    final book = _book('b', 2);
    n
      ..open(book, 0)
      ..bookOpened(book);
    expect(n.preparing('b'), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: NarrationScope(
          controller: n,
          child: const Center(child: PreparingCard(bookId: 'b')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Книга готовится'), findsOneWidget);
    expect(find.text('50 %'), findsOneWidget);
    n.play();
    expect(n.state.playing, isFalse);
    expect(n.waitsForBook('b'), isTrue);
    await tester.pump();
    expect(find.textContaining('Голос начнёт сам'), findsOneWidget);
    gate.complete();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(n.state.playing, isTrue);
    expect(n.preparing('b'), isFalse);
    expect(find.text('Книга готовится'), findsNothing);
    n.pause();
    await tester.pump(const Duration(minutes: 20));
  });

  testWidgets('«Слушать» ещё раз — голос начинает сразу, подготовка идёт дальше', (tester) async {
    final gate = Completer<void>();
    reply = (_) async {
      await gate.future;
      return _json(200, {'done': 1});
    };
    final n = controller();
    addTearDown(n.dispose);
    final book = _book('b', 2);
    n
      ..open(book, 0)
      ..bookOpened(book)
      ..play();
    expect(n.state.playing, isFalse);
    n.play();
    expect(n.state.playing, isTrue);
    expect(n.preparing('b'), isTrue);
    n
      ..pause()
      ..play();
    expect(n.state.playing, isTrue, reason: 'второй раз уже не держит');
    gate.complete();
    await tester.pump(const Duration(milliseconds: 10));
    expect(n.preparing('b'), isFalse);
    n.pause();
    await tester.pump(const Duration(minutes: 20));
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

/// Говорит долго: чтение не кончается само.
final class _LongSpeech implements SystemSpeech {
  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) => Completer<bool>().future;
  @override
  Future<void> stop() async {}
}
