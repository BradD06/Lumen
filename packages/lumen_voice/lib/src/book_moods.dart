import 'package:lumen_core/lumen_core.dart';

/// Настроение сцены: под него подбирается фоновая музыка.
enum Mood {
  calm('c', 'спокойно'),
  joy('j', 'радостно'),
  sad('s', 'грустно'),
  tense('t', 'тревожно'),
  scary('h', 'жутко'),
  tender('l', 'нежно'),
  battle('b', 'бой'),
  mystery('m', 'тайна');

  const Mood(this.code, this.title);

  /// Одна буква для записи.
  final String code;
  final String title;

  static Mood? byName(Object? name) => values.where((m) => m.name == name).firstOrNull;
  static Mood? byCode(String code) => values.where((m) => m.code == code).firstOrNull;
}

/// С абзаца [paragraph] главы [chapter] (с нуля) настроение — [mood].
typedef MoodMark = ({int chapter, int paragraph, Mood mood});

/// Сцена внутри куска: с какого абзаца куска (с нуля) и какое настроение.
typedef MoodScene = ({int from, Mood mood});

/// Кусок главы, который сервер размечает за один раз.
typedef MoodPiece = ({int chapter, int paragraph, List<String> texts});

/// Разметка книги по настроению. Делается один раз, при добавлении книги, по кускам: первые
/// [done] кусков из [total] готовы. Записывается короткой строкой рядом с настройками.
final class BookMoods {
  const BookMoods({this.done = 0, this.total = 0, this.marks = const []});

  final int done;
  final int total;
  final List<MoodMark> marks;

  bool get isReady => total > 0 && done >= total;

  /// Куски книги по порядку: в каждом одна глава или её часть, не больше [limit] знаков.
  static List<MoodPiece> piecesOf(Book book, {int limit = 14000, int paragraphs = 380}) {
    final out = <MoodPiece>[];
    for (final (c, chapter) in book.chapters.indexed) {
      var texts = <String>[];
      var from = 0;
      var size = 0;
      void close(int next) {
        if (texts.isNotEmpty) out.add((chapter: c, paragraph: from, texts: texts));
        texts = [];
        from = next;
        size = 0;
      }

      for (final (p, text) in chapter.paragraphTexts.indexed) {
        // Абзац длиннее куска: настроению хватит его начала.
        final part = text.length > limit ? text.substring(0, limit) : text;
        if (size + part.length > limit || texts.length >= paragraphs) close(p);
        texts.add(part);
        size += part.length;
      }
      close(0);
    }
    return out;
  }

  /// Ещё один кусок размечен: [scenes] — номер абзаца в куске и настроение.
  BookMoods plus(MoodPiece piece, List<MoodScene> scenes, {required int total}) => BookMoods(
    done: done + 1,
    total: total,
    marks: [
      ...marks,
      for (final s in scenes)
        (chapter: piece.chapter, paragraph: piece.paragraph + s.from, mood: s.mood),
    ],
  );

  /// «1;<готово>/<всего>;<глава>.<абзац><настроение>,…» — большой роман занимает пару килобайт.
  String encode() =>
      '1;$done/$total;${marks.map((m) => '${m.chapter}.${m.paragraph}${m.mood.code}').join(',')}';

  static final _mark = RegExp(r'^(\d+)\.(\d+)([a-z])$');

  static BookMoods? decode(String? text) {
    final parts = (text ?? '').split(';');
    if (parts.length != 3 || parts[0] != '1') return null;
    final [done, total] = switch (parts[1].split('/').map(int.tryParse).toList()) {
      [final int d, final int t] => [d, t],
      _ => [-1, -1],
    };
    if (done < 0 || total < done) return null;
    final marks = <MoodMark>[];
    for (final item in parts[2].split(',')) {
      if (item.isEmpty) continue;
      final m = _mark.firstMatch(item);
      final mood = m == null ? null : Mood.byCode(m[3]!);
      if (m == null || mood == null) return null;
      marks.add((chapter: int.parse(m[1]!), paragraph: int.parse(m[2]!), mood: mood));
    }
    return BookMoods(done: done, total: total, marks: marks);
  }
}

/// Какая музыка где звучит: сцены книги без мелких скачков.
final class MoodPlan {
  MoodPlan._(this.scenes);

  /// Сцены по порядку, первая — с начала книги.
  final List<MoodMark> scenes;

  /// Диктор читает около 900 знаков в минуту: сцена короче трёх с половиной минут музыку не меняет.
  static const shortest = 3200;

  /// Одно настроение тянется дольше стольких знаков (минут десять) — с новой главы другая мелодия.
  static const longest = 9000;

  factory MoodPlan(Book book, BookMoods moods) {
    final starts = <List<int>>[];
    var total = 0;
    for (final chapter in book.chapters) {
      starts.add([for (final p in chapter.paragraphs) total + p.start]);
      total += chapter.text.length;
    }
    // Соседние сцены с одним настроением — одна сцена.
    final list = <({int at, MoodMark mark})>[];
    void add(({int at, MoodMark mark}) scene) {
      if (list.isEmpty || list.last.mark.mood != scene.mark.mood) list.add(scene);
    }

    for (final mark in moods.marks) {
      if (mark.chapter >= starts.length) break;
      final chapter = starts[mark.chapter];
      if (mark.paragraph < chapter.length) add((at: chapter[mark.paragraph], mark: mark));
    }
    // Короткие сцены отходят к соседям, начиная с самой короткой.
    int lengthOf(int i) => (i + 1 < list.length ? list[i + 1].at : total) - list[i].at;
    while (list.length > 1) {
      var least = 0;
      for (var i = 1; i < list.length; i++) {
        if (lengthOf(i) < lengthOf(least)) least = i;
      }
      if (lengthOf(least) >= shortest) break;
      if (least == 0) {
        final first = list.removeAt(0);
        list[0] = (
          at: first.at,
          mark: (
            chapter: first.mark.chapter,
            paragraph: first.mark.paragraph,
            mood: list[0].mark.mood,
          ),
        );
      } else {
        list.removeAt(least);
        // Слева и справа теперь может быть одно и то же.
        if (least < list.length && list[least].mark.mood == list[least - 1].mark.mood) {
          list.removeAt(least);
        }
      }
    }
    final out = <MoodMark>[];
    for (final (i, scene) in list.indexed) {
      out.add(scene.mark);
      final end = scene.at + lengthOf(i);
      var since = scene.at;
      for (var c = scene.mark.chapter + 1; c < starts.length; c++) {
        final at = starts[c].firstOrNull;
        if (at == null) continue;
        if (at >= end - shortest) break;
        if (at - since < longest) continue;
        out.add((chapter: c, paragraph: 0, mood: scene.mark.mood));
        since = at;
      }
    }
    return MoodPlan._(out);
  }

  /// Какая сцена идёт в этом месте; -1 — до этого места разметки нет.
  int indexAt(int chapter, int paragraph) {
    var found = -1;
    for (final (i, s) in scenes.indexed) {
      if (s.chapter > chapter || s.chapter == chapter && s.paragraph > paragraph) break;
      found = i;
    }
    return found;
  }

  /// Которая это по счёту сцена со своим настроением: по этому номеру чередуются мелодии.
  int turnOf(int index) => scenes.take(index).where((s) => s.mood == scenes[index].mood).length;
}
