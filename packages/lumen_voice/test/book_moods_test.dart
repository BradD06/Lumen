import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

/// Книга: в каждой главе абзацы заданной длины.
Book book(List<List<int>> chapters) => Book(
  id: 'b',
  title: 'Книга',
  chapters: [
    for (final (i, sizes) in chapters.indexed)
      Chapter.fromParagraphs(
        index: i,
        title: 'Глава',
        paragraphs: [for (final n in sizes) 'а' * n],
      ),
  ],
);

BookMoods marks(List<(int, int, Mood)> list) => BookMoods(
  done: 1,
  total: 1,
  marks: [for (final (c, p, m) in list) (chapter: c, paragraph: p, mood: m)],
);

List<(int, int, Mood)> scenes(MoodPlan plan) => [
  for (final s in plan.scenes) (s.chapter, s.paragraph, s.mood),
];

void main() {
  test('куски: не длиннее предела, глава с главой не смешиваются, ничего не потеряно', () {
    final pieces = BookMoods.piecesOf(
      book([
        [6000, 6000, 6000],
        [],
        [20000, 100],
      ]),
    );
    expect(
      [for (final p in pieces) (p.chapter, p.paragraph, p.texts.length)],
      [(0, 0, 2), (0, 2, 1), (2, 0, 1), (2, 1, 1)],
    );
    expect(pieces[2].texts.single.length, 14000);
  });

  test('запись и чтение; чужое и испорченное не читается', () {
    var moods = const BookMoods(total: 2);
    moods = moods.plus(
      (chapter: 3, paragraph: 40, texts: const []),
      [(from: 0, mood: Mood.calm), (from: 7, mood: Mood.battle)],
      total: 2,
    );
    expect(moods.encode(), '1;1/2;3.40c,3.47b');
    final back = BookMoods.decode(moods.encode())!;
    expect(back.marks, moods.marks);
    expect(back.isReady, isFalse);
    for (final bad in [null, '', '2;1/1;', '1;x/2;', '1;3/2;', '1;1/1;0.0z', '1;1/1;0c']) {
      expect(BookMoods.decode(bad), isNull, reason: '$bad');
    }
    expect({for (final m in Mood.values) m.code}.length, Mood.values.length);
  });

  test('короткая сцена музыку не меняет, одинаковые соседние сливаются', () {
    final b = book([List.filled(20, 1000)]);
    final plan = MoodPlan(
      b,
      marks([
        (0, 0, Mood.calm),
        (0, 5, Mood.joy), // 1000 знаков: шутка посреди разговора
        (0, 6, Mood.calm),
        (0, 10, Mood.scary),
        (0, 14, Mood.scary),
      ]),
    );
    expect(scenes(plan), [(0, 0, Mood.calm), (0, 10, Mood.scary)]);
    expect([plan.indexAt(0, 9), plan.indexAt(0, 10), plan.indexAt(0, 19)], [0, 1, 1]);
  });

  test('короткое начало отходит следующей сцене', () {
    final plan = MoodPlan(
      book([List.filled(10, 1000)]),
      marks([(0, 0, Mood.sad), (0, 1, Mood.tense)]),
    );
    expect(scenes(plan), [(0, 0, Mood.tense)]);
  });

  test('долгое настроение с новой главы получает другую мелодию', () {
    final plan = MoodPlan(
      book([
        for (var i = 0; i < 5; i++) [5000],
      ]),
      marks([(0, 0, Mood.calm)]),
    );
    expect(scenes(plan), [(0, 0, Mood.calm), (2, 0, Mood.calm), (4, 0, Mood.calm)]);
    expect([for (var i = 0; i < 3; i++) plan.turnOf(i)], [0, 1, 2]);
  });

  test('разметка не от этой книги не роняет чтение', () {
    final plan = MoodPlan(
      book([
        [10],
      ]),
      marks([(0, 99, Mood.joy), (7, 0, Mood.sad)]),
    );
    expect(plan.scenes, isEmpty);
    expect(plan.indexAt(0, 0), -1);
  });
}
