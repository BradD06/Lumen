import 'dart:convert';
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
    'year': 1848,
    'readyChapters': 1,
    'about': 'О чём книга',
    'excerpt': 'Раз. Два.',
    'excerptKind': 'Вступление',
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
    final book = CatalogBook.parse(jsonEncode(json))!;
    expect(book.chapters.map((c) => c.state), [
      CatalogChapterState.ready,
      CatalogChapterState.working,
      CatalogChapterState.none,
    ]);
    expect(book.entry.readyChapters, 1);
    expect(book.entry.chapters, 3);
    expect(book.open, isTrue);
    expect(book.about, 'О чём книга');
    expect(book.excerptTitle, 'Вступление');
    expect(book.entry.year, '1848');
    expect(book.chapters.first.seconds, 42);
    expect(book.chapters.first.paragraphs, ['Раз. Два. Три.', 'Новый абзац.']);
  });

  test('записанные части встают на свои места в тексте главы', () async {
    final chapter = CatalogBook.parse(jsonEncode(json))!.chapters.first;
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
    final chapter = CatalogBook.parse(jsonEncode(json))!.chapters[1];
    expect(
      Recording.of(chapter, 'Текст.', const [TextRange(0, 6)], (_, _) async => throw 0),
      isNull,
    );
  });

  test('каталог по жанрам: книга недели, доступ и купленные книги', () {
    final catalog = Catalog.parse(
      jsonEncode({
        'week': 'abc',
        'access': 'sample',
        'owned': ['own'],
        'genres': [
          {
            'id': 'k',
            'name': 'Классика',
            'books': [
              {'id': 'abc', 'title': 'Книга', 'chapters': 3, 'readyChapters': 1, 'cover': true},
              {'bad': 1},
            ],
          },
          {
            'id': 'f',
            'name': 'Фантастика',
            'books': [
              {'id': 'abc', 'title': 'Книга'},
              {'id': 'own', 'title': 'Своя'},
            ],
          },
        ],
      }),
    );
    expect(catalog.genres.first.books.single.readyChapters, 1);
    expect(catalog.genres.first.books.single.hasCover, isTrue);
    expect(catalog.books.map((b) => b.id), ['abc', 'own']);
    expect(catalog.week?.title, 'Книга');
    expect(catalog.isEmpty, isFalse);
    expect(catalog.open('abc'), isFalse);
    expect(catalog.open('own'), isTrue);
  });

  test('свой сервер прав не присылает: открыто всё; мусор вместо каталога — пусто', () {
    expect(Catalog.parse('{"genres":[]}').all, isTrue);
    expect(Catalog.parse('<html>').isEmpty, isTrue);
    expect(Catalog.parse(null).isEmpty, isTrue);
  });

  test('отрывок кончается там, где кончаются бесплатные части', () {
    final book = CatalogBook.parse(
      jsonEncode({
        'id': 'abc',
        'title': 'Книга',
        'access': 'sample',
        'chapters': [
          {
            'title': 'Первая',
            'state': 'ready',
            'parts': [
              {'text': 'Раз.', 'p': 0, 'ready': true, 'free': true},
              {'text': '', 'p': 1, 'ready': true},
            ],
          },
          {
            'title': 'Вторая',
            'state': 'ready',
            'parts': [
              {'text': 'Два.', 'p': 0, 'ready': true, 'free': true},
            ],
          },
        ],
      }),
    )!;
    expect(book.open, isFalse);
    expect(book.sample.single.paragraphs, ['Раз.']);
  });

  test('закрытая глава отвечает «дальше по подписке»', () async {
    final locked = Recording.locked(10);
    await expectLater(
      locked.load(locked.parts.single),
      throwsA(isA<VoiceError>().having((e) => e.kind, 'kind', VoiceErrorKind.book)),
    );
  });
}
