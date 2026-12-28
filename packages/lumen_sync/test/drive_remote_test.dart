import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:test/test.dart';

void main() {
  test('Drive: место кончилось — отличается от других отказов', () async {
    Future<SyncRemoteException> refusal(String reason) async {
      final drive = DriveRemote(
        accessToken: () async => 't1',
        client: MockClient(
          (request) async => request.method == 'GET'
              ? http.Response('{"files": []}', 200)
              : http.Response('{"error": {"errors": [{"reason": "$reason"}]}}', 403),
        ),
      );
      try {
        await drive.write('a', [1]);
      } on SyncRemoteException catch (e) {
        return e;
      }
      fail('должен отказать');
    }

    expect((await refusal('storageQuotaExceeded')).full, isTrue);
    expect((await refusal('rateLimitExceeded')).full, isFalse);
  });

  test('Drive: создать файл в папке приложения, прочитать, переписать и удалить', () async {
    final files = <String, ({String name, List<int> bytes})>{};
    var next = 0;
    final client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer t1');
      final url = request.url;
      if (request.method == 'GET' && url.path == '/drive/v3/files') {
        expect(url.queryParameters['spaces'], 'appDataFolder');
        return http.Response(
          jsonEncode({
            'files': [
              for (final e in files.entries) {'id': e.key, 'name': e.value.name},
            ],
          }),
          200,
        );
      }
      if (request.method == 'POST' && url.path == '/upload/drive/v3/files') {
        final body = latin1.decode(request.bodyBytes);
        expect(body, contains('"parents":["appDataFolder"]'));
        final id = 'f${next++}';
        final payload = body.split('\r\n\r\n').last.split('\r\n--').first;
        files[id] = (name: 'state.gz', bytes: latin1.encode(payload));
        return http.Response(jsonEncode({'id': id}), 200);
      }
      final id = url.pathSegments.last;
      switch (request.method) {
        case 'GET':
          return http.Response.bytes(files[id]!.bytes, 200);
        case 'PATCH':
          files[id] = (name: files[id]!.name, bytes: request.bodyBytes);
          return http.Response('{}', 200);
        case 'DELETE':
          files.remove(id);
          return http.Response('', 204);
      }
      return http.Response('нет', 404);
    });
    final drive = DriveRemote(accessToken: () async => 't1', client: client);

    expect(await drive.read('state.gz'), isNull);
    await drive.write('state.gz', [1, 2, 3]);
    expect(await drive.list(), {'state.gz'});
    expect(await drive.read('state.gz'), [1, 2, 3]);
    await drive.write('state.gz', [4]);
    expect(files.length, 1);
    expect(await drive.read('state.gz'), [4]);
    await drive.delete('state.gz');
    expect(files, isEmpty);
  });

  test('Drive: 401 — вход больше не действует', () async {
    final drive = DriveRemote(
      accessToken: () async => 'old',
      client: MockClient((_) async => http.Response('', 401)),
    );
    await expectLater(
      drive.list(),
      throwsA(isA<SyncRemoteException>().having((e) => e.signedOut, 'signedOut', isTrue)),
    );
  });
}
