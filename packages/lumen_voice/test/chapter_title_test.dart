import 'dart:async';
import 'dart:typed_data';

import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

List<String> read(String title, List<String> paragraphs) {
  final text = paragraphs.join('\n\n');
  return [
    for (final part in NarrationText(
      id: 'b/0',
      text: text,
      chapterTitle: title,
      bookLanguage: 'ru',
    ).serverParts(0))
      part.spoken,
  ];
}

void main() {
  const body = 'Он вошёл в дом и сел у окна.';

  test('как сказать название', () {
    expect(ChapterTitle.spoken('18', language: 'ru'), 'Глава 18.');
    expect(ChapterTitle.spoken('XVIII', language: 'ru'), 'Глава 18.');
    expect(ChapterTitle.spoken('18. Возвращение', language: 'ru'), 'Глава 18. Возвращение.');
    expect(ChapterTitle.spoken('Глава XVIII. Дом', language: 'ru'), 'Глава 18. Дом.');
    expect(ChapterTitle.spoken('ГЛАВА ПЕРВАЯ', language: 'ru'), 'Глава первая.');
    expect(ChapterTitle.spoken('ГЛАВА IV', language: 'ru'), 'Глава 4.');
    expect(ChapterTitle.spoken('Кто там?', language: 'ru'), 'Кто там?');
    expect(ChapterTitle.spoken('12 стульев', language: 'ru'), '12 стульев.');
    expect(ChapterTitle.spoken('1984', language: 'ru'), '1984.');
    expect(ChapterTitle.spoken('* * *', language: 'ru'), isNull);
    expect(ChapterTitle.spoken('3', language: 'uk'), 'Розділ 3.');
    expect(ChapterTitle.spoken('3', language: 'en'), 'Chapter 3.');
    expect(ChapterTitle.spoken('I Robot', language: 'en'), 'I Robot.');
    // Имя, которое дало приложение, в английской книге.
    expect(ChapterTitle.spoken('Глава 3', language: 'en'), 'Chapter 3.');
    expect(ChapterTitle.spoken('Часть 3', language: 'en'), isNull);
    expect(ChapterTitle.spoken('3', language: 'ja'), '第3章.');
  });

  test('название звучит один раз', () {
    expect(read('Возвращение', [body]), ['Возвращение.', body]);
    expect(read('18', ['18', body]), ['Глава 18.', body]);
    expect(read('Глава 18', ['18', body]), ['Глава 18.', body]);
    expect(read('Глава 1', ['Глава 1', body]), ['Глава 1', body]);
    expect(read('Глава 1', ['Глава 1. Дом', body]), ['Глава 1. Дом', body]);
    expect(read('Глава 1. Дом', ['Глава 1', 'Дом', body]), ['Глава 1', 'Дом', body]);
    expect(read('Глава 1. Дом', ['Дом', body]), ['Глава 1.', 'Дом', body]);
    expect(read('1. Дом', ['1', 'Дом', body]), ['Глава 1.', 'Дом', body]);
    expect(read('Дом', ['1', 'Дом', body]), ['Глава 1.', 'Дом', body]);
    // Текст лишь начинается с того же слова.
    expect(read('Анна', ['Анна вошла в дом.']), ['Анна.', 'Анна вошла в дом.']);
    expect(read('18', ['18 лет спустя.']), ['Глава 18.', '18 лет спустя.']);
    expect(read('', [body]), [body]);
  });

  test('название вне текста не занимает места, голое число подсвечивается', () {
    final text = NarrationText(id: 'b/0', text: body, chapterTitle: 'Дом');
    final parts = text.serverParts(0);
    expect(parts.first.isTitle, isTrue);
    expect(SpeechText.indexOf(0, parts), 1);
    expect(text.sentences.map((p) => p.spoken), [body]);
    final number = NarrationText(id: 'b/0', text: '18\n\n$body', chapterTitle: '18');
    expect(number.sentences.first.range.of(number.text), '18');
  });

  test('названия нет, а текст готов: ждём недолго', () async {
    final parts = NarrationText(id: 'b/0', text: body, chapterTitle: 'Дом').serverParts(0);
    final never = Completer<PhraseAudio>();
    final queue = PhraseQueue(
      load: (part) =>
          part.isHeading ? never.future : Future.value(PhraseAudio(data: Uint8List.fromList([1]))),
      headingGrace: const Duration(milliseconds: 20),
    )..start(parts);
    await expectLater(queue.take(0), throwsA(isA<VoiceError>()));
    expect(await queue.take(1), isNotNull);
  });
}
