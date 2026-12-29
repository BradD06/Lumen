import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:lumen_core/lumen_core.dart';

/// Что нашлось о книге в открытых базах; пустое поле — база его не знает.
final class FoundBook {
  const FoundBook({
    this.title = '',
    this.author = '',
    this.year,
    this.pages,
    this.description = '',
    this.cover,
    this.sources = const [],
  });

  final String title;
  final String author;
  final int? year;
  final int? pages;
  final String description;

  /// Картинка обложки, уже скачанная.
  final Uint8List? cover;

  /// Базы, откуда взяты сведения («Фантлаб», «Open Library»).
  final List<String> sources;

  bool get isEmpty =>
      title.isEmpty &&
      author.isEmpty &&
      year == null &&
      pages == null &&
      description.isEmpty &&
      cover == null;

  bool get _full =>
      title.isNotEmpty &&
      author.isNotEmpty &&
      year != null &&
      pages != null &&
      description.isNotEmpty &&
      cover != null;

  /// Свои сведения, а чего нет — из [other].
  FoundBook or(FoundBook other) {
    final merged = FoundBook(
      title: title.isEmpty ? other.title : title,
      author: author.isEmpty ? other.author : author,
      year: year ?? other.year,
      pages: pages ?? other.pages,
      description: description.isEmpty ? other.description : description,
      cover: cover ?? other.cover,
    );
    // Вторую базу называем, только если из неё что-то взяли.
    final used =
        merged.title != title ||
        merged.author != author ||
        merged.year != year ||
        merged.pages != pages ||
        merged.description != description ||
        merged.cover != cover;
    return FoundBook(
      title: merged.title,
      author: merged.author,
      year: merged.year,
      pages: merged.pages,
      description: merged.description,
      cover: merged.cover,
      sources: [...sources, if (used) ...other.sources],
    );
  }
}

/// Поиск не удался; [message] — готовый текст для экрана.
final class FinderException implements Exception {
  const FinderException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Сведения о книге по ISBN из открытых баз: Фантлаб (русские издания) и Open Library
/// (остальной мир). Обе без ключа. Запрос идёт прямо с устройства и только с номером книги.
class BookFinder {
  BookFinder({http.Client Function()? client, this.timeout = const Duration(seconds: 12)})
    : _open = client ?? http.Client.new;

  final http.Client Function() _open;

  /// Сколько ждать один ответ базы.
  final Duration timeout;

  static const _coverLimit = 5 * 1024 * 1024;

  /// `null` — такой книги в базах нет. [FinderException] — базы не ответили.
  Future<FoundBook?> find(Isbn isbn) async {
    final client = _open();
    try {
      final failed = <Object>[];
      Future<FoundBook> quiet(Future<FoundBook> search) async {
        try {
          return await search;
        } on Object catch (e) {
          debugPrint('Поиск по ISBN: $e');
          failed.add(e);
          return const FoundBook();
        }
      }

      final fantlab = quiet(_fantlab(client, isbn));
      final openLibrary = quiet(_openLibrary(client, isbn));
      final first = await fantlab;
      // Всё нашлось сразу — вторую базу не ждём.
      if (first._full) return first;
      final found = first.or(await openLibrary);
      if (!found.isEmpty) return found;
      if (failed.length == 2) {
        throw const FinderException('Базы книг не отвечают. Проверьте интернет и повторите.');
      }
      if (failed.isNotEmpty) {
        throw const FinderException(
          'Книга не нашлась, но одна из баз не ответила. Повторите позже.',
        );
      }
      return null;
    } finally {
      client.close();
    }
  }

  // --- Фантлаб -------------------------------------------------------------------

  Future<FoundBook> _fantlab(http.Client client, Isbn isbn) async {
    Map<String, Object?>? edition;
    for (final number in [isbn.digits, ?isbn.short]) {
      final list = await _json(
        client,
        Uri.https('api.fantlab.ru', '/search-editions', {
          'q': number,
          'page': '1',
          'onlymatches': '1',
        }),
      );
      edition = _bestEdition(list, isbn);
      if (edition != null) break;
    }
    final id = _int(edition?['edition_id']);
    if (edition == null || id == null) return const FoundBook();

    final title = plainText(edition['name']);
    final author = plainText(edition['autors']);
    // Страницы и обложка — в карточке издания, описание — в карточке произведения.
    // Без них остальное всё равно пригодится.
    final (card, about) = await (
      _orNull(_json(client, Uri.https('api.fantlab.ru', '/edition/$id'))),
      _orNull(_fantlabAbout(client, title, author)),
    ).wait;
    final details = card is Map ? card : const <Object?, Object?>{};
    final image = details['image'];
    final cover = image is String && image.startsWith('/')
        ? await _orNull(_picture(client, Uri.parse('https://fantlab.ru$image')))
        : null;
    return FoundBook(
      title: title,
      author: author,
      year: _year(edition['year']) ?? _year(details['year']),
      pages: _positive(details['pages']),
      description: about ?? '',
      cover: cover,
      sources: const ['Фантлаб'],
    );
  }

  /// Издание именно с этим номером; из нескольких — самое проверенное.
  static Map<String, Object?>? _bestEdition(Object? list, Isbn isbn) {
    Map<String, Object?>? best;
    var level = -1;
    if (list is! List) return null;
    for (final e in list.whereType<Map<String, Object?>>()) {
      final numbers = '${e['isbn'] ?? ''}'.split(RegExp('[,;]'));
      if (!numbers.any((n) => Isbn.tryParse(n) == isbn)) continue;
      final correct = _int(e['correct']) ?? 0;
      if (correct > level) {
        best = e;
        level = correct;
      }
    }
    return best;
  }

  /// Описание произведения с тем же названием и автором.
  Future<String?> _fantlabAbout(http.Client client, String title, String author) async {
    if (title.isEmpty || author.isEmpty) return null;
    // У книги нескольких авторов ищем по первому.
    final surname = _surname(author.split(',').first);
    final works = await _json(
      client,
      Uri.https('api.fantlab.ru', '/search-works', {
        'q': '$title $surname',
        'page': '1',
        'onlymatches': '1',
      }),
    );
    if (works is! List) return null;
    for (final w in works.whereType<Map<String, Object?>>()) {
      final names = [w['rusname'], w['name']].map((n) => _key(plainText(n)));
      if (!names.contains(_key(title))) continue;
      final authors = '${w['all_autor_rusname']} ${w['all_autor_name']}'.toLowerCase();
      if (!authors.contains(surname.toLowerCase())) continue;
      final id = _int(w['work_id']);
      if (id == null) continue;
      final work = await _json(client, Uri.https('api.fantlab.ru', '/work/$id'));
      return work is Map ? plainText(work['work_description']) : null;
    }
    return null;
  }

  static String _surname(String author) => author.trim().split(RegExp(r'\s+')).last;

  /// Название без регистра, «ё» и знаков — чтобы сравнить.
  static String _key(String title) => title
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  // --- Open Library ----------------------------------------------------------------

  Future<FoundBook> _openLibrary(http.Client client, Isbn isbn) async {
    final key = 'ISBN:${isbn.digits}';
    final answer = await _json(
      client,
      Uri.https('openlibrary.org', '/api/books', {
        'bibkeys': key,
        'jscmd': 'data',
        'format': 'json',
      }),
    );
    final book = answer is Map ? answer[key] : null;
    if (book is! Map) return const FoundBook();
    // Русские книги там часто записаны латиницей («Bydyshee»): такое не подставляем.
    String readable(String text) =>
        isbn.russian && !RegExp('[а-яё]', caseSensitive: false).hasMatch(text) ? '' : text;

    final title = [
      plainText(book['title']),
      plainText(book['subtitle']),
    ].where((s) => s.isNotEmpty).join('. ');
    final authors = [
      if (book['authors'] case final List list)
        for (final a in list.whereType<Map<Object?, Object?>>()) plainText(a['name']),
    ].where((s) => s.isNotEmpty).join(', ');
    final picture = switch (book['cover']) {
      final Map<Object?, Object?> c => c['large'] ?? c['medium'],
      _ => null,
    };
    final (about, cover) = await (
      _orNull(_openLibraryAbout(client, isbn)),
      picture is String
          ? _orNull(_picture(client, Uri.parse(picture)))
          : Future<Uint8List?>.value(),
    ).wait;
    return FoundBook(
      title: readable(title),
      author: readable(authors),
      year: _year(book['publish_date']),
      pages: _positive(book['number_of_pages']),
      description: readable(about ?? ''),
      cover: cover,
      sources: const ['Open Library'],
    );
  }

  /// Описание издания, а если его нет — произведения.
  Future<String?> _openLibraryAbout(http.Client client, Isbn isbn) async {
    String text(Object? json) {
      final about = json is Map ? json['description'] : null;
      return plainText(about is Map ? about['value'] : about);
    }

    final edition = await _json(client, Uri.https('openlibrary.org', '/isbn/${isbn.digits}.json'));
    final own = text(edition);
    if (own.isNotEmpty) return own;
    if (edition case {'works': [{'key': final String work}, ...]} when work.startsWith('/works/')) {
      return text(await _json(client, Uri.https('openlibrary.org', '$work.json')));
    }
    return null;
  }

  // --- Общее -----------------------------------------------------------------------

  static Future<T?> _orNull<T>(Future<T> future) async {
    try {
      return await future;
    } on Object catch (e) {
      debugPrint('Поиск по ISBN, часть сведений: $e');
      return null;
    }
  }

  /// Ответ базы; `null` — такой страницы нет. Оборванный запрос повторяется один раз.
  Future<Object?> _json(http.Client client, Uri uri) async {
    Future<http.Response> get() =>
        client.get(uri, headers: const {'User-Agent': 'Lumen/1.0'}).timeout(timeout);
    http.Response r;
    try {
      r = await get();
    } on http.ClientException {
      r = await get();
    }
    if (r.statusCode == 404) return null;
    if (r.statusCode != 200) throw http.ClientException('Ответ ${r.statusCode}', uri);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<Uint8List?> _picture(http.Client client, Uri uri) async {
    if (uri.scheme != 'https') return null;
    final r = await client.get(uri, headers: const {'User-Agent': 'Lumen/1.0'}).timeout(timeout);
    // Меньше килобайта — заглушка «нет обложки».
    if (r.statusCode != 200 || r.bodyBytes.length < 1024 || r.bodyBytes.length > _coverLimit) {
      return null;
    }
    return (r.headers['content-type'] ?? '').startsWith('image/') ? r.bodyBytes : null;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

  static int? _positive(Object? v) {
    final n = _int(v);
    return n != null && n > 0 ? n : null;
  }

  /// Год из числа или даты («March 2009», «Oct 13, 2006»).
  static int? _year(Object? v) {
    final m = RegExp(r'(?<!\d)(1[4-9]|20)\d\d(?!\d)').firstMatch('${v ?? ''}');
    return m == null ? null : int.parse(m[0]!);
  }
}

/// Текст без разметки сайта: `[autor=1]Имя[/autor]`, `<a href="…">…</a>`, `&quot;`.
String plainText(Object? value) {
  if (value is! String) return '';
  const entities = {
    '&quot;': '"',
    '&laquo;': '«',
    '&raquo;': '»',
    '&mdash;': '—',
    '&ndash;': '–',
    '&nbsp;': ' ',
    '&#39;': "'",
    '&lt;': '<',
    '&gt;': '>',
    '&amp;': '&',
  };
  var s = value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?[a-zA-Z][^<>]*>'), '')
      .replaceAll(RegExp(r'\[/?[a-zA-Z*]+(=[^\]]*)?\]'), '')
      .replaceAll('\r\n', '\n');
  for (final MapEntry(:key, :value) in entities.entries) {
    s = s.replaceAll(key, value);
  }
  return s
      .replaceAll(RegExp('[ \t]+'), ' ')
      .replaceAll(RegExp(r' *\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
