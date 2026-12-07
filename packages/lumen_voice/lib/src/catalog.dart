import 'package:lumen_core/lumen_core.dart';

import 'phrase_cache.dart';
import 'phrase_queue.dart';
import 'speech_text.dart';

/// Каталог сервера голоса (`GET /v1/catalog`): книги, которые сервер озвучил заранее,
/// по разделам. Книга появляется в каталоге, как только готова хоть одна глава.
final class Catalog {
  const Catalog({this.visible = true, this.sections = const []});

  /// Пусто: сервер не подключён или в каталоге ничего нет.
  static const empty = Catalog();

  /// Владелец сервера может спрятать каталог из приложения.
  final bool visible;
  final List<CatalogSection> sections;

  bool get isEmpty => sections.every((s) => s.books.isEmpty);

  static Catalog fromJson(Object? json) {
    if (json is! Map) return empty;
    final sections = json['categories'];
    return Catalog(
      visible: json['visible'] != false,
      sections: [
        if (sections is List)
          for (final s in sections)
            if (s is Map && s['name'] is String)
              CatalogSection(
                id: '${s['id'] ?? s['name']}',
                name: s['name'] as String,
                books: [
                  if (s['books'] is List)
                    for (final b in s['books'] as List) ?CatalogEntry.fromJson(b),
                ],
              ),
      ],
    );
  }
}

final class CatalogSection {
  const CatalogSection({required this.id, required this.name, this.books = const []});

  final String id;
  final String name;
  final List<CatalogEntry> books;
}

/// Книга на полке каталога: без текста, только сколько глав уже слышно.
final class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.title,
    this.author = '',
    this.voice = '',
    this.voiceName = '',
    this.chapters = 0,
    this.readyChapters = 0,
    this.seconds = 0,
    this.complete = false,
    this.hasCover = false,
  });

  /// id книги на сервере.
  final String id;
  final String title;
  final String author;

  /// Голос, которым книга озвучена.
  final String voice;
  final String voiceName;
  final int chapters;
  final int readyChapters;

  /// Сколько секунд звука уже готово.
  final int seconds;

  /// Озвучена вся книга.
  final bool complete;
  final bool hasCover;

  static CatalogEntry? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String || json['title'] is! String) return null;
    return CatalogEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      author: _string(json['author']),
      voice: _string(json['voice']),
      voiceName: _string(json['voiceName']),
      chapters: _int(json['chapters']),
      readyChapters: _int(json['readyChapters']),
      seconds: _int(json['seconds']),
      complete: json['complete'] == true,
      hasCover: json['cover'] == true,
    );
  }
}

/// Готова ли глава книги из каталога.
enum CatalogChapterState {
  /// Озвучена: слушать можно.
  ready,

  /// Сервер озвучивает её прямо сейчас.
  working,

  /// Ждёт своей очереди на сервере.
  queued,

  /// Не озвучена.
  none;

  static CatalogChapterState parse(Object? value) => switch (value) {
    'ready' => ready,
    'working' => working,
    'queued' => queued,
    _ => none,
  };
}

/// Кусок главы, озвученный сервером одним файлом (до 600 знаков, внутри одного абзаца).
final class CatalogPart {
  const CatalogPart({required this.text, required this.paragraph, this.ready = false});

  final String text;

  /// Номер абзаца в главе.
  final int paragraph;
  final bool ready;
}

final class CatalogChapter {
  const CatalogChapter({
    required this.title,
    required this.state,
    this.seconds = 0,
    this.parts = const [],
  });

  final String title;
  final CatalogChapterState state;

  /// Длина звука главы, когда она готова.
  final int seconds;
  final List<CatalogPart> parts;

  bool get ready => state == CatalogChapterState.ready;

  /// Абзацы главы: куски одного абзаца склеиваются через пробел.
  List<String> get paragraphs {
    final out = <String>[];
    var last = -1;
    for (final part in parts) {
      if (part.paragraph != last || out.isEmpty) {
        out.add(part.text);
        last = part.paragraph;
      } else {
        out[out.length - 1] = '${out.last} ${part.text}';
      }
    }
    return out;
  }
}

/// Книга каталога целиком (`GET /v1/catalog/<id>`): текст по главам и что из него озвучено.
final class CatalogBook {
  const CatalogBook({
    required this.id,
    required this.title,
    this.author = '',
    this.voice = '',
    this.hasCover = false,
    this.chapters = const [],
  });

  final String id;
  final String title;
  final String author;
  final String voice;
  final bool hasCover;
  final List<CatalogChapter> chapters;

  int get readyChapters => chapters.where((c) => c.ready).length;

  static CatalogBook? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    final chapters = json['chapters'];
    return CatalogBook(
      id: json['id'] as String,
      title: _string(json['title']),
      author: _string(json['author']),
      voice: _string(json['voice']),
      hasCover: json['cover'] == true,
      chapters: [
        if (chapters is List)
          for (final c in chapters)
            if (c is Map)
              CatalogChapter(
                title: _string(c['title']),
                // Старый сервер не знает `state`: только «готова или нет».
                state: c['state'] == null
                    ? (c['ready'] == true ? CatalogChapterState.ready : CatalogChapterState.none)
                    : CatalogChapterState.parse(c['state']),
                seconds: _int(c['seconds']),
                parts: [
                  if (c['parts'] is List)
                    for (final p in c['parts'] as List)
                      if (p is Map && p['text'] is String)
                        CatalogPart(
                          text: p['text'] as String,
                          paragraph: _int(p['p']),
                          ready: p['ready'] == true,
                        ),
                ],
              ),
      ],
    );
  }
}

/// Записанный звук главы: части ровно такие, какими их озвучил сервер, и как получить
/// звук каждой. Диктор читает их по порядку, как голос сервера, только без разгона.
final class Recording {
  const Recording({required this.parts, required this.load});

  final List<SpeechPart> parts;
  final PhraseLoader load;

  /// Части главы `chapter` на местах в её тексте (`text`, абзацы `paragraphs` — как у книги,
  /// собранной из `CatalogChapter.paragraphs`). `load(k)` — звук части номер `k`.
  static Recording? of(
    CatalogChapter chapter,
    String text,
    List<TextRange> paragraphs,
    Future<PhraseAudio> Function(int part, SpeechPart speech) load,
  ) {
    if (!chapter.ready || chapter.parts.isEmpty) return null;
    final parts = <SpeechPart>[];
    final numbers = <int, int>{};
    var paragraph = -1;
    var p = -1;
    var cursor = 0;
    for (var k = 0; k < chapter.parts.length; k++) {
      final part = chapter.parts[k];
      if (part.paragraph != paragraph) {
        paragraph = part.paragraph;
        p++;
        if (p >= paragraphs.length) return null;
        cursor = paragraphs[p].start;
      }
      final end = paragraphs[p].end;
      final at = text.indexOf(part.text, cursor);
      // Текст на устройстве не совпал с сервером (книгу обновили): звук не подложить.
      if (at < 0 || at + part.text.length > end) return null;
      numbers[at] = k;
      parts.add(SpeechPart(spoken: part.text, start: at, length: part.text.length));
      cursor = at + part.text.length;
    }
    return Recording(parts: parts, load: (speech) => load(numbers[speech.start] ?? 0, speech));
  }
}

String _string(Object? value) => value is String ? value : '';
int _int(Object? value) => value is num ? value.round() : 0;
