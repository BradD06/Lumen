import 'dart:convert';

import 'package:lumen_core/lumen_core.dart';

import 'phrase_cache.dart';
import 'phrase_queue.dart';
import 'speech_text.dart';
import 'voice_error.dart';

/// Каталог сервера (`GET /v1/catalog`): готовые книги по жанрам. Что в нём и как описано,
/// решает владелец в админ-панели сервера (lumen-voice-server, docs/CATALOG.md).
final class Catalog {
  const Catalog({this.genres = const [], this.week, this.all = false, this.owned = const {}});

  /// Пусто: сервера нет, он старый или в каталоге ничего нет.
  static const empty = Catalog();

  final List<CatalogGenre> genres;

  /// «Книга недели»; `null` — не выбрана.
  final CatalogEntry? week;

  /// Открыты все книги: подписка или свой сервер.
  final bool all;

  /// Купленные книги.
  final Set<String> owned;

  bool get isEmpty => genres.every((g) => g.books.isEmpty);

  /// Все книги, каждая один раз.
  Iterable<CatalogEntry> get books {
    final seen = <String>{};
    return [
      for (final g in genres)
        for (final b in g.books)
          if (seen.add(b.id)) b,
    ];
  }

  bool open(String id) => all || owned.contains(id);

  static Catalog parse(String? text) {
    final json = _map(text);
    if (json == null) return empty;
    final genres = [
      for (final g in _maps(json['genres']))
        if (g['name'] case final String name)
          CatalogGenre(
            name: name,
            books: [for (final b in _maps(g['books'])) ?CatalogEntry.fromJson(b)],
          ),
    ];
    final week = _string(json['week']);
    return Catalog(
      genres: genres,
      week: [for (final g in genres) ...g.books]
          .where((b) => week.isNotEmpty && b.id == week)
          .firstOrNull,
      // Свой сервер прав не присылает: на нём открыто всё.
      all: json['access'] != 'sample',
      owned: {if (json['owned'] case final List<Object?> ids) ...ids.whereType<String>()},
    );
  }
}

final class CatalogGenre {
  const CatalogGenre({required this.name, this.books = const []});

  final String name;
  final List<CatalogEntry> books;
}

/// Книга в карусели каталога: без текста и описания.
final class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.title,
    this.author = '',
    this.year = '',
    this.genre = '',
    this.price = '',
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

  /// Чего владелец не написал, то пусто, и в приложении этой строки нет.
  final String author;
  final String year;
  final String genre;
  final String price;
  final String voiceName;
  final int chapters;
  final int readyChapters;

  /// Сколько секунд звука уже готово.
  final int seconds;

  /// Озвучена вся книга.
  final bool complete;
  final bool hasCover;

  static CatalogEntry? fromJson(Map<String, Object?> json) {
    if (json['id'] is! String || json['title'] is! String) return null;
    return CatalogEntry(
      id: json['id']! as String,
      title: json['title']! as String,
      author: _string(json['author']),
      year: _string(json['year']),
      genre: _string(json['genre']),
      price: _string(json['price']),
      voiceName: _string(json['voiceName']),
      // У книги целиком здесь сами главы, в списке — их число.
      chapters: switch (json['chapters']) {
        final List<Object?> all => all.length,
        final count => _int(count),
      },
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
  none,
}

/// Кусок главы, озвученный одним файлом (внутри одного абзаца).
final class CatalogPart {
  const CatalogPart({
    required this.text,
    required this.paragraph,
    this.ready = false,
    this.free = false,
  });

  /// Пусто — часть закрыта: её открывает подписка или покупка.
  final String text;

  /// Номер абзаца в главе.
  final int paragraph;
  final bool ready;

  /// Входит в бесплатный отрывок.
  final bool free;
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

/// Книга каталога целиком (`GET /v1/catalog/<id>`): карточка и текст по главам.
final class CatalogBook {
  const CatalogBook({
    required this.entry,
    this.about = '',
    this.excerpt = '',
    this.excerptTitle = '',
    this.language = 'ru',
    this.open = true,
    this.chapters = const [],
  });

  final CatalogEntry entry;
  final String about;

  /// Отрывок или вступление, и как это назвал владелец.
  final String excerpt;
  final String excerptTitle;
  final String language;

  /// Книга открыта целиком; иначе пришёл только текст отрывка.
  final bool open;
  final List<CatalogChapter> chapters;

  String get id => entry.id;

  /// Бесплатное начало книги: главы кончаются там, где кончается отрывок.
  List<CatalogChapter> get sample {
    final out = <CatalogChapter>[];
    for (final chapter in chapters) {
      final parts = chapter.parts.takeWhile((p) => p.free && p.ready && p.text.isNotEmpty).toList();
      if (parts.isNotEmpty) {
        out.add(
          CatalogChapter(title: chapter.title, state: CatalogChapterState.ready, parts: parts),
        );
      }
      if (parts.length < chapter.parts.length) break;
    }
    return out;
  }

  static CatalogBook? parse(String? text) {
    final json = _map(text);
    final entry = json == null ? null : CatalogEntry.fromJson(json);
    if (json == null || entry == null) return null;
    final chapters = [
      for (final c in _maps(json['chapters']))
        CatalogChapter(
          title: _string(c['title']),
          state: CatalogChapterState.values.asNameMap()[c['state']] ?? CatalogChapterState.none,
          seconds: _int(c['seconds']),
          parts: [
            for (final p in _maps(c['parts']))
              CatalogPart(
                text: _string(p['text']),
                paragraph: _int(p['p']),
                ready: p['ready'] == true,
                free: p['free'] == true,
              ),
          ],
        ),
    ];
    return CatalogBook(
      entry: entry,
      about: _string(json['about']),
      excerpt: _string(json['excerpt']),
      excerptTitle: _string(json['excerptKind']),
      language: json['language'] is String ? json['language']! as String : 'ru',
      open: json['access'] != 'sample',
      chapters: chapters,
    );
  }
}

/// Записанный звук главы: части ровно такие, какими их озвучил сервер, и как получить
/// звук каждой. Диктор читает их по порядку, как голос сервера, только без разгона.
final class Recording {
  const Recording({required this.parts, required this.load, this.seconds = 0});

  /// Глава закрыта (подписка кончилась, а звука на устройстве нет): вместо звука — «дальше
  /// по подписке».
  Recording.locked(int length)
    : this(
        parts: [SpeechPart(spoken: '…', start: 0, length: length)],
        load: (_) => Future.error(const VoiceError(VoiceErrorKind.book, status: 402)),
      );

  final List<SpeechPart> parts;
  final PhraseLoader load;

  /// Длина звука главы; 0 — неизвестна.
  final int seconds;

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
      final at = part.text.isEmpty ? -1 : text.indexOf(part.text, cursor);
      // Текст на устройстве не совпал с сервером (книгу обновили): звук не подложить.
      if (at < 0 || at + part.text.length > end) return null;
      numbers[at] = k;
      parts.add(SpeechPart(spoken: part.text, start: at, length: part.text.length));
      cursor = at + part.text.length;
    }
    return Recording(
      parts: parts,
      seconds: chapter.seconds,
      load: (speech) => load(numbers[speech.start] ?? 0, speech),
    );
  }
}

Map<String, Object?>? _map(String? text) {
  if (text == null) return null;
  try {
    final json = jsonDecode(text);
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}

Iterable<Map<String, Object?>> _maps(Object? list) =>
    list is List ? list.whereType<Map<String, Object?>>() : const [];
String _string(Object? value) => value is String
    ? value
    : value is num
    ? '$value'
    : '';
int _int(Object? value) => value is num ? value.round() : 0;
