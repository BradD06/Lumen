import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/narration/narration_scope.dart';
import 'package:lumen/screens/server_card.dart';
import 'package:lumen/screens/voices_screen.dart';
import 'package:lumen/theme/graphite.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

/// Озвучка, подключённая к поддельному серверу с тремя голосами.
Future<NarrationController> connected(WidgetTester tester) async {
  final folder = (await tester.runAsync(() => Directory.systemTemp.createTemp('voices')))!;
  final n = NarrationController(
    player: _NoPlayer(),
    speech: _NoSpeech(),
    cacheFolder: Future.value(folder),
  );
  final client = MockClient(
    (_) async => http.Response(
      jsonEncode({
        'voices': [
          {'id': 'a', 'name': 'Тёплый баритон', 'about': 'Мягкий и спокойный'},
          {'id': 'b', 'name': 'Глубокий бас', 'about': 'Низкий и весомый'},
          {'id': 'c', 'name': 'Ночной рассказчик', 'custom': true, 'about': 'Мужской, низкий'},
        ],
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  );
  VoiceErrorOrNull? error = const _Pending();
  http.runWithClient(
    () => n.connect('https://voice.example.ts.net/#key=k').then((e) => error = e),
    () => client,
  );
  for (var i = 0; i < 20 && error is _Pending; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(error, isNull);
  return n;
}

Widget app(NarrationController n) => MaterialApp(
  theme: Graphite.theme(),
  home: NarrationScope(
    controller: n,
    child: const Scaffold(body: VoicesScreen()),
  ),
);

typedef VoiceErrorOrNull = Object;

final class _Pending {
  const _Pending();
}

void main() {
  testWidgets('карточки, сердечко и «Избранное», выбор диктора', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final n = await connected(tester);
    await tester.pumpWidget(app(n));
    await tester.pump();

    // Голос и в карточке сверху, и в списке.
    expect(find.byKey(const ValueKey('record-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('voice-b')), findsOneWidget);
    expect(find.text('Низкий и весомый'), findsNWidgets(2));
    expect(find.byKey(const Key('create-voice-card')), findsOneWidget);
    expect(find.text('ЧИТАЕТ КНИГИ'), findsOneWidget);
    expect(n.voiceId, 'a');

    await tester.tap(find.text('Избранное'));
    await tester.pump();
    expect(find.text('Здесь будут голоса с сердечком.'), findsOneWidget);
    await tester.tap(find.text('Все'));
    await tester.pump();

    final row = find.byKey(const ValueKey('voice-b'));
    await tester.tap(find.descendant(of: row, matching: find.byTooltip('В избранное')));
    await tester.pump();
    expect(n.favoriteVoices, {'b'});
    await tester.tap(find.text('Избранное'));
    await tester.pump();
    expect(find.byKey(const ValueKey('voice-a')), findsNothing);
    expect(find.byKey(const ValueKey('voice-b')), findsOneWidget);

    await tester.tap(find.descendant(of: row, matching: find.text('Глубокий бас')));
    await tester.pump();
    expect(n.voiceId, 'b');
    expect(n.recentVoices.first, 'b');
    await tester.tap(find.text('Недавние'));
    await tester.pump();
    expect(find.byKey(const ValueKey('voice-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('voice-c')), findsNothing);

    // Свой голос можно убрать, голос сервера — нет.
    await tester.tap(find.text('Все'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('voice-c')),
        matching: find.byTooltip('Убрать голос'),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.byTooltip('Убрать голос')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    n.dispose();
  });

  testWidgets('домашний и удалённый сервер: переключение и вход в последний', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final folder = (await tester.runAsync(() => Directory.systemTemp.createTemp('servers')))!;
    final secrets = MemorySecretStore();
    NarrationController make() => NarrationController(
      player: _NoPlayer(),
      speech: _NoSpeech(),
      secrets: secrets,
      cacheFolder: Future.value(folder),
    );
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'voices': [
            {'id': 'a', 'name': 'Тёплый баритон'},
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    Future<void> run(Future<Object?> Function() action) async {
      var done = false;
      http.runWithClient(() => action().whenComplete(() => done = true), () => client);
      for (var i = 0; i < 50 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(done, isTrue);
    }

    final n = make();
    await run(() => n.connect('https://lumen-pc.example.ts.net/#key=h'));
    await run(() => n.connect('https://lumen-voice.example.workers.dev/#key=r'));
    expect(n.savedServers.map((s) => s.name), ['Домашний', 'Удалённый']);
    expect(n.serverLink!.baseUrl.host, 'lumen-voice.example.workers.dev');

    await tester.pumpWidget(
      MaterialApp(
        theme: Graphite.theme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: n,
              builder: (context, _) => ServerCard(narration: n),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Домашний'), findsOneWidget);
    expect(find.text('Удалённый'), findsOneWidget);
    expect(find.text('Подключён'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Удалённый')), isSemantics(isSelected: true));

    // Переключиться на домашний: он становится нынешним и запоминается.
    await run(() => n.switchTo(n.savedServers.first));
    await tester.pump();
    expect(n.serverLink!.key, 'h');
    expect(tester.getSemantics(find.bySemanticsLabel('Домашний')), isSemantics(isSelected: true));

    // Новый запуск приложения — сам подключается к домашнему, оба сервера в списке.
    final again = make();
    await run(() => again.start());
    expect(again.serverLink!.baseUrl.host, 'lumen-pc.example.ts.net');
    expect(again.serverState, ServerState.connected);
    expect(again.savedServers, hasLength(2));

    await tester.pumpWidget(const SizedBox());
    n.dispose();
    again.dispose();
  });

  testWidgets('сервер просыпается: ссылка сохраняется, голоса приходят, когда он ответит', (
    tester,
  ) async {
    final folder = (await tester.runAsync(() => Directory.systemTemp.createTemp('voices')))!;
    final n = NarrationController(
      player: _NoPlayer(),
      speech: _NoSpeech(),
      cacheFolder: Future.value(folder),
    );
    var awake = false;
    final client = MockClient(
      (_) async => awake
          ? http.Response(
              jsonEncode({
                'voices': [
                  {'id': 'a', 'name': 'Тёплый баритон'},
                ],
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )
          : http.Response('{"error":"waking up"}', 503),
    );
    VoiceErrorOrNull? error = const _Pending();
    http.runWithClient(
      () => n.connect('https://voice.example.workers.dev/#key=k').then((e) => error = e),
      () => client,
    );
    for (var i = 0; i < 20 && error is _Pending; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(error, isNull);
    expect(n.serverLink, isNotNull);
    expect(n.serverState, ServerState.notResponding);
    expect(n.voices, isEmpty);

    awake = true;
    await tester.pump(NarrationController.voicesRetry);
    for (var i = 0; i < 20 && n.voices.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(n.voices.map((v) => v.id), ['a']);
    expect(n.serverState, ServerState.connected);
    n.dispose();
  });
}

final class _NoPlayer implements PhrasePlayer, VoiceVolume {
  @override
  Future<void> setVolume(double volume) async {}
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

final class _NoSpeech implements SystemSpeech, VoiceVolume {
  @override
  Future<void> setVolume(double volume) async {}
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
