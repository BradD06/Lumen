import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/screens/voice_design_sheet.dart';
import 'package:lumen/theme/graphite.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<void> show(WidgetTester tester, NarrationController narration, VoiceServer server) =>
      tester.pumpWidget(
        MaterialApp(
          theme: Graphite.theme(),
          home: Scaffold(
            body: VoiceDesignFlow(
              narration: narration,
              server: server,
              pollEvery: const Duration(milliseconds: 100),
            ),
          ),
        ),
      );

  testWidgets('описание → три варианта → оставленный голос становится диктором', (tester) async {
    var polls = 0;
    String? described;
    String? keptName;
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '/v1/voices/design') {
          return json({'available': true, 'job': null, 'max_description': 500});
        }
        if (request.method == 'POST' && path == '/v1/voices/design') {
          described = (jsonDecode(request.body) as Map)['description'] as String;
          return json({'job': 'j1', 'state': 'working', 'step': 'Запускаю модель'}, 202);
        }
        if (path == '/v1/voices/design/j1') {
          polls++;
          return polls < 2
              ? json({
                  'job': 'j1',
                  'state': 'working',
                  'step': 'Делаю',
                  'variants': [1],
                })
              : json({
                  'job': 'j1',
                  'state': 'ready',
                  'variants': [1, 2, 3],
                  'description': described,
                });
        }
        if (request.method == 'POST' && path == '/v1/voices/design/j1/2') {
          keptName = (jsonDecode(request.body) as Map)['name'] as String;
          return json({
            'voice': {'id': 'c', 'name': keptName, 'custom': true},
          });
        }
        return json({'error': 'нет'}, 404);
      }),
    );
    final narration = NarrationController(player: _NoPlayer(), speech: _NoSpeech());
    await show(tester, narration, server);
    await tester.pumpAndSettle();

    expect(find.text('Создать'), findsOneWidget);
    await tester.tap(find.text('+ мужской'));
    await tester.tap(find.text('+ низкий'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byKey(const Key('design-description'))).controller!.text,
      'Мужской, низкий',
    );
    await tester.enterText(find.byKey(const Key('design-name')), 'Ночной рассказчик');
    await tester.tap(find.text('Создать'));
    await tester.pump();
    expect(described, 'Мужской, низкий');
    expect(find.textContaining('Запускаю модель'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('1 из 3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('Вариант 3'), findsOneWidget);

    await tester.tap(find.text('Вариант 2'));
    await tester.pump();
    await tester.tap(find.text('Оставить голос'));
    await tester.pumpAndSettle();
    expect(keptName, 'Ночной рассказчик');
    expect(narration.voiceId, 'c');
    narration.dispose();
  });

  testWidgets('«Шаблон» заполняет описание, написанное заменяет только с согласия', (tester) async {
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((_) async => json({'available': true, 'job': null})),
    );
    final narration = NarrationController(player: _NoPlayer(), speech: _NoSpeech());
    await show(tester, narration, server);
    await tester.pumpAndSettle();
    String text() =>
        tester.widget<TextField>(find.byKey(const Key('design-description'))).controller!.text;

    await tester.tap(find.text('Шаблон'));
    await tester.pumpAndSettle();
    expect(text(), designTemplate);

    await tester.enterText(find.byKey(const Key('design-description')), 'Своё');
    await tester.tap(find.text('Шаблон'));
    await tester.pumpAndSettle();
    expect(find.text('Заменить описание шаблоном?'), findsOneWidget);
    await tester.tap(find.text('Заменить'));
    await tester.pumpAndSettle();
    expect(text(), designTemplate);
    narration.dispose();
  });

  test('время и плавный прогресс от сервера', () {
    final job = DesignJob.fromJson({
      'job': 'j',
      'state': 'working',
      'variants': <int>[],
      'elapsed': 100,
      'left': 118,
      'progress': 0.41,
    })!;
    expect(job.progress, 0.41);
    expect(designTime(job), 'Идёт 1:40 · осталось около 2 мин');
    final old = DesignJob.fromJson({'job': 'j', 'state': 'working'})!;
    expect(old.progress, isNull);
    expect(designTime(old), isNull);
  });

  testWidgets('старый сервер: окно говорит, что его нужно обновить', (tester) async {
    final server = VoiceServer(
      ServerLink.parse('https://voice.example.ts.net/#key=k')!,
      client: MockClient((_) async => json({'error': 'Нет такой страницы'}, 404)),
    );
    final narration = NarrationController(player: _NoPlayer(), speech: _NoSpeech());
    await show(tester, narration, server);
    await tester.pumpAndSettle();
    expect(find.textContaining('Обновите'), findsOneWidget);
    expect(find.text('Создать'), findsNothing);
    narration.dispose();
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
