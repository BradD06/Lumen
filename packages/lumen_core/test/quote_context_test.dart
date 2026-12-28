import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  Chapter chapter(List<String> paragraphs) =>
      Chapter.fromParagraphs(title: 'Глава', paragraphs: paragraphs);

  test('Цитата посреди абзаца: до неё, после неё и следующий абзац', () {
    final c = QuoteContext.find(
      chapter(['Вечер.', 'Ветер стих. Ночь была тиха. Пели птицы.', 'Наступило утро.']),
      'Ночь была тиха.',
    );
    expect(c.before, 'Ветер стих. ');
    expect(c.after, [' Пели птицы.', 'Наступило утро.']);
  });

  test('Длинное начало абзаца режется по предложению, а без точек — по слову', () {
    final long = 'Первое предложение тянется${' и тянется' * 20}. Второе короткое. ';
    expect(QuoteContext.find(chapter(['$longЦитата.']), 'Цитата.').before, 'Второе короткое. ');
    final words = '${'слово ' * 60}и ';
    final before = QuoteContext.find(chapter(['$wordsцитата']), 'цитата').before;
    expect(before, startsWith('…слово'));
    expect(before.length, lessThan(200));
  });

  test('Своей цитаты в книге нет: вокруг пусто', () {
    expect(QuoteContext.find(chapter(['Ночь.']), 'Утро.'), same(QuoteContext.none));
    expect(QuoteContext.find(null, 'Утро.'), same(QuoteContext.none));
  });
}
