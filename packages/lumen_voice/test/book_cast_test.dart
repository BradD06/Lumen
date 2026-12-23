import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

void main() {
  final link = ServerLink.parse('https://voice.example.ts.net/#key=secret')!;

  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  final ready = {
    'book': 'b1',
    'state': 'ready',
    'step': 'Готово',
    'progress': 1,
    'version': 'v2',
    'characters': [
      {
        'id': 'c1',
        'name': 'Аргос',
        'kind': 'дракон',
        'gender': 'male',
        'voice': 'низкий, раскатистый',
        'quote': 'голос гремел, как обвал в горах',
        'lines': 12,
        'voiced': true,
      },
      {'id': 'c2', 'name': 'Элиара', 'kind': 'жрица', 'voiced': false},
      {'id': '', 'name': 'битый'},
    ],
  };

  test('герои книги разбираются из ответа сервера', () {
    final cast = BookCast.fromJson(ready)!;
    expect(cast.state, CastState.ready);
    expect(cast.version, 'v2');
    expect(cast.characters.map((c) => c.name), ['Аргос', 'Элиара']);
    expect(cast.voiced, 1);
    expect(cast.characters.first.about, 'дракон · низкий, раскатистый');
    expect(CastState.parse('need_text'), CastState.needText);
    expect(BookCast.fromJson({'state': 'ready'}), isNull);
  });

  test('книга уходит на сервер, только если он с ней не знаком', () async {
    final asked = <String>[];
    Map<String, dynamic>? sent;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        asked.add(
          '${request.method} ${request.url.path}${request.url.hasQuery ? '?${request.url.query}' : ''}',
        );
        expect(request.headers['Authorization'], 'Bearer secret');
        if (request.method == 'GET') return json({'error': 'нет'}, 404);
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return json(ready, 202);
      }),
    );
    final changes = <BookCast>[];
    final watch = CastWatch(
      server: server,
      book: 'b1',
      title: 'Драконья гора',
      author: 'Анна Свет',
      voice: 'n1',
      chapters: () => ['— Стой! — прорычал дракон.', 'Глава 2'],
      onChange: changes.add,
    );
    await watch.start();
    watch.stop();
    expect(asked, ['GET /v1/books/b1/cast?voice=n1', 'POST /v1/books/b1/cast']);
    expect(sent!['title'], 'Драконья гора');
    expect(sent!['author'], 'Анна Свет');
    expect(sent!['chapters'], [
      {'text': '— Стой! — прорычал дракон.'},
      {'text': 'Глава 2'},
    ]);
    expect(sent!['again'], isFalse);
    expect(sent!['voice'], 'n1');
    expect(changes.single.version, 'v2');
  });

  test('сервер уже знаком с книгой: текст не отправляется', () async {
    var posts = 0;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        if (request.method == 'POST') posts++;
        return json(ready);
      }),
    );
    final watch = CastWatch(
      server: server,
      book: 'b1',
      title: '',
      chapters: () => fail('текст не нужен'),
      onChange: (_) {},
    );
    await watch.start();
    watch.stop();
    expect(posts, 0);
    expect(watch.cast!.state, CastState.ready);
  });

  test('пока сервер делает голоса, состояние спрашивается снова', () async {
    var gets = 0;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        gets++;
        return json({
          ...ready,
          'state': gets < 2 ? 'voicing' : 'ready',
          'version': gets < 2 ? '' : 'v2',
        });
      }),
    );
    final versions = <String>[];
    final done = Completer<void>();
    final watch = CastWatch(
      server: server,
      book: 'b1',
      title: '',
      chapters: () => const [],
      every: const Duration(milliseconds: 10),
      onChange: (cast) {
        versions.add(cast.version);
        if (cast.state == CastState.ready) done.complete();
      },
    );
    await watch.start();
    await done.future.timeout(const Duration(seconds: 2));
    watch.stop();
    expect(versions, ['', 'v2']);
  });

  test('реплики героев: книга в запросе, кеш меняется, только когда диктор их играет', () async {
    late Map<String, dynamic> body;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response.bytes([1], 200);
      }),
    );
    await server.speak('— Стой!', voice: 'a', language: 'ru', book: 'b1');
    expect(body['book'], 'b1');
    final plain = server.cacheKey('Стой.', voice: 'a', language: 'ru');
    expect(server.cacheKey('Стой.', voice: 'a', language: 'ru', book: 'b1'), plain);
    expect(
      server.cacheKey('Стой.', voice: 'a', language: 'ru', book: 'b1', cast: 'v2'),
      isNot(plain),
    );
    // Книга одним голосом: заново только части с репликами.
    String one(String text) =>
        server.cacheKey(text, voice: 'a', language: 'ru', book: 'b1', cast: BookCast.oneVoice);
    expect(one('Стой.'), plain);
    for (final line in ['— Стой! — крикнул он.', 'Он сказал: «Стой!»']) {
      expect(one(line), isNot(server.cacheKey(line, voice: 'a', language: 'ru')));
    }
  });

  test('адрес героев книги экранирует id', () {
    expect(link.cast('a b/c').toString(), 'https://voice.example.ts.net/v1/books/a%20b%2Fc/cast');
  });
}
