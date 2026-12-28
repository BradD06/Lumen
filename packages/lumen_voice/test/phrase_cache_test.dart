import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('lumen_cache'));
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('второй раз фраза берётся из кеша', () async {
    var fetches = 0;
    final cache = PhraseCache(dir);
    Future<Uint8List> fetch() async {
      fetches++;
      return Uint8List.fromList([1, 2, 3]);
    }

    final first = await cache.audio('k', 'текст', fetch);
    final second = await PhraseCache(dir).audio('k', 'текст', fetch);
    expect(fetches, 1);
    expect(second.data, first.data);
    expect(await cache.has('k'), isTrue);
    expect(File('${dir.path}/k.mp3').existsSync(), isTrue);
  });

  test('одна загрузка на фразу, даже если её просят дважды', () async {
    var fetches = 0;
    final gate = Completer<Uint8List>();
    final cache = PhraseCache(dir);
    Future<Uint8List> fetch() {
      fetches++;
      return gate.future;
    }

    final a = cache.audio('k', 'т', fetch);
    final b = cache.audio('k', 'т', fetch);
    gate.complete(Uint8List.fromList([9]));
    expect((await a).data, [9]);
    expect((await b).data, [9]);
    expect(fetches, 1);
  });

  test('время слов хранится рядом со звуком', () async {
    final cache = PhraseCache(
      dir,
      align: (text, _) => const [SpeechWord(location: 0, length: 3, time: 0.5)],
    );
    await cache.audio('k', 'раз', () async => Uint8List.fromList([1]));
    final read = await PhraseCache(dir, align: (_, _) => null).read('k', 'раз');
    expect(read!.words, const [SpeechWord(location: 0, length: 3, time: 0.5)]);
  });

  test('«Очистить кеш» и размер', () async {
    final cache = PhraseCache(dir);
    await cache.write('a', PhraseAudio(data: Uint8List(100)));
    expect(await cache.size(), 100);
    await cache.clear();
    expect(await cache.size(), 0);
    expect(await cache.has('a'), isFalse);
  });

  test('старые фразы удаляются, когда кеш перерос предел', () async {
    final cache = PhraseCache(dir, limit: 250);
    for (final key in ['old', 'mid', 'new']) {
      await cache.write(key, PhraseAudio(data: Uint8List(100)));
    }
    File('${dir.path}/old.mp3').setLastModifiedSync(DateTime(2020));
    File('${dir.path}/mid.mp3').setLastModifiedSync(DateTime(2021));
    await cache.trim();
    expect(await cache.has('old'), isFalse);
    expect(await cache.has('new'), isTrue);
    expect(await cache.size(), lessThanOrEqualTo(250));
  });

  test('wav ложится с расширением wav', () async {
    final cache = PhraseCache(dir);
    final wav = Uint8List.fromList('RIFF\x00\x00\x00\x00WAVE'.codeUnits);
    await cache.write('w', PhraseAudio(data: wav));
    expect(File('${dir.path}/w.wav').existsSync(), isTrue);
  });

  test('фразы книги в своей папке, «Очистить озвучку» стирает только их', () async {
    final cache = PhraseCache(dir);
    Future<Uint8List> fetch() async => Uint8List(10);
    await cache.audio('a', 'раз', fetch, book: 'book/1');
    await cache.audio('b', 'два', fetch, book: 'other');
    expect(await cache.size(book: 'book/1'), 10);
    expect(await cache.size(), 20);
    expect(await cache.has('a', book: 'book/1'), isTrue);
    await cache.clearBook('book/1');
    expect(await cache.has('a', book: 'book/1'), isFalse);
    expect(await cache.has('b', book: 'other'), isTrue);
    expect(await cache.size(), 10);
  });

  test('фраза из общей папки (до папок по книгам) находится и для книги', () async {
    final cache = PhraseCache(dir);
    await cache.write('old', PhraseAudio(data: Uint8List.fromList([7])));
    var fetches = 0;
    final audio = await cache.audio('old', 'т', () async {
      fetches++;
      return Uint8List(1);
    }, book: 'b');
    expect(fetches, 0);
    expect(audio.data, [7]);
  });

  test('предел кеша считает и папки книг', () async {
    final cache = PhraseCache(dir, limit: 150);
    await cache.write('x', PhraseAudio(data: Uint8List(100)), book: 'b');
    await cache.write('y', PhraseAudio(data: Uint8List(100)), book: 'c');
    File('${dir.path}/books/b/x.mp3').setLastModifiedSync(DateTime(2020));
    await cache.trim();
    expect(await cache.has('x', book: 'b'), isFalse);
    expect(await cache.has('y', book: 'c'), isTrue);
  });

  test('книга с меткой не вытесняется и после перезапуска, пока метку не сняли', () async {
    final cache = PhraseCache(dir, limit: 50);
    await cache.write('x', PhraseAudio(data: Uint8List(100)), book: 'b');
    await cache.keep('b', true);
    await PhraseCache(dir, limit: 50).trim();
    expect(await cache.has('x', book: 'b'), isTrue);
    expect(await cache.keys('b'), {'x'});
    await cache.keep('b', false);
    await cache.trim();
    expect(await cache.has('x', book: 'b'), isFalse);
  });

  test('звук без разбора слов и удаление отдельных фраз', () async {
    final cache = PhraseCache(dir, align: (_, _) => fail('слова не нужны'));
    await cache.write('x', PhraseAudio(data: Uint8List.fromList([5])), book: 'b');
    await cache.write(
      'y',
      PhraseAudio(data: Uint8List(1), words: const []),
      book: 'b',
    );
    expect((await cache.sound('x', book: 'b'))!.data, [5]);
    expect(await cache.sound('нет', book: 'b'), isNull);
    await cache.remove('b', {'x', 'y'});
    expect(await cache.keys('b'), isEmpty);
    expect(await cache.size(), 0);
  });
}
