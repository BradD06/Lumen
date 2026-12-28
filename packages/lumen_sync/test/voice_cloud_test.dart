import 'package:lumen_sync/lumen_sync.dart';
import 'package:test/test.dart';

void main() {
  late MemoryRemote remote;
  late VoiceCloud cloud;
  final audio = <String, List<int>>{
    'a': List.filled(40, 1),
    'b': List.filled(70, 2),
    'c': List.filled(20, 3),
  };
  VoicedChapter chapter({String voice = 'v', String book = 'b-1'}) => VoicedChapter(
    book: book,
    index: 2,
    voice: voice,
    voiceName: 'Голос',
    text: VoicedChapter.fingerprint('Раз. Два.'),
    parts: const [
      VoicedPart(start: 0, length: 4, spoken: 'Раз.', key: 'a'),
      VoicedPart(start: 5, length: 4, spoken: 'Два.', key: 'b'),
      VoicedPart(start: 9, length: 1, spoken: 'Раз.', key: 'a'),
      VoicedPart(start: 10, length: 1, spoken: 'Три', key: 'c'),
    ],
  );
  Future<VoiceSound?> sound(String key) async => (extension: 'mp3', bytes: audio[key]!);

  setUp(() {
    remote = MemoryRemote();
    cloud = VoiceCloud(remote, pieceSize: 100);
  });

  test('глава уходит частями и приходит целой', () async {
    final sent = await cloud.send(chapter(), stamp: 7, sound: sound);
    expect(sent!.bytes, 130, reason: 'одинаковая фраза хранится один раз');
    final seen = VoiceCloud.chapters(await remote.list()).single;
    expect((seen.book, seen.chapter, seen.stamp, seen.bytes), ('b-1', 2, 7, 130));
    expect(seen.voice, VoiceCloud.voiceMark('v'));

    final got = <String, List<int>>{};
    final came = await cloud.receive(
      seen,
      has: (key) async => got.containsKey(key),
      save: (key, sound) async => got[key] = sound.bytes,
    );
    expect(got, audio);
    expect(came!.voiceName, 'Голос');
    expect(came.parts.map((p) => (p.start, p.key)), [(0, 'a'), (5, 'b'), (9, 'a'), (10, 'c')]);
  });

  test('отправка оборвалась: главы ещё не видно, потом досылается только остаток', () async {
    var calls = 0;
    final first = await cloud.send(chapter(), stamp: 7, sound: sound, go: () => calls++ < 1);
    expect(first, isNull);
    expect(VoiceCloud.chapters(await remote.list()), isEmpty);
    expect(await cloud.send(chapter(), stamp: 7, sound: sound), isNotNull);
    expect(remote.writes.values, everyElement(1));
  });

  test('загрузка оборвалась: второй раз скачиваются только недостающие части', () async {
    await cloud.send(chapter(), stamp: 7, sound: sound);
    final got = <String, List<int>>{'a': audio['a']!};
    final counting = _Counting(remote);
    await VoiceCloud(counting, pieceSize: 100).receive(
      VoiceCloud.chapters(await remote.list()).single,
      has: (key) async => got.containsKey(key),
      save: (key, sound) async => got[key] = sound.bytes,
    );
    expect(got.keys, containsAll(['a', 'b', 'c']));
    expect(counting.reads, 2, reason: 'список главы и кусок с b и c');
    counting.reads = 0;
    await VoiceCloud(counting, pieceSize: 100).receive(
      VoiceCloud.chapters(await remote.list()).single,
      has: (key) async => true,
      save: (key, sound) async {},
    );
    expect(counting.reads, 1);
  });

  test('фразы на устройстве нет: глава не отправляется', () async {
    expect(await cloud.send(chapter(), stamp: 7, sound: (_) async => null), isNull);
    expect(VoiceCloud.chapters(await remote.list()), isEmpty);
  });

  test('глава другим голосом заменяет прежнюю', () async {
    await cloud.send(chapter(), stamp: 7, sound: sound);
    await cloud.send(chapter(voice: 'w'), stamp: 9, sound: sound);
    expect(VoiceCloud.chapters(await remote.list()).single.stamp, 9);
    expect((await remote.list()).where((n) => n.contains('-7')), isEmpty);
  });

  test('убрать книгу: чужие файлы остаются', () async {
    await remote.write('state.gz', [1]);
    await cloud.send(chapter(), stamp: 7, sound: sound);
    await cloud.send(chapter(book: 'b-1-2'), stamp: 8, sound: sound);
    await cloud.deleteBook('b-1');
    expect(VoiceCloud.chapters(await remote.list()).single.book, 'b-1-2');
    expect(await remote.list(), contains('state.gz'));
  });

  test('брошенные куски старше суток убираются', () async {
    await remote.write(VoiceCloud.pieceName('b-1', 2, 1000, 0), [1]);
    const day = 24 * 3600 * 1000;
    await cloud.clean(now: 1000 + day ~/ 2);
    expect(remote.files, hasLength(1));
    await cloud.clean(now: 1000 + 2 * day);
    expect(remote.files, isEmpty);
  });
}

final class _Counting implements SyncRemote {
  _Counting(this.inner);

  final SyncRemote inner;
  var reads = 0;

  @override
  Future<Set<String>> list() => inner.list();
  @override
  Future<List<int>?> read(String name) {
    reads++;
    return inner.read(name);
  }

  @override
  Future<void> write(String name, List<int> bytes) => inner.write(name, bytes);
  @override
  Future<void> delete(String name) => inner.delete(name);
}
