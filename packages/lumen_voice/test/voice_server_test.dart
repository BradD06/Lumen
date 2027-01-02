import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

void main() {
  final link = ServerLink.parse('https://voice.example.ts.net/#key=secret')!;

  test('список голосов с ключом', () async {
    late http.Request seen;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'voices': [
              {'id': 'a', 'name': 'Анна'},
              {'id': 'b'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    expect(await server.voices(), const [VoiceInfo(id: 'a', name: 'Анна')]);
    expect(seen.url.toString(), 'https://voice.example.ts.net/v1/voices');
    expect(seen.headers['Authorization'], 'Bearer secret');
  });

  test('звук фразы: текст, голос и язык в запросе', () async {
    late Map<String, dynamic> body;
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/speak');
        return http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'audio/mpeg'});
      }),
    );
    expect(
      await server.speak('Привет.', voice: 'a', language: 'ru-RU'),
      Uint8List.fromList([1, 2, 3]),
    );
    expect(body, {'text': 'Привет.', 'voice': 'a', 'language': 'ru'});
  });

  test('устройство и почта входа для сервера, название книги идёт с фразой', () async {
    late http.Request seen;
    VoiceServer.device = (id: 'x1', name: 'Mac · Брэд');
    VoiceServer.account = (email: 'reader@example.com', name: 'Читатель');
    addTearDown(() {
      VoiceServer.device = null;
      VoiceServer.account = null;
    });
    final server = VoiceServer(
      link,
      client: MockClient((request) async {
        seen = request;
        return http.Response.bytes([1], 200, headers: {'content-type': 'audio/mpeg'});
      }),
    );
    await server.speak('Привет.', voice: 'a', book: 'b1', title: 'Мастер и Маргарита');
    expect(seen.headers['X-Lumen-Device'], Uri.encodeComponent('Mac · Брэд'));
    expect(seen.headers['X-Lumen-Device-Id'], 'x1');
    expect(seen.headers['X-Lumen-User'], Uri.encodeComponent('reader@example.com'));
    expect(seen.headers['X-Lumen-User-Name'], Uri.encodeComponent('Читатель'));
    expect(jsonDecode(seen.body), {
      'text': 'Привет.',
      'voice': 'a',
      'book': 'b1',
      'title': 'Мастер и Маргарита',
    });
  });

  test('ошибки сервера', () async {
    Future<VoiceError> failWith(int status, [String body = '']) async {
      final server = VoiceServer(
        link,
        client: MockClient((_) async => http.Response.bytes(utf8.encode(body), status)),
      );
      try {
        await server.speak('а', voice: 'a');
      } on VoiceError catch (e) {
        return e;
      }
      fail('ошибки не было');
    }

    expect((await failWith(401)).kind, VoiceErrorKind.wrongKey);
    final blocked = await failWith(403, '{"error": "Доступ к Lumen закрыт", "code": "blocked"}');
    expect(blocked.kind, VoiceErrorKind.blocked);
    expect(blocked.isTemporary, isFalse);
    expect(blocked.title, 'Доступ закрыт');
    expect((await failWith(403)).kind, VoiceErrorKind.wrongKey);
    expect((await failWith(503)).kind, VoiceErrorKind.starting);
    expect((await failWith(503)).isTemporary, isTrue);
    final bad = await failWith(400, '{"error": "Нужен текст"}');
    expect(bad.kind, VoiceErrorKind.server);
    expect(bad.message, 'Ошибка сервера (400): Нужен текст');
    expect((await failWith(200)).kind, VoiceErrorKind.noSound);
  });

  test('«Сервер не отвечает» и «Нет интернета» — разные ошибки', () async {
    Future<VoiceError> unreachable({required bool online}) async {
      final server = VoiceServer(
        link,
        client: MockClient((_) async => throw const SocketException('нет связи')),
        isOnline: () async => online,
      );
      try {
        await server.voices();
      } on VoiceError catch (e) {
        return e;
      }
      fail('ошибки не было');
    }

    final silent = await unreachable(online: true);
    expect(silent.kind, VoiceErrorKind.notResponding);
    expect(silent.title, 'Сервер не отвечает');
    expect(silent.state, ServerState.notResponding);
    final offline = await unreachable(online: false);
    expect(offline.kind, VoiceErrorKind.noInternet);
    expect(offline.title, 'Нет интернета');
    expect(offline.state, ServerState.noInternet);
    // Нигде не «ПК» и не «компьютер».
    for (final kind in VoiceErrorKind.values) {
      final text = '${VoiceError(kind).title} ${VoiceError(kind).message}';
      expect(text, isNot(contains('ПК')));
      expect(text.toLowerCase(), isNot(contains('компьютер')));
    }
  });

  test('сервер на связи, но модель запускается — к нему ещё рано (isReady)', () async {
    Future<bool> ready(String body) => VoiceServer(
      link,
      isOnline: () async => true,
      client: MockClient((_) async => http.Response(body, 200)),
    ).isReady();

    expect(await ready('{"ok": true, "ready": false}'), isFalse);
    expect(await ready('{"ok": true, "ready": true}'), isTrue);
    // Старый сервер без поля ready.
    expect(await ready('{"ok": true}'), isTrue);
    final down = VoiceServer(
      link,
      isOnline: () async => true,
      client: MockClient((_) async => throw const SocketException('нет связи')),
    );
    expect(await down.isReady(), isFalse);
  });

  test('фраза готовится дольше ожидания, а сервер на связи — «Фраза ещё готовится»', () async {
    Future<VoiceError> timedOut({required bool healthy}) async {
      final server = VoiceServer(
        link,
        speakWait: const Duration(milliseconds: 50),
        isOnline: () async => true,
        client: MockClient((request) async {
          if (request.url.path == '/health') {
            if (!healthy) throw const SocketException('нет связи');
            return http.Response('{"ok": true}', 200);
          }
          await Future<void>.delayed(const Duration(seconds: 1));
          return http.Response.bytes([1], 200);
        }),
      );
      try {
        await server.speak('Порядок, хаос.', voice: 'trained');
      } on VoiceError catch (e) {
        return e;
      }
      fail('ошибки не было');
    }

    final slow = await timedOut(healthy: true);
    expect(slow.kind, VoiceErrorKind.slow);
    expect(slow.isTemporary, isTrue);
    expect(slow.state, ServerState.connected);
    expect((await timedOut(healthy: false)).kind, VoiceErrorKind.notResponding);
  });

  test('ключ кеша зависит от сервера, голоса, языка и текста', () {
    final server = VoiceServer(link);
    final other = VoiceServer(ServerLink.parse('https://other.example/')!);
    final key = server.cacheKey('Привет.', voice: 'a', language: 'ru');
    expect(key, hasLength(64));
    expect(server.cacheKey('Привет.', voice: 'a', language: 'ru-RU'), key);
    expect(server.cacheKey('Привет.', voice: 'b', language: 'ru'), isNot(key));
    expect(server.cacheKey('Привет.', voice: 'a', language: 'en'), isNot(key));
    expect(server.cacheKey('Пока.', voice: 'a', language: 'ru'), isNot(key));
    expect(other.cacheKey('Привет.', voice: 'a', language: 'ru'), isNot(key));
  });

  test('адрес и ключ хранятся только в защищённом хранилище', () async {
    final store = MemorySecretStore();
    final settings = VoiceServerSettings(store);
    expect(await settings.load(), isNull);
    await settings.save(link);
    expect(store.values[VoiceServerSettings.keyName], 'secret');
    expect(store.values[VoiceServerSettings.addressName], isNot(contains('secret')));
    final loaded = (await settings.load())!;
    expect(loaded.key, 'secret');
    expect(loaded.speak.toString(), 'https://voice.example.ts.net/v1/speak');
    await settings.forget();
    expect(await settings.load(), isNull);
    // Список серверов остаётся, ключ в нём — тоже только в защищённом хранилище.
    expect(store.values.keys, [VoiceServerSettings.savedName]);
    expect((await settings.saved()).single.link.key, 'secret');
  });

  test('домашний и удалённый серверы: список, переключение, удаление', () async {
    final store = MemorySecretStore();
    final settings = VoiceServerSettings(store);
    final home = ServerLink.parse('https://lumen-pc-1.tail2f7748.ts.net/#key=h')!;
    final local = ServerLink.parse('http://127.0.0.1:8092/#key=l')!;
    final remote = ServerLink.parse('https://lumen-voice.example.workers.dev/#key=r')!;
    await settings.save(home);
    await settings.save(local);
    var list = await settings.save(remote);
    expect(list.map((s) => s.name), ['Домашний', 'Домашний 2', 'Удалённый']);
    expect((await settings.load())!.baseUrl, remote.baseUrl);

    // Тот же адрес с новым ключом — та же запись.
    list = await settings.save(
      ServerLink.parse('https://lumen-voice.example.workers.dev/#key=r2')!,
    );
    expect(list, hasLength(3));
    expect(list.last.link.key, 'r2');

    // Переключение — просто сохранить другой как нынешний.
    await settings.save(list.first.link);
    expect((await settings.load())!.key, 'h');

    // Убрать нынешний — отключиться от него.
    list = await settings.remove(list.first);
    expect(list.map((s) => s.name), ['Домашний 2', 'Удалённый']);
    expect(await settings.load(), isNull);
    list = await settings.remove(list.last);
    expect(list.single.name, 'Домашний 2');
  });

  test('сервер, заданный до списка, попадает в список', () async {
    final store = MemorySecretStore()
      ..values[VoiceServerSettings.addressName] = 'https://voice.example.ts.net'
      ..values[VoiceServerSettings.keyName] = 'k';
    final saved = await VoiceServerSettings(store).saved();
    expect(saved.single.name, 'Домашний');
    expect(saved.single.link.key, 'k');
  });

  test('домашний сервер узнаётся по адресу', () {
    for (final host in [
      'localhost',
      '127.0.0.1',
      '192.168.1.5',
      '10.0.0.2',
      '100.101.1.1',
      'pc.ts.net',
    ]) {
      expect(SavedServer.isHome(host), isTrue, reason: host);
    }
    for (final host in ['abc.api.runpod.ai', 'x.workers.dev', '8.8.8.8', '100.200.1.1']) {
      expect(SavedServer.isHome(host), isFalse, reason: host);
    }
  });

  group('голос по описанию', () {
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    test('голоса набора можно убрать, если сервер разрешает', () async {
      final server = VoiceServer(
        link,
        client: MockClient(
          (_) async => json({
            'voices': [
              {'id': 'a', 'name': 'Бас', 'custom': false, 'removable': true},
              {'id': 'c', 'name': 'Мой', 'custom': true, 'removable': false},
            ],
          }),
        ),
      );
      final voices = await server.voices();
      expect(voices.map((v) => v.removable), [true, false]);
    });

    test('свои голоса помечены в списке', () async {
      final server = VoiceServer(
        link,
        client: MockClient(
          (_) async => json({
            'voices': [
              {'id': 'a', 'name': 'Бас', 'custom': false},
              {'id': 'c', 'name': 'Мой', 'custom': true, 'about': ' Низкий '},
            ],
          }),
        ),
      );
      expect(await server.voices(), const [
        VoiceInfo(id: 'a', name: 'Бас'),
        VoiceInfo(id: 'c', name: 'Мой', custom: true, about: 'Низкий'),
      ]);
    });

    test('просьба, состояние, вариант и «оставить»', () async {
      final seen = <String>[];
      final server = VoiceServer(
        link,
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url.path}');
          final path = request.url.path;
          if (request.method == 'POST' && path == '/v1/voices/design') {
            final body = jsonDecode(request.body) as Map;
            expect(body, {'description': 'низкий бархатный', 'attempt': 1});
            return json({'job': 'j1', 'state': 'working', 'step': 'Запускаю', 'variants': []}, 202);
          }
          if (path == '/v1/voices/design/j1') {
            return json({
              'job': 'j1',
              'state': 'ready',
              'variants': [1, 2, 3],
              'total': 3,
            });
          }
          if (request.method == 'GET' && path == '/v1/voices/design/j1/2') {
            return http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'audio/wav'});
          }
          if (request.method == 'POST' && path == '/v1/voices/design/j1/2') {
            expect(jsonDecode(request.body), {'name': 'Мой бас'});
            return json({
              'voice': {'id': 'c', 'name': 'Мой бас', 'custom': true},
            });
          }
          if (request.method == 'DELETE' && path == '/v1/voices/c') return json({'ok': true});
          return json({'error': 'нет'}, 404);
        }),
      );
      final job = await server.startDesign('низкий бархатный', attempt: 1);
      expect(job.id, 'j1');
      expect(job.busy, isTrue);
      expect(job.step, 'Запускаю');
      final ready = await server.designStatus('j1');
      expect(ready.state, DesignState.ready);
      expect(ready.variants, [1, 2, 3]);
      expect(await server.designVariant('j1', 2), [1, 2, 3]);
      expect(
        await server.keepDesign('j1', 2, name: 'Мой бас'),
        const VoiceInfo(id: 'c', name: 'Мой бас', custom: true),
      );
      await server.deleteVoice('c');
      expect(seen.last, 'DELETE /v1/voices/c');
    });

    test('старый сервер без голосов по описанию', () async {
      final server = VoiceServer(
        link,
        client: MockClient((_) async => json({'error': 'Нет такой страницы'}, 404)),
      );
      final info = await server.designInfo();
      expect(info.available, isFalse);
      expect(info.reason, contains('Обновите'));
    });

    test('сервер занят другим голосом: ошибка с его текстом', () async {
      final server = VoiceServer(
        link,
        client: MockClient((_) async => json({'error': 'Сервер уже делает голос.'}, 409)),
      );
      await expectLater(
        server.startDesign('голос'),
        throwsA(
          isA<VoiceError>()
              .having((e) => e.kind, 'kind', VoiceErrorKind.server)
              .having((e) => e.detail, 'detail', 'Сервер уже делает голос.'),
        ),
      );
    });

    test('незаконченная просьба приходит вместе со сведениями', () async {
      final server = VoiceServer(
        link,
        client: MockClient(
          (_) async => json({
            'available': true,
            'reason': null,
            'max_description': 400,
            'job': {
              'job': 'j9',
              'state': 'working',
              'step': 'Делаю',
              'variants': [1],
            },
          }),
        ),
      );
      final info = await server.designInfo();
      expect(info.available, isTrue);
      expect(info.maxDescription, 400);
      expect(info.job?.id, 'j9');
      expect(info.job?.variants, [1]);
    });
  });

  test('остановка в панели отличается от сервера, который не смог включиться', () {
    VoiceError parse(String body, [int status = 503]) =>
        VoiceServer.parseError(status, utf8.encode(body));
    final stopped = parse('{"error": "", "code": "paused", "stopped": true}');
    final broke = parse('{"error": "", "code": "paused"}');
    expect((stopped.kind, stopped.stopped), (VoiceErrorKind.paused, true));
    expect((broke.kind, broke.stopped), (VoiceErrorKind.paused, false));
    expect(stopped, isNot(broke));
    expect(stopped.ownerMessage, contains('в панели'));
    expect(broke.ownerMessage, contains('деньги'));
    expect(broke.message, isNot(contains('деньги')));
  });
}
