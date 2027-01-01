import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/music.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen/reading/reading_timer.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

void main() {
  test('каждая дорожка есть в приложении и описана в лицензиях, лишних файлов нет', () {
    final licenses = File('assets/music/LICENSES.txt').readAsStringSync();
    for (final track in MusicTrack.values) {
      expect(File(track.asset).existsSync(), isTrue, reason: track.asset);
      expect(licenses, contains('${track.title} (${track.id}.mp3)'));
    }
    final files = Directory('assets/music').listSync().where((f) => f.path.endsWith('.mp3'));
    expect(files.length, MusicTrack.values.length);
  });

  testWidgets('таймер ждёт, пока страниц не видно, и продлевается', (tester) async {
    var done = 0;
    final timer = ReadingTimer(onDone: () => done++);
    addTearDown(timer.dispose);
    timer.start(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 4));
    expect(timer.leftText, '6 мин');
    timer.away = true;
    await tester.pump(const Duration(hours: 1));
    expect(timer.leftText, '6 мин');
    timer.away = false;
    await tester.pump(const Duration(minutes: 6));
    expect(done, 1);
    expect(timer.isUp, isTrue);
    expect(timer.finished, const Duration(minutes: 10));

    timer.extend();
    expect(timer.isUp, isFalse);
    await tester.pump(const Duration(minutes: 10));
    expect(done, 2);
    expect(timer.finished, const Duration(minutes: 20));
    timer.stop();
    expect(timer.isUp, isFalse);
    expect(timer.left, isNull);
  });

  testWidgets('чтение страницами: таймер с музыкой, конец, «Ещё 10 мин», выход', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final music = _Loop();
    final prefs = MemoryPrefs();
    final n = NarrationController(
      player: _NoPlayer(),
      speech: _NoSpeech(),
      music: music,
      prefs: prefs,
    );
    addTearDown(n.dispose);
    final store = MemoryBookStore();
    await store.save(
      const Book(
        id: 'b1',
        title: 'Тихая ночь',
        chapters: [Chapter(title: 'Глава 1', text: 'Был тёплый вечер. Море молчало.')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store, narration: n));
    await openBooks(tester);
    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    expect(music.playing, isNull);

    final middle = tester.view.physicalSize.center(Offset.zero) / 3;
    await tester.tapAt(middle);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Таймер'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 мин'));
    await tester.tap(find.text('Музыка при чтении'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Арфа'));
    await tester.pump(const Duration(seconds: 2));
    expect(music.playing, MusicTrack.harp.asset);
    expect(music.volume, closeTo(.3, .01));
    expect(prefs.getBool('reader.music'), isTrue);
    // Музыка под голосом — отдельный выключатель.
    expect(n.mix.musicOn, isFalse);

    // Свернули: музыка и таймер ждут.
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(minutes: 30));
    expect(music.playing, isNull);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 2));
    expect(music.playing, MusicTrack.harp.asset);
    expect(find.textContaining('Время вышло'), findsNothing);

    // Время вышло: музыка стихает постепенно, снизу карточка.
    await tester.pump(const Duration(minutes: 10));
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Время вышло: 10 мин чтения'), findsOneWidget);
    expect(music.playing, isNotNull);
    expect(music.volume, inExclusiveRange(.02, .28));
    await tester.pump(const Duration(seconds: 10));
    expect(music.playing, isNull);

    await tester.tap(find.text('Ещё 10 мин'));
    await tester.pump(const Duration(seconds: 2));
    expect(music.playing, MusicTrack.harp.asset);
    await tester.pump(const Duration(minutes: 10));
    expect(find.text('Время вышло: 20 мин чтения'), findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Время вышло'), findsNothing);
    expect(music.playing, isNull);

    // Снова включили таймер — музыка вернулась; закрыли книгу — замолчала.
    await tester.tap(find.bySemanticsLabel('Таймер'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20 мин'));
    await tester.pump(const Duration(seconds: 2));
    expect(music.playing, isNotNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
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
