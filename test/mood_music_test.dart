import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/book_marking.dart';
import 'package:lumen/narration/music.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

Book _book(int chapters) => Book(
  id: 'b',
  title: 'Книга',
  chapters: [
    for (var i = 0; i < chapters; i++)
      Chapter.fromParagraphs(
        index: i,
        title: 'Глава $i',
        paragraphs: ['Глава $i. ${'слово ' * 800}', 'слово ' * 800],
      ),
  ],
);

http.Response _json(int status, Object data) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('Разметка книги', () {
    late MemoryPrefs prefs;
    late List<String> asked;
    late List<Duration> waited;
    late FutureOr<http.Response> Function(String first, int turn) reply;
    var allowed = true;
    setUp(() {
      prefs = MemoryPrefs();
      asked = [];
      waited = [];
      allowed = true;
      reply = (_, _) => _json(200, {
        'scenes': [
          {'from': 0, 'mood': 'tense'},
        ],
      });
    });

    BookMarking marking(Book? book) {
      final server = VoiceServer(
        ServerLink(baseUrl: Uri.parse('http://x')),
        client: MockClient((request) async {
          final first = (jsonDecode(request.body) as Map)['paragraphs'][0] as String;
          asked.add(first.substring(0, 7));
          return reply(first, asked.length);
        }),
        isOnline: () async => true,
      );
      return BookMarking(
        prefs: prefs,
        book: (_) async => book,
        server: () => server,
        allowed: () => allowed,
        pause: (time) async => waited.add(time),
      );
    }

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

    test('размечается один раз; второй раз сервер не спрашивают', () async {
      final m = marking(_book(9));
      m.add('b');
      await settle();
      expect(m.of('b')!.isReady, isTrue);
      expect(m.of('b')!.marks.map((s) => s.chapter), [for (var i = 0; i < 9; i++) i]);
      expect(asked.length, 9);
      m.add('b');
      await settle();
      expect(asked.length, 9);
      expect(prefs.getString('moodsQueue'), '');
    });

    test('первым идёт один кусок: он будит сервер', () async {
      final gate = Completer<void>();
      reply = (_, turn) async {
        if (turn == 1) await gate.future;
        return _json(200, {'scenes': <Object>[]});
      };
      marking(_book(9)).add('b');
      await settle();
      expect(asked.length, 1);
      gate.complete();
      await settle();
      expect(asked.length, 9);
    });

    test(
      'сервер просыпается: ждём, но не бесконечно, и потом продолжаем с того же места',
      () async {
        reply = (_, turn) => turn <= 2
            ? _json(503, {'error': 'Просыпается', 'code': 'waking'})
            : turn == 3
            ? _json(200, {'scenes': <Object>[]})
            : _json(503, {'error': 'Просыпается', 'code': 'waking'});
        final m = marking(_book(3));
        m.add('b');
        await settle();
        expect(waited.take(2), [const Duration(seconds: 5), const Duration(seconds: 10)]);
        expect(m.of('b')!.done, 1);
        expect(m.isMarking('b'), isFalse);
        final before = asked.length;
        expect(before, lessThan(30));
        reply = (_, _) => _json(200, {'scenes': <Object>[]});
        m.kick();
        await settle();
        expect(asked.length, before + 2);
        expect(m.of('b')!.isReady, isTrue);
      },
    );

    test('разметки на сервере нет или она выключена: не стучаться', () async {
      for (final answer in [
        _json(404, {'error': 'Нет такой страницы'}),
        _json(503, {'error': 'Не настроена', 'code': 'off'}),
        _json(503, {'error': 'Остановлено', 'code': 'paused'}),
      ]) {
        asked = [];
        reply = (_, _) => answer;
        marking(_book(3)).add('b');
        await settle();
        expect(asked.length, 1);
        expect(waited, isEmpty);
      }
    });

    test('негодный ответ: ещё раз, потом кусок остаётся без перемен', () async {
      reply = (first, _) => first.startsWith('Глава 1')
          ? _json(502, {'error': 'Не вышло', 'code': 'bad'})
          : _json(200, {
              'scenes': [
                {'from': 0, 'mood': 'joy'},
              ],
            });
      final m = marking(_book(3));
      m.add('b');
      await settle();
      expect(asked.length, 4);
      expect(m.of('b')!.isReady, isTrue);
      expect(m.of('b')!.marks.map((s) => s.chapter), [0, 2]);
    });

    test('без согласия текст не уходит; согласие запускает очередь', () async {
      allowed = false;
      final m = marking(_book(1));
      m.add('b');
      await settle();
      expect(asked, isEmpty);
      allowed = true;
      m.kick();
      await settle();
      expect(m.of('b')!.isReady, isTrue);
    });

    test('удалённая книга уходит из очереди', () async {
      final m = marking(null);
      m.add('b');
      await settle();
      expect(asked, isEmpty);
      expect(prefs.getString('moodsQueue'), '');
    });
  });

  group('Смена мелодий', () {
    testWidgets('одна стихает, пока другая входит; потом прежняя остановлена', (tester) async {
      final a = _Loop(), b = _Loop();
      final decks = MusicDecks(a, b);
      await decks.setVolume(.5);
      await decks.play('1');
      expect((a.playing, a.volume), ('1', .5));
      await decks.play('2', fade: const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 5));
      expect((a.playing, b.playing), ('1', '2'));
      expect(a.volume, closeTo(.35, .02));
      expect(b.volume, closeTo(.35, .02));
      await tester.pump(const Duration(seconds: 6));
      expect((a.playing, b.playing, b.volume), (null, '2', .5));
    });

    testWidgets('третья мелодия ждёт конца смены; пауза посреди смены тихая', (tester) async {
      final a = _Loop(), b = _Loop();
      final decks = MusicDecks(a, b);
      await decks.setVolume(.5);
      await decks.play('1');
      const fade = Duration(seconds: 2);
      await decks.play('2', fade: fade);
      await tester.pump(const Duration(seconds: 1));
      await decks.play('3', fade: fade);
      expect(a.playing, '1');
      await tester.pump(const Duration(seconds: 2));
      expect((a.playing, b.playing), ('3', '2'));
      await decks.pause();
      expect((a.playing, b.playing), (null, null));
      await tester.pump(const Duration(seconds: 5));
      expect((a.playing, b.playing), (null, null));
    });

    testWidgets('музыки не слышно: меняется сразу', (tester) async {
      final a = _Loop(), b = _Loop();
      final decks = MusicDecks(a, b);
      await decks.play('1');
      await decks.play('2', fade: const Duration(seconds: 10));
      expect((a.playing, b.playing), (null, '2'));
    });
  });

  test('у каждого настроения хватает мелодий, у книги они постоянны и чередуются', () {
    for (final mood in Mood.values) {
      final four = [for (var i = 0; i < 4; i++) MusicTrack.forScene(mood, book: 'b', turn: i)];
      expect(four.toSet().length, greaterThanOrEqualTo(3), reason: mood.title);
      expect(four[0], isNot(four[1]));
      expect(four[0], MusicTrack.forScene(mood, book: 'b'));
    }
    expect(MusicTrack.picks.length, 8);
  });

  testWidgets('музыка идёт за местом чтения; мелодия, выбранная рукой, не меняется', (
    tester,
  ) async {
    final music = _Loop();
    final prefs = MemoryPrefs()
      ..setString('moods.b', '1;4/4;0.0c,2.0h')
      ..setBool('reader.music', true);
    final n = NarrationController(
      player: _NoPlayer(),
      speech: _NoSpeech(),
      music: music,
      prefs: prefs,
    );
    addTearDown(n.dispose);
    final book = _book(4);
    n.readingAt(book, 0, null);
    n.setReading(true);
    await tester.pump(const Duration(seconds: 3));
    expect(n.track, isNull);
    expect(n.mood, Mood.calm);
    expect(music.playing, n.playingTrack.asset);
    expect(n.musicNote, contains('спокойно'));

    n.readingAt(book, 2, const ChapterPlace(item: 1));
    expect(n.mood, Mood.scary);
    expect(MusicTrack.values.firstWhere((t) => t.asset == music.playing).mood, Mood.scary);

    n.setTrack(MusicTrack.harp);
    n.readingAt(book, 0, null);
    expect(music.playing, MusicTrack.harp.asset);
    expect(n.musicNote, isNull);
    n.setTrack(null);
    n.reloadPrefs();
    expect(n.track, isNull);
    n.setReading(false);
    await tester.pump(const Duration(seconds: 3));
    expect(music.playing, isNull);
  });
}

final class _Loop implements LoopSound {
  String? playing;
  double volume = 0;
  @override
  Future<void> play(String source, {bool asset = true, Duration fade = Duration.zero}) async =>
      playing = source;
  @override
  Future<void> pause() async => playing = null;
  @override
  Future<void> setVolume(double volume) async => this.volume = volume;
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
