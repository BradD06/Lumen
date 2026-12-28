import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

/// Главы заранее: заказ на сервере и загрузка готового.
void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('lumen_order'));
  tearDown(() => dir.delete(recursive: true));

  VoiceServer server(Future<http.Response> Function(http.Request) answer) => VoiceServer(
    ServerLink.parse('https://voice.example.ts.net/#key=k')!,
    isOnline: () async => true,
    client: MockClient(answer),
  );
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  test('заказ уходит с номером просьбы, главами и ключом', () async {
    late http.Request sent;
    final order =
        await server((request) async {
          sent = request;
          return json({'id': 'z1', 'state': 'queued', 'total': 2, 'done': 0, 'left': 90}, 201);
        }).addOrder(
          ref: 'r1',
          book: 'b1',
          title: 'Книга',
          voice: 'v',
          language: 'ru',
          chapters: [
            (index: 3, title: 'Глава 4', parts: {'k1': 'раз', 'k2': 'два'}),
          ],
        );
    expect(order!.state, OrderState.queued);
    expect(order.left, const Duration(seconds: 90));
    expect((sent.method, sent.url.path), ('POST', '/v1/orders'));
    expect(sent.headers['Authorization'], 'Bearer k');
    final body = jsonDecode(sent.body) as Map;
    expect(body['ref'], 'r1');
    expect(body['chapters'], [
      {
        'index': 3,
        'title': 'Глава 4',
        'parts': [
          {'key': 'k1', 'text': 'раз'},
          {'key': 'k2', 'text': 'два'},
        ],
      },
    ]);
  });

  test('сервер заказов не берёт — null, а не ошибка', () async {
    final old = server((_) async => json({'error': 'нет'}, 404));
    expect(
      await old.addOrder(ref: 'r', book: 'b', title: 'К', voice: 'v', chapters: const []),
      isNull,
    );
    expect(await old.order('z'), isNull);
    await old.cancelOrder('z');
  });

  test('готовое ложится в кеш книги, и только потом сервер узнаёт, что его забрали', () async {
    final cache = PhraseCache(dir);
    final left = {for (var i = 0; i < 15; i++) 'k$i'};
    final s = server((request) async {
      final path = request.url.path;
      if (path.contains('/audio/')) {
        final key = path.split('/').last;
        // Этой части на сервере уже нет: остальные из-за неё не теряются.
        return key == 'k7' ? json({}, 404) : http.Response.bytes(utf8.encode('звук $key'), 200);
      }
      if (path.endsWith('/have')) {
        for (final key in ((jsonDecode(request.body) as Map)['keys'] as List).cast<String>()) {
          expect(await cache.has(key, book: 'b1'), isTrue, reason: 'сначала на диск');
          left.remove(key);
        }
        left.remove('k7');
      }
      return json({
        'id': 'z1',
        'state': left.isEmpty ? 'delivered' : 'ready',
        'total': 15,
        'done': 15,
        'ready': left.toList(),
      });
    });
    var steps = 0;
    final end = await OrderCollector(
      server: s,
      cache: cache,
    ).collect('z1', book: 'b1', onProgress: (_, _) => steps++);
    expect(end!.state, OrderState.delivered);
    expect(await cache.keys('b1'), hasLength(14));
    expect(steps, 2);
  });

  test('время вышло — недокачанное остаётся на сервере', () async {
    final s = server(
      (_) async => json({
        'id': 'z',
        'state': 'ready',
        'ready': ['k'],
      }),
    );
    final end = await OrderCollector(
      server: s,
      cache: PhraseCache(dir),
    ).collect('z', book: 'b', go: () => false);
    expect(end!.ready, ['k']);
    expect(await PhraseCache(dir).keys('b'), isEmpty);
  });

  test('книга, озвученная заранее, не вытесняется и в предел не считается', () async {
    final cache = PhraseCache(dir, limit: 250)..pinned = {'своя'};
    PhraseAudio sound() => PhraseAudio(data: Uint8List(100));
    for (var i = 0; i < 5; i++) {
      await cache.write('p$i', sound(), book: 'своя');
    }
    for (var i = 0; i < 2; i++) {
      await cache.write('q$i', sound(), book: 'другая');
    }
    await cache.trim();
    expect(await cache.keys('другая'), hasLength(2), reason: '200 из 250');
    for (var i = 2; i < 5; i++) {
      await cache.write('q$i', sound(), book: 'другая');
    }
    await cache.trim();
    expect(await cache.keys('своя'), hasLength(5));
    expect((await cache.keys('другая')).length, lessThanOrEqualTo(2));
  });
}
