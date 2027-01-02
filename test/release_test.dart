import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show Size, Offset;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/app.dart';
import 'package:lumen/app_links.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';

/// То, что требуют App Store и Google Play (docs/RELEASE.md).
void main() {
  test('версия в приложении та же, что уходит в магазины', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersion+'));
  });

  test('Android: у иконок обоих стилей есть картинки во всех размерах', () {
    const res = 'android/app/src/main/res';
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      for (final icon in ['ic_launcher', 'ic_launcher_light']) {
        for (final file in [
          'drawable-$density/${icon}_background.png',
          'drawable-$density/${icon}_foreground.png',
          'mipmap-$density/$icon.png',
        ]) {
          expect(File('$res/$file').existsSync(), isTrue, reason: file);
        }
      }
    }
  });

  const book = Book(
    id: 'b1',
    title: 'Повесть',
    chapters: [Chapter(title: 'Глава 1', text: 'Был тёплый вечер. Море молчало.')],
  );

  /// Приложение с сервером голоса, которому ещё ничего не отправляли.
  Future<({NarrationController n, List<Uri> asked, MemoryPrefs prefs})> open(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final asked = <Uri>[];
    final prefs = MemoryPrefs();
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((request) async {
        // Списки готовых книг и фигурок: текста пользователя в запросе нет.
        if (!{'/v1/catalog', '/v1/figures'}.contains(request.url.path)) asked.add(request.url);
        return http.Response('{}', 404);
      }),
    );
    final folder = Directory.systemTemp.createTempSync('lumen-consent');
    addTearDown(() => folder.deleteSync(recursive: true));
    final n = NarrationController(
      player: _NoPlayer(),
      speech: _LongSpeech(),
      prefs: prefs,
      asksConsent: true,
    )..debugUseServer(server, voice: 'h', cache: PhraseCache(folder));
    addTearDown(n.dispose);
    await tester.pumpWidget(LumenApp(narration: n));
    n
      ..open(book, 0)
      ..play();
    await tester.pumpAndSettle();
    return (n: n, asked: asked, prefs: prefs);
  }

  testWidgets('текст не уходит серверу, пока человек не согласился', (tester) async {
    final app = await open(tester);
    expect(find.text('Голос Lumen — это нейросеть'), findsOneWidget);
    expect(app.asked, isEmpty);
    expect(app.n.state.playing, isFalse);

    // Окно закрыли без ответа: ничего не меняется, в следующий раз спросит снова.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(app.asked, isEmpty);
    expect(app.n.state.playing, isFalse);
    app.n.play();
    await tester.pumpAndSettle();
    expect(find.text('Голос Lumen — это нейросеть'), findsOneWidget);
  });

  testWidgets('отказ: читает системный голос, сервер не тронут', (tester) async {
    final app = await open(tester);
    await tester.tap(find.text('Читать системным голосом'));
    await tester.pump(const Duration(seconds: 1));
    expect(app.n.state.playing, isTrue);
    expect(app.n.systemOnly, isTrue);
    expect(app.asked, isEmpty);
  });

  testWidgets('согласие: голос начинает сразу и больше не спрашивает', (tester) async {
    final app = await open(tester);
    await tester.tap(find.text('Согласен, слушать'));
    await tester.pump();
    expect(app.n.state.playing, isTrue);
    expect(app.prefs.getBool('voice.textConsent'), isTrue);
    app.n
      ..pause()
      ..play();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Голос Lumen — это нейросеть'), findsNothing);
    app.n.pause();
  });

  testWidgets('первый запуск: спрашивает, пока голос Lumen ещё не ответил', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final folder = Directory.systemTemp.createTempSync('lumen-consent');
    addTearDown(() => folder.deleteSync(recursive: true));
    final n = NarrationController(
      player: _NoPlayer(),
      speech: _LongSpeech(),
      cacheFolder: Future.value(folder),
      asksConsent: true,
    )..expectBuiltIn();
    addTearDown(n.dispose);
    await tester.pumpWidget(LumenApp(narration: n));
    n
      ..open(book, 0)
      ..play();
    await tester.pumpAndSettle();
    expect(find.text('Голос Lumen — это нейросеть'), findsOneWidget);
    expect(n.state.playing, isFalse);

    await tester.tap(find.text('Согласен, слушать'));
    await tester.pump(const Duration(seconds: 1));
    expect(n.waitingText, 'Жду голос Lumen, начнёт сам');
    n.pause();
  });

  testWidgets('с системного голоса на голос Lumen посреди чтения — тоже с вопросом', (
    tester,
  ) async {
    final app = await open(tester);
    await tester.tap(find.text('Читать системным голосом'));
    await tester.pump(const Duration(seconds: 1));
    app.n.useLumenVoice();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Голос Lumen — это нейросеть'), findsOneWidget);
    expect(app.n.state.playing, isFalse);
    expect(app.asked, isEmpty);
  });
}

final class _NoPlayer implements PhrasePlayer {
  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async =>
      true;
  @override
  Duration get position => Duration.zero;
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}

final class _LongSpeech implements SystemSpeech {
  var _speaking = Completer<bool>();

  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) => _speaking.future;
  @override
  Future<void> stop() async {
    if (!_speaking.isCompleted) _speaking.complete(false);
    _speaking = Completer<bool>();
  }
}
