import 'dart:convert';
import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';

/// Книга целиком одним файлом для облака: сведения, главы с абзацами и репликами,
/// обложка и иллюстрации. Сжато gzip, обычно меньше исходного EPUB.
abstract final class BookPackage {
  static const format = 1;

  static String fileName(String bookId) => 'book-$bookId.gz';

  /// Сведения книги для общего состояния (без глав): по ним другое устройство
  /// видит, что книга есть, ещё до того, как скачает её.
  static Map<String, Object?> meta(Book b) => {
    'title': b.title,
    'author': ?b.author,
    'language': b.language,
    'voice': ?b.narratorVoiceId,
    'source': ?b.sourceName,
    'added': ?b.addedAt?.millisecondsSinceEpoch,
    if (b.catalog case final c?) 'catalog': {'id': c.id, 'voice': c.voice},
  };

  static Book bookOf(String id, Map<String, Object?> meta, {List<Chapter> chapters = const []}) {
    final catalog = meta['catalog'] as Map<String, Object?>?;
    final added = meta['added'] as int?;
    return Book(
      id: id,
      title: meta['title'] as String? ?? 'Без названия',
      author: meta['author'] as String?,
      language: meta['language'] as String? ?? 'ru',
      narratorVoiceId: meta['voice'] as String?,
      sourceName: meta['source'] as String?,
      addedAt: added == null ? null : DateTime.fromMillisecondsSinceEpoch(added),
      catalog: catalog == null
          ? null
          : CatalogSource(id: catalog['id'] as String, voice: catalog['voice'] as String),
      chapters: chapters,
    );
  }

  /// Упаковать книгу из хранилища. `null` — книги нет.
  static Future<List<int>?> pack(BookStore store, String bookId) async {
    final book = await store.book(bookId);
    if (book == null) return null;
    final images = <String, String>{};
    for (final c in book.chapters) {
      for (final i in c.images) {
        final bytes = await _readFile(i.path);
        if (bytes != null) images[i.name] = base64Encode(bytes);
      }
    }
    final cover = await _readFile(book.coverPath);
    final json = {
      'format': format,
      'id': book.id,
      'meta': meta(book),
      'chapters': [
        for (final c in book.chapters)
          {
            'title': c.title,
            'text': c.text,
            'p': [
              for (final p in c.paragraphs) ...[p.start, p.length],
            ],
            if (c.lines.isNotEmpty)
              'lines': [
                for (final l in c.lines)
                  {
                    's': l.range.start,
                    'n': l.range.length,
                    'who': ?l.speaker,
                    'e': l.emotion.name,
                    'c': ?l.confidence,
                  },
              ],
            if (c.images.isNotEmpty)
              'img': [
                for (final i in c.images) [i.position, i.name],
              ],
          },
      ],
      if (cover != null) 'cover': base64Encode(cover),
      if (cover != null) 'coverExt': book.coverPath!.split('.').last,
      'images': images,
    };
    return gzip.encode(utf8.encode(jsonEncode(json)));
  }

  /// Положить скачанную книгу в хранилище (обложка и картинки — в его папки).
  static Future<void> unpack(BookStore store, List<int> bytes) async {
    final json = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>;
    final id = json['id'] as String;
    final chapters = <Chapter>[];
    final list = (json['chapters'] as List).cast<Map<String, Object?>>();
    for (var n = 0; n < list.length; n++) {
      final c = list[n];
      final p = (c['p'] as List? ?? const []).cast<int>();
      chapters.add(
        Chapter(
          id: Chapter.makeId(id, n),
          index: n,
          title: c['title'] as String,
          text: c['text'] as String,
          paragraphs: [for (var i = 0; i + 1 < p.length; i += 2) TextRange(p[i], p[i + 1])],
          lines: [
            for (final l in (c['lines'] as List? ?? const []).cast<Map<String, Object?>>())
              Line(
                range: TextRange(l['s'] as int, l['n'] as int),
                speaker: l['who'] as String?,
                emotion: Emotion.parse(l['e'] as String?),
                confidence: (l['c'] as num?)?.toDouble(),
              ),
          ],
          images: [
            for (final i in (c['img'] as List? ?? const []).cast<List>())
              ChapterImage(position: i[0] as int, name: i[1] as String),
          ],
        ),
      );
    }
    final images = (json['images'] as Map<String, Object?>? ?? const {}).map(
      (name, b64) => MapEntry(name, base64Decode(b64 as String)),
    );
    if (images.isNotEmpty) await store.saveImages(id, images);
    String? coverPath;
    if (json['cover'] case final String cover) {
      coverPath = await store.saveCover(
        id,
        base64Decode(cover),
        json['coverExt'] as String? ?? 'jpg',
      );
    }
    final book = bookOf(id, (json['meta'] as Map).cast<String, Object?>(), chapters: chapters);
    await store.save(coverPath == null ? book : book.copyWith(coverPath: coverPath));
  }

  static Future<List<int>?> _readFile(String? path) async {
    if (path == null) return null;
    final file = File(path);
    return await file.exists() ? file.readAsBytes() : null;
  }
}
