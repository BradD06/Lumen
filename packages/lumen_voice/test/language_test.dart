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
    expect(ukrainian.readableBy(fresh), isFalse, reason: 'сервер ещё не ответил');
    await fresh.voices();
    expect(ukrainian.readableBy(fresh), isTrue);
    expect(russian.readableBy(fresh), isTrue);
  });
}
