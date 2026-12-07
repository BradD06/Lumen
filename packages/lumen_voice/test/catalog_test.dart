import 'dart:typed_data';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

void main() {
  final json = {
    'id': 'abc',
    'title': 'Книга',
    'author': 'Автор',
    'voice': 'anna',
    'chapters': [
      {
        'title': 'Первая',
        'state': 'ready',
        'seconds': 42,
        'parts': [
          {'text': 'Раз. Два.', 'p': 0, 'ready': true},
          {'text': 'Три.', 'p': 0, 'ready': true},
          {'text': 'Новый абзац.', 'p': 1, 'ready': true},
        ],
      },
      {
        'title': 'Вторая',
        'state': 'working',
        'parts': [
          {'text': 'Текст.', 'p': 0},
        ],
      },
      {'title': 'Третья', 'ready': false, 'parts': []},
    ],
  };

  test('книга каталога: состояние глав и абзацы из частей', () {
    final book = CatalogBook.fromJson(json)!;
    expect(book.chapters.map((c) => c.state), [
      CatalogChapterState.ready,
      CatalogChapterState.working,
      CatalogChapterState.none,
    ]);
    expect(book.readyChapters, 1);
    expect(book.chapters.first.seconds, 42);
    expect(book.chapters.first.paragraphs, ['Раз. Два. Три.', 'Новый абзац.']);
  });

  test('записанные части встают на свои места в тексте главы', () async {
    final chapter = CatalogBook.fromJson(json)!.chapters.first;
    final text = NarrationText.fromParagraphs('x', chapter.paragraphs);
    final asked = <int>[];
    final recording = Recording.of(
      chapter,
      text.text,
      [for (final b in text.blocks) TextRange(b.start, b.text.length)],
      (k, _) async {
        asked.add(k);
        return PhraseAudio(data: Uint8List(0));
      },
    )!;
    expect(
      [for (final p in recording.parts) p.range.of(text.text)],
      ['Раз. Два.', 'Три.', 'Новый абзац.'],
    );
    await recording.load(recording.parts[2]);
    await recording.load(recording.parts[1]);
    expect(asked, [2, 1]);
  });

  test('неготовая глава без записи', () {
    final chapter = CatalogBook.fromJson(json)!.chapters[1];
    expect(
      Recording.of(chapter, 'Текст.', const [TextRange(0, 6)], (_, _) async => throw 0),
      isNull,
    );
  });

  test('каталог по разделам', () {
    final catalog = Catalog.fromJson({
      'visible': true,
      'categories': [
        {
          'id': 'k',
          'name': 'Классика',
          'books': [
            {'id': 'abc', 'title': 'Книга', 'chapters': 3, 'readyChapters': 1, 'cover': true},
            {'bad': 1},
          ],
        },
      ],
    });
    expect(catalog.sections.single.books.single.readyChapters, 1);
    expect(catalog.sections.single.books.single.hasCover, isTrue);
    expect(catalog.isEmpty, isFalse);
  });
}
