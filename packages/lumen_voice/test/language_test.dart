import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

void main() {
  test('язык текста', () {
    expect(
      detectLanguage('Аграрная революция была одним из самых спорных событий в истории.'),
      'ru',
    );
    expect(
      detectLanguage('The agricultural revolution was one of the most controversial events.'),
      'en',
    );
    expect(detectLanguage('Ще не вмерла України і слава, і воля, ще нам, браття молодії.'), 'uk');
    expect(detectLanguage('Die Katze ist nicht in dem Haus und der Hund schläft.'), 'de');
    expect(detectLanguage("Le chat est dans la maison et il ne veut pas sortir."), 'fr');
    expect(detectLanguage('Nie wiem, jak to jest, ale on był w domu i się śmiał.'), 'pl');
    expect(detectLanguage('今日はいい天気ですね。'), 'ja');
    expect(detectLanguage('今天天气很好。'), 'zh');
    expect(detectLanguage('안녕하세요 반갑습니다'), 'ko');
    expect(detectLanguage('12345 !!!'), isNull);
  });

  test('язык главы по её частям', () {
    final parts = SpeechText.parts([
      const SpeechBlock(
        text: 'The agricultural revolution was one of the most controversial events in history.',
        start: 0,
      ),
    ]);
    expect(SpeechText.language(parts), 'en');
  });

  test('языки, которые знает голос сервера', () {
    expect(VoiceLanguages.supports('ru'), isTrue);
    expect(VoiceLanguages.supports('en-US'), isTrue);
    expect(VoiceLanguages.supports(null), isTrue);
    expect(VoiceLanguages.supports('uk'), isFalse);
    expect(VoiceLanguages.supports('pl'), isFalse);
    expect(VoiceLanguages.code('EN-gb'), 'en');
    expect(VoiceLanguages.code('?'), isNull);
  });

  test('украинский читает сервер, который его назвал, а старый сервер — нет', () async {
    final ukrainian = NarrationText(id: 'b/0', text: 'Ще не вмерла України і слава, і воля.');
    final russian = NarrationText(id: 'b/1', text: 'Привет, как дела?');
    expect(ukrainian.language, 'uk');

    VoiceServer server(Map<String, Object> answer) => VoiceServer(
      ServerLink.parse('https://voice.example/#key=k')!,
      client: MockClient((_) async => http.Response(jsonEncode(answer), 200)),
    );
    final old = server({'voices': <Object>[]});
    await old.voices();
    expect(ukrainian.readableBy(old), isFalse);
    expect(russian.readableBy(old), isTrue);

    final fresh = server({
      'voices': <Object>[],
      'languages': ['ru', 'en', 'uk'],
    });
    expect(ukrainian.readableBy(fresh), isTrue, reason: 'сервер ещё не ответил: ждём его');
    await fresh.voices();
    expect(ukrainian.readableBy(fresh), isTrue);
    expect(russian.readableBy(fresh), isTrue);
  });

  test('сервер спит, а копия списка старая: украинская фраза ждёт сам сервер', () async {
    var asleep = true;
    final asked = <String>[];
    final server = VoiceServer(
      ServerLink.parse('https://voice.example/#key=k')!,
      client: MockClient((request) async {
        asked.add(request.url.path);
        if (request.url.path != '/v1/voices') return http.Response.bytes([1], 200);
        return asleep
            ? http.Response('{"voices": []}', 200, headers: {'x-lumen-copy': '1'})
            : http.Response('{"voices": [], "languages": ["ru", "uk"]}', 200);
      }),
    );
    final ukrainian = NarrationText(id: 'b/0', text: 'Ще не вмерла України і слава, і воля.');
    await server.voices();
    expect(ukrainian.readableBy(server), isTrue);

    Future<void> speak(String language) =>
        server.speak(ukrainian.text, voice: 'a', language: language);
    await expectLater(speak('uk'), throwsA(const VoiceError(VoiceErrorKind.starting)));
    expect(asked, isNot(contains('/v1/speak')));

    asleep = false;
    asked.clear();
    await Future.wait([speak('uk'), speak('uk'), speak('uk')]);
    expect(asked.where((path) => path == '/v1/voices'), hasLength(1));
    expect(asked.where((path) => path == '/v1/speak'), hasLength(3));
  });

  test('книга на каждом языке голоса узнаётся по одному абзацу', () {
    const paragraphs = {
      'en': '''The old lighthouse keeper climbed the stairs slowly, counting each step under his breath. Outside, the storm was gathering over the bay. “Who is there?” he called into the dark.''',
      'de': '''Der alte Leuchtturmwärter stieg langsam die Treppe hinauf und zählte leise jede Stufe. Draußen zog der Sturm über die Bucht. „Wer ist da?“, rief er in die Dunkelheit.''',
      'fr': '''Le vieux gardien du phare montait lentement l'escalier en comptant chaque marche à voix basse. Dehors, l'orage s'amassait au-dessus de la baie. « Qui est là ? » cria-t-il dans l'obscurité.''',
      'es': '''El viejo farero subía despacio la escalera, contando cada peldaño en voz baja. Afuera, la tormenta se acercaba a la bahía. —¿Quién está ahí? —gritó en la oscuridad.''',
      'it': '''Il vecchio guardiano del faro saliva lentamente le scale, contando ogni gradino sottovoce. Fuori, la tempesta si addensava sulla baia. «Chi è là?» gridò nel buio.''',
      'pt': '''O velho guarda do farol subia devagar a escada, contando cada degrau em voz baixa. Lá fora, a tempestade aproximava-se da baía. — Quem está aí? — gritou para a escuridão.''',
      'zh': '''年老的灯塔看守人慢慢地爬上楼梯，低声数着每一级台阶。外面，暴风雨正在海湾上空聚集。“谁在那里？”他向黑暗中喊道。''',
      'ja': '''年老いた灯台守は、一段一段を小声で数えながら、ゆっくりと階段を上った。外では、嵐が湾の上に集まっていた。「誰だ？」と彼は暗闇に向かって叫んだ。''',
      'ko': '''늙은 등대지기는 한 계단 한 계단을 나지막이 세며 천천히 층계를 올랐다. 밖에서는 폭풍이 만 위로 몰려들고 있었다. “거기 누구요?” 그가 어둠 속으로 외쳤다.''',
      'pl': '''Stary człowiek usiadł przy oknie i długo patrzył na morze. Wiatr ucichł, a fale szeptały coś, czego nikt już nie rozumiał. — Dokąd idziesz? — zapytała cicho. — Do domu — odpowiedział i zamknął za sobą drzwi.''',
      'uk': '''Старий чоловік сів біля вікна і довго дивився на море. Вітер ущух, а хвилі шепотіли щось.''',
    };
    for (final MapEntry(key: language, value: text) in paragraphs.entries) {
      // Язык, указанный у книги неверно, не мешает.
      expect(detectLanguage(text, book: language == 'en' ? 'ru' : 'en'), language);
    }
  });

  test('короткая глава читается на языке книги', () {
    expect(detectLanguage('Prolog', book: 'pl'), 'pl');
    expect(detectLanguage('— Так.', book: 'uk'), 'uk');
    expect(detectLanguage('— Так.'), 'ru');
    expect(detectLanguage('* * *', book: 'de'), 'de');
    expect(detectLanguage('第一章', book: 'ja'), 'ja');
    // Письмо другое: это не язык книги.
    expect(detectLanguage('Пролог', book: 'en'), 'ru');
    final chapter = NarrationText(id: 'b/0', text: 'Maria Anna Weber', bookLanguage: 'de');
    expect(chapter.language, 'de');
  });

  test('польский, как и украинский, ждёт сервер, пока тот не назвал свои языки', () async {
    final polish = NarrationText(id: 'b/0', text: 'Nie wiem, jak to jest, ale on się śmiał.');
    final server = VoiceServer(
      ServerLink.parse('https://voice.example/#key=k')!,
      client: MockClient((_) async => http.Response('{"voices": [], "languages": ["ru"]}', 200)),
    );
    expect(polish.readableBy(server), isTrue);
    await server.voices();
    expect(polish.readableBy(server), isFalse);
  });
}
