import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/cloud_voice.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

/// Озвученные главы между устройствами: отправка, загрузка, прослушанное, удаление.
void main() {
  group('приложение', _controllers);
  group('экран', _screens);

  late Directory dir;
  late MemoryRemote remote;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lumen_cloud_voice');
    remote = MemoryRemote();
  });
  tearDown(() => dir.delete(recursive: true));

  test('озвучено на Mac — слушается на телефоне', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    await mac.voice(1);
    mac.cloud.offer('b1', [0, 1, 2], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    expect(mac.cloud.cloudOf('b1').map((c) => c.chapter), [0, 1], reason: '2 ещё не озвучена');
    expect(mac.cloud.missing('b1'), isEmpty, reason: 'на Mac она и так есть');

    final phone = _Device(dir, 'phone', remote);
    await phone.sync();
    expect(phone.cloud.missing('b1'), hasLength(2));
    expect(await phone.cache.keys('b1'), isEmpty, reason: 'без просьбы не качает');
    phone.cloud.download('b1');
    await phone.cloud.kick();
    expect(phone.cloud.missing('b1'), isEmpty);
    expect(phone.ready, [0, 1]);
    expect(phone.cloud.chapterOf('b1', 1)!.voiceName, 'Голос');
    expect((await phone.cache.sound('k1-0', book: 'b1'))!.data, utf8.encode('звук 1-0'));

    // Дальше сама: Mac доозвучил следующую главу.
    await mac.voice(2);
    await mac.sync();
    await phone.sync();
    expect(phone.ready, [0, 1, 2]);
  });

  test('и обратно: озвучено на телефоне — скачивает Mac', () async {
    final phone = _Device(dir, 'phone', remote);
    await phone.voice(0);
    phone.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await phone.sync();
    final mac = _Device(dir, 'mac', remote);
    await mac.sync();
    mac.cloud.download('b1');
    await mac.cloud.kick();
    expect(mac.ready, [0]);
  });

  test('скачанное помнится после перезапуска и играет без облака', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    final phone = _Device(dir, 'phone', remote);
    await phone.sync();
    phone.cloud.download('b1');
    await phone.cloud.kick();
    final again = _Device(dir, 'phone', remote);
    await again.cloud.start();
    expect(again.cloud.chapterOf('b1', 0), isNotNull);
  });

  test(
    'прослушанная глава стирается с телефона, в облаке остаётся и сама не возвращается',
    () async {
      final mac = _Device(dir, 'mac', remote);
      await mac.voice(0);
      await mac.voice(1);
      mac.cloud.offer('b1', [0, 1], voice: 'v', voiceName: 'Голос', host: 'дом');
      await mac.sync();
      final phone = _Device(dir, 'phone', remote);
      await phone.sync();
      phone.cloud.download('b1');
      await phone.cloud.kick();

      phone
        ..read = {0: 1}
        ..playing = 0;
      await phone.cloud.kick();
      expect(phone.cloud.chapterOf('b1', 0), isNotNull, reason: 'ещё открыта');
      phone.playing = 1;
      await phone.sync();
      expect(phone.cloud.chapterOf('b1', 0), isNull);
      expect(await phone.cache.keys('b1'), {'k1-0', 'k1-1'});
      expect(phone.cloud.cloudOf('b1'), hasLength(2));

      // Захотел переслушать — нажал на главу.
      phone.cloud.download('b1', chapter: 0);
      await phone.cloud.kick();
      expect(phone.cloud.chapterOf('b1', 0), isNotNull);
    },
  );

  test('«Удалять прослушанные» выключено: ничего не стирается', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    final phone = _Device(dir, 'phone', remote)..read = {0: 1};
    phone.cloud.deleteHeard = false;
    await phone.sync();
    phone.cloud.download('b1');
    await phone.cloud.kick();
    await phone.sync();
    expect(phone.cloud.chapterOf('b1', 0), isNotNull);
  });

  test('книгу удалили на другом устройстве: озвучка уходит отовсюду', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    final phone = _Device(dir, 'phone', remote);
    await phone.sync();
    phone.cloud.download('b1');
    await phone.cloud.kick();
    await phone.sync(deleted: {'b1'});
    expect(remote.files, isEmpty);
    expect(await phone.cache.keys('b1'), isEmpty);
    expect(phone.cloud.chapterOf('b1', 0), isNull);
  });

  test('«Убрать из Google Диска»: сама обратно не отправляется, пока не попросят', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    await mac.cloud.removeFromCloud('b1');
    await mac.sync();
    expect(remote.files, isEmpty);
    expect(await mac.cache.keys('b1'), isNotEmpty);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    expect(mac.cloud.cloudOf('b1'), hasLength(1));
  });

  test('«Сохранять озвучку в облако» выключили: само ничего не уходит', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    Future<void> job(String id) =>
        mac.cloud.offerJob(id, 'b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await job('1');
    mac.cloud.autoSend = false;
    await job('2');
    await mac.sync();
    expect(remote.files, isEmpty);
    mac.cloud.autoSend = true;
    await job('2');
    await mac.sync();
    expect(mac.cloud.cloudOf('b1'), hasLength(1));
  });

  test('в облаке нет места: причина видна, озвучка ждёт', () async {
    final full = _Full();
    final mac = _Device(dir, 'mac', full);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    expect(mac.cloud.problem, contains('кончилось место'));
    full.free = true;
    await mac.sync();
    expect(mac.cloud.problem, isNull);
    expect(mac.cloud.cloudOf('b1'), hasLength(1));
  });

  test('вышли из аккаунта: скачанное играет, облако забыто', () async {
    final mac = _Device(dir, 'mac', remote);
    await mac.voice(0);
    mac.cloud.offer('b1', [0], voice: 'v', voiceName: 'Голос', host: 'дом');
    await mac.sync();
    final phone = _Device(dir, 'phone', remote);
    await phone.sync();
    phone.cloud.download('b1');
    await phone.cloud.kick();
    await phone.cloud.signedOut();
    expect(phone.cloud.signedIn, isFalse);
    expect(phone.cloud.cloudOf('b1'), isEmpty);
    expect(phone.cloud.chapterOf('b1', 0), isNotNull);
  });
}

/// Приложение целиком: Mac озвучил со своим сервером, у телефона сервера нет.
void _controllers() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('lumen_cloud_app'));
  tearDown(() => dir.delete(recursive: true));

  final link = ServerLink.parse('https://voice.example.ts.net/#key=k')!;
  final book = Book(
    id: 'b1',
    title: 'Книга',
    chapters: [
      for (var i = 0; i < 2; i++)
        Chapter.fromParagraphs(
          id: 'b1/$i',
          index: i,
          title: 'Глава ${i + 1}',
          paragraphs: ['Первый абзац главы $i.', 'Второй абзац главы $i.'],
        ),
    ],
  );

  Future<(NarrationController, _Player, PhraseCache)> app(String name) async {
    final store = MemoryBookStore();
    await store.save(book);
    final player = _Player();
    final folder = Directory('${dir.path}/$name');
    final n = NarrationController(
      player: player,
      speech: _NoSpeech(),
      cacheFolder: Future.value(folder),
      cloudVoiceFile: Future.value(File('${dir.path}/$name.gz')),
    )..attachStore(store);
    addTearDown(() async {
      n.dispose();
      await n.cloudVoice.settled();
    });
    return (n, player, PhraseCache(folder));
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  final asked = <String>[];
  VoiceServer server() => VoiceServer(
    link,
    isOnline: () async => true,
    client: MockClient((request) async {
      asked.add(request.url.path);
      return http.Response.bytes(utf8.encode('звук'), 200);
    }),
  );

  /// Озвучить главы на Mac и сохранить их в облако.
  /// Без [titles] — как до того, как голос стал читать названия глав.
  Future<MemoryRemote> voiced(List<int> chapters, {bool titles = true}) async {
    final (mac, _, cache) = await app('mac');
    final from = server();
    mac.debugUseServer(from, voice: 'v', cache: cache);
    final text = await mac.voicingText(book, chapters, server: from, voice: 'v', titles: titles);
    for (final chapter in text.chapters) {
      for (final MapEntry(:key, :value) in chapter.parts.entries) {
        await cache.write(key, PhraseAudio(data: utf8.encode(value)), book: 'b1');
      }
    }
    final rows = await mac.voicingRows(book);
    expect(rows.where((r) => r.have == r.parts), hasLength(chapters.length));
    final remote = MemoryRemote();
    mac.saveToCloud(book, chapters);
    await mac.cloudVoice.synced(remote, account: 'я');
    expect(mac.cloudVoice.cloudOf('b1'), hasLength(chapters.length));
    return remote;
  }

  test('телефон без сервера играет главу, озвученную на Mac', () async {
    final remote = await voiced([0]);
    asked.clear();
    final (phone, player, _) = await app('phone');
    await phone.cloudVoice.synced(remote, account: 'я');
    phone.downloadVoiced('b1');
    await phone.cloudVoice.kick();
    phone
      ..open(book, 0)
      ..play();
    await until(() => player.played.length == 3);
    expect(player.played, ['Глава 1.', 'Первый абзац главы 0.', 'Второй абзац главы 0.']);
    expect(asked, isEmpty);
  });

  test('глава, озвученная раньше без названия, готова, сохраняется и играет', () async {
    final remote = await voiced([0], titles: false);
    final (phone, player, _) = await app('phone');
    await phone.cloudVoice.synced(remote, account: 'я');
    phone.downloadVoiced('b1');
    await phone.cloudVoice.kick();
    phone
      ..open(book, 0)
      ..play();
    await until(() => player.played.length == 2);
    expect(player.played, ['Первый абзац главы 0.', 'Второй абзац главы 0.']);
  });

  test('глава скачалась, пока голос ждал сервер: начинает сам', () async {
    final remote = await voiced([0]);
    final (phone, player, _) = await app('phone');
    phone
      ..expectBuiltIn()
      ..open(book, 0)
      ..play();
    expect(phone.state.waiting, isNotNull);
    await phone.cloudVoice.synced(remote, account: 'я');
    phone.downloadVoiced('b1');
    await until(() => player.played.isNotEmpty);
    expect(player.played.first, 'Глава 1.');
  });

  test('выбрали системный голос: запись не играет, вернули голос Lumen — играет', () async {
    final remote = await voiced([0]);
    final (phone, _, _) = await app('phone');
    await phone.cloudVoice.synced(remote, account: 'я');
    phone.downloadVoiced('b1');
    await phone.cloudVoice.kick();
    phone.open(book, 0);
    expect(phone.text!.recording, isNotNull);
    phone.useSystemVoice();
    expect(phone.text!.recording, isNull);
    phone.useLumenVoice();
    expect(phone.text!.recording, isNotNull);
  });

  test('«Очистить озвучку»: запись стёрта, книга не скачивается обратно', () async {
    final remote = await voiced([0]);
    final (phone, _, cache) = await app('phone');
    await phone.cloudVoice.synced(remote, account: 'я');
    phone.downloadVoiced('b1');
    await phone.cloudVoice.kick();
    phone.open(book, 0);
    await phone.clearBookVoice('b1');
    await phone.cloudVoice.kick();
    expect(phone.text!.recording, isNull);
    expect(await cache.keys('b1'), isEmpty);
    expect(phone.cloudVoice.missing('b1'), hasLength(1));
  });
}

/// Экран глав и окно «Синхронизация» на двух размерах и в обоих стилях.
void _screens() {
  for (final (size, light) in const [(Size(390, 1400), false), (Size(1280, 800), true)]) {
    testWidgets('озвучка с другого устройства на экране (${size.width.toInt()} px)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dir = Directory.systemTemp.createTempSync('lumen_cloud_ui');
      addTearDown(() => dir.deleteSync(recursive: true));
      final book = Book(
        id: 'b1',
        title: 'Книга',
        chapters: [for (var i = 0; i < 3; i++) Chapter(title: 'Глава ${i + 1}', text: 'Текст $i.')],
      );
      final store = MemoryBookStore();
      await store.save(book);
      final cache = PhraseCache(Directory('${dir.path}/phrases'));
      final link = ServerLink.parse('https://voice.example.ts.net/#key=k')!;
      final server = VoiceServer(
        link,
        isOnline: () async => true,
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      final prefs = MemoryPrefs()..setString('app.style', light ? 'light' : 'dark');
      final n =
          NarrationController(
              player: _Player(),
              speech: _NoSpeech(),
              cacheFolder: Future.value(cache.directory),
              prefs: prefs,
            )
            ..attachStore(store)
            ..debugUseServer(server, voice: 'v', cache: cache);
      final remote = MemoryRemote();
      Future<void> settle([Finder? wanted]) async {
        for (var i = 0; i < (wanted == null ? 10 : 200); i++) {
          if (wanted != null && wanted.evaluate().isNotEmpty) return;
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      // Другое устройство озвучило две главы из трёх.
      await tester.runAsync(() async {
        for (final chapter in [0, 1]) {
          await VoiceCloud(remote).send(
            VoicedChapter(
              book: 'b1',
              index: chapter,
              voice: 'v',
              voiceName: 'Голос',
              text: VoicedChapter.fingerprint('Текст $chapter.'),
              parts: [VoicedPart(start: 0, length: 8, spoken: 'Текст $chapter.', key: 'c$chapter')],
            ),
            stamp: 10 + chapter,
            sound: (_) async => (extension: 'mp3', bytes: List.filled(1024 * 1024, 1)),
          );
        }
        await n.cloudVoice.synced(remote, account: 'я');
      });

      await tester.pumpWidget(LumenApp(store: store, narration: n));
      await openBooks(tester);
      await tester.tap(find.bySemanticsLabel('Книга'));
      await tester.pumpAndSettle();
      expect(find.text('Скачать озвучку'), findsOneWidget);
      await tester.tap(find.text('Озвучить заранее'));
      await settle();
      expect(find.text('Озвучено на другом устройстве'), findsOneWidget);
      expect(find.textContaining('2 главы, 2 МБ'), findsOneWidget);
      expect(find.text('в облаке'), findsNWidgets(2));
      expect(
        find.textContaining('1 глава, примерно'),
        findsOneWidget,
        reason: 'готовое не озвучиваем',
      );

      await tester.tap(find.text('Скачать'));
      await settle(find.text('на устройстве'));
      await settle(find.text('Озвучка в облаке'));
      await settle();
      expect(find.text('на устройстве'), findsNWidgets(2));
      expect(find.text('Озвучка в облаке'), findsOneWidget);
      expect(n.cloudVoice.missing('b1'), isEmpty);

      await tester.tap(find.text('Убрать из облака'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Убрать'));
      await settle();
      expect(remote.files, isEmpty);
      expect(find.text('на устройстве'), findsNWidgets(2));
    });
  }
}

/// Играет фразы мгновенно и помнит, что в них было.
final class _Player implements PhrasePlayer {
  final played = <String>[];

  @override
  Duration position = Duration.zero;

  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async {
    played.add(utf8.decode(audio.data));
    return true;
  }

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

/// Устройство: свой кеш и список, общее облако. В книге `b1` главы по две фразы.
class _Device {
  _Device(Directory root, String name, this.remote)
    : cache = PhraseCache(Directory('${root.path}/$name')) {
    cloud = CloudVoice(
      cache: () async => cache,
      describe: (ask) async => VoicedChapter(
        book: ask.book,
        index: ask.chapter,
        voice: ask.voice,
        voiceName: ask.voiceName,
        text: 'текст',
        parts: [
          for (var i = 0; i < 2; i++)
            VoicedPart(start: i, length: 1, spoken: '$i', key: 'k${ask.chapter}-$i'),
        ],
      ),
      progress: (_) async => ReadingProgress(chapters: read),
      busy: (_, chapter) => chapter == playing,
      onChapter: (_, chapter) => ready.add(chapter),
      file: Future.value(File('${root.path}/$name.json')),
      prefs: MemoryPrefs(),
    );
  }

  final SyncRemote remote;
  final PhraseCache cache;
  late final CloudVoice cloud;
  final ready = <int>[];
  Map<int, double> read = {};
  int? playing;

  Future<void> voice(int chapter) async {
    for (var i = 0; i < 2; i++) {
      final sound = PhraseAudio(data: Uint8List.fromList(utf8.encode('звук $chapter-$i')));
      await cache.write('k$chapter-$i', sound, book: 'b1');
    }
  }

  Future<void> sync({Set<String> deleted = const {}}) =>
      cloud.synced(remote, account: 'я', deletedBooks: deleted);
}

final class _Full implements SyncRemote {
  final _inner = MemoryRemote();
  var free = false;

  @override
  Future<Set<String>> list() => _inner.list();
  @override
  Future<List<int>?> read(String name) => _inner.read(name);
  @override
  Future<void> write(String name, List<int> bytes) => free
      ? _inner.write(name, bytes)
      : throw const SyncRemoteException('В Google Диске кончилось место', full: true);
  @override
  Future<void> delete(String name) => _inner.delete(name);
}
