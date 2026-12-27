import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/library/voice_ahead.dart';
import 'package:lumen/narration/book_voicing.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/voicing_background.dart';
import 'package:lumen/narration/voicing_bar.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// «Озвучить заранее»: заказ на своём сервере, озвучка с общим сервером, фон и экран глав.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('lumen_voicing'));
  tearDown(() => dir.delete(recursive: true));

  final link = ServerLink.parse('https://voice.example.ts.net/#key=k')!;
  final book = Book(
    id: 'b1',
    title: 'Книга',
    chapters: [for (var i = 0; i < 3; i++) Chapter(title: 'Глава ${i + 1}', text: 'Текст $i.')],
  );
  VoicingText parts(List<int> chapters) => (
    author: null,
    language: 'ru',
    chapters: [
      for (final i in chapters)
        (index: i, title: 'Глава $i', parts: {'k$i-0': 'раз $i', 'k$i-1': 'два $i'}),
    ],
  );

  final told = <VoicingJob>[];
  setUp(told.clear);

  BookVoicing voicing(_Server server) => BookVoicing(
    linkOf: (host) async => host == hostOf(link) ? link : null,
    cache: () async => PhraseCache(dir),
    phrases: (job, _) async => parts(job.chapters),
    file: Future.value(File('${dir.path}/voicing.json')),
    makeServer: (_) => server.make(link),
    onReady: (job) async => told.add(job),
    every: const Duration(milliseconds: 20),
  );
  Future<void> ask(BookVoicing v, List<int> chapters, {bool whole = false}) =>
      v.ask(book, chapters, voice: 'v', voiceName: 'Голос', link: link, whole: whole);
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('свой сервер: заказ, загрузка на устройство, одно уведомление', () async {
    final server = _Server();
    final v = voicing(server);
    await ask(v, [0, 2], whole: true);
    await until(() => server.orders.isNotEmpty);
    await until(() => v.jobs.single.order != null);
    expect(v.openOf('b1').single.voiced, 0);
    server.voice(1);
    await until(() => v.jobs.single.voiced == 1);
    expect(told, isEmpty);
    server.voice(4);
    await until(() => told.isNotEmpty);
    expect(told.single.whole, isTrue);
    expect(v.openOf('b1'), isEmpty);
    expect(await PhraseCache(dir).keys('b1'), {'k0-0', 'k0-1', 'k2-0', 'k2-1'});
    expect(server.spoken, isEmpty, reason: 'сервер озвучивает сам');
    v.dispose();
  });

  test('приложение закрыли и открыли: тот же заказ, второго нет', () async {
    final server = _Server();
    final first = voicing(server);
    await ask(first, [0]);
    await until(() => server.orders.isNotEmpty);
    await until(() => first.jobs.single.order != null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    first.dispose();
    server.voice(2);
    final second = voicing(server);
    await second.start();
    await until(() => told.isNotEmpty);
    expect(server.orders, hasLength(1));
    second.dispose();
  });

  test('приложение закрыто: готовое скачивает фон и присылает уведомление', () async {
    final server = _Server();
    final v = voicing(server);
    await ask(v, [1]);
    await until(() => server.orders.isNotEmpty);
    await until(() => v.jobs.single.order != null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    v.dispose();

    Future<bool> wake() => collectOrders(
      file: VoicingFile(File('${dir.path}/voicing.json')),
      cache: PhraseCache(dir),
      saved: () async => [SavedServer(name: 'Дом', link: link)],
      go: () => true,
      makeServer: (_) => server.make(link),
      onReady: (job) async => told.add(job),
    );
    server.voice(1);
    expect(await wake(), isTrue, reason: 'ещё не всё');
    expect(told, isEmpty);
    server.voice(2);
    expect(await wake(), isFalse);
    expect(told, hasLength(1));
    expect(await wake(), isFalse);
    expect(told, hasLength(1), reason: 'второй раз не присылает');
    expect(await PhraseCache(dir).keys('b1'), {'k1-0', 'k1-1'});
  });

  test('общий сервер заказов не берёт: приложение озвучивает само, только недостающее', () async {
    await PhraseCache(dir).write('k0-0', PhraseAudio(data: utf8.encode('звук')), book: 'b1');
    final server = _Server(takesOrders: false);
    final v = voicing(server);
    await ask(v, [0, 1]);
    await until(() => told.isNotEmpty);
    expect(server.spoken, ['два 0', 'раз 1', 'два 1']);
    v.dispose();
  });

  test('часы кончились: остановка с объяснением, «Продолжить» доделывает', () async {
    final server = _Server(takesOrders: false)..hours = 1;
    final v = voicing(server);
    await ask(v, [0]);
    await until(() => v.jobs.single.state == VoicingState.stopped);
    expect(v.jobs.single.stopped, contains('Бесплатные часы'));
    expect(await PhraseCache(dir).keys('b1'), hasLength(1), reason: 'озвученное осталось');
    server.hours = 100;
    await v.resume('b1');
    await until(() => told.isNotEmpty);
    v.dispose();
  });

  test('«Отменить» бросает заказ на сервере', () async {
    final server = _Server();
    final v = voicing(server);
    await ask(v, [0]);
    await until(() => server.orders.isNotEmpty);
    await until(() => v.jobs.single.order != null);
    await v.cancel('b1');
    expect(v.jobs, isEmpty);
    await until(() => server.cancelled.isNotEmpty);
    v.dispose();
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('выбор глав и озвучка (${size.width.toInt()} px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = _Server();
      final store = MemoryBookStore();
      await store.save(book);
      final n =
          NarrationController(
              player: _Silent(),
              speech: _NoSpeech(),
              cacheFolder: Future.value(dir),
            )
            ..attachStore(store)
            ..debugUseServer(server.make(link), voice: 'v', cache: PhraseCache(dir));
      n.voicing.onReady = (job) async => told.add(job);
      // Диск и ответы сервера — по-настоящему, экран — по часам теста.
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(LumenApp(store: store, narration: n));
      await openBooks(tester);
      await tester.tap(find.bySemanticsLabel('Книга'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Озвучить заранее'));
      await settle();
      expect(find.byType(VoiceAheadScreen), findsOneWidget);
      expect(find.textContaining('3 главы'), findsOneWidget, reason: 'сначала выбраны все');

      await tester.ensureVisible(find.text('Глава 2'));
      await tester.pump();
      await tester.tap(find.text('Глава 2'));
      await tester.pump();
      expect(find.textContaining('2 главы'), findsOneWidget);
      await tester.tap(find.text('Озвучить'));
      await settle();
      expect(find.byType(VoicingBar), findsOneWidget);
      expect(find.text('озвучивается'), findsNWidgets(2));
      final sent = server.orders.single['chapters'] as List;
      expect([for (final c in sent) (c as Map)['index']], [0, 2]);

      server.voice(100);
      n.voicing.checkNow().ignore();
      // Каждое обращение к диску — свой круг.
      for (var i = 0; i < 20 && find.text('на устройстве').evaluate().isEmpty; i++) {
        await settle();
      }
      expect(find.text('на устройстве'), findsNWidgets(2));
      expect(find.byType(VoicingBar), findsNothing);
      expect(told.single.whole, isFalse);
    });
  }
}

/// Сервер голоса с заказами, как `scripts/orders.py`.
class _Server {
  _Server({this.takesOrders = true});

  final bool takesOrders;

  /// Сколько фраз ещё можно озвучить бесплатно.
  int hours = 1000;
  final orders = <Map<String, Object?>>[];
  final spoken = <String>[];
  final cancelled = <String>[];
  final _voiced = <String>{};
  final _taken = <String>{};

  List<String> get _keys => [
    for (final order in orders)
      for (final chapter in order['chapters']! as List)
        for (final part in (chapter as Map)['parts'] as List) (part as Map)['key'] as String,
  ];

  /// Озвучить ещё [count] частей.
  void voice(int count) =>
      _voiced.addAll(_keys.where((k) => !_voiced.contains(k)).take(count).toList());

  Map<String, Object?> get _view {
    final keys = _keys.toSet();
    return {
      'id': 'z1',
      'state': _taken.containsAll(keys) ? 'delivered' : 'working',
      'total': keys.length,
      'done': keys.where(_voiced.contains).length,
      'left': 60,
      'ready': [
        for (final k in keys)
          if (_voiced.contains(k) && !_taken.contains(k)) k,
      ],
    };
  }

  VoiceServer make(ServerLink link) => VoiceServer(
    link,
    isOnline: () async => true,
    client: MockClient((request) async {
      final path = request.url.path;
      http.Response json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      if (path == '/health') return json({'ok': true});
      if (path == '/v1/speak') {
        if (hours-- <= 0) return json({'error': 'часы кончились', 'code': 'limit'}, 402);
        spoken.add((jsonDecode(request.body) as Map)['text'] as String);
        return http.Response.bytes(utf8.encode('звук'), 200);
      }
      if (!path.startsWith('/v1/orders') || !takesOrders) return json({'error': 'нет'}, 404);
      if (request.method == 'DELETE') {
        cancelled.add(path.split('/').last);
        return json({'ok': true});
      }
      if (path == '/v1/orders') {
        orders.add((jsonDecode(request.body) as Map).cast());
        return json(_view, 201);
      }
      if (path.contains('/audio/')) return http.Response.bytes(utf8.encode('звук'), 200);
      if (path.endsWith('/have')) {
        _taken.addAll(((jsonDecode(request.body) as Map)['keys'] as List).cast());
      }
      return json(_view);
    }),
  );
}

final class _Silent implements PhrasePlayer {
  @override
  Duration position = Duration.zero;

  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async =>
      false;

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
