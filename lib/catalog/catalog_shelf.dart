import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';

/// Готовые книги сервера: список, карточки, обложки и записанный звук глав. Список, карточки
/// и обложки лежат и на устройстве: каталог виден сразу, а скачанное слушается без сети.
class CatalogShelf extends ChangeNotifier {
  CatalogShelf({required this.server, required this.folder, required this.cache});

  final VoiceServer? Function() server;
  final Future<Directory>? folder;
  final PhraseCache? Function() cache;

  /// Отрывок дослушан: id книги каталога. Её страница предлагает подписку или покупку.
  final sampleEnded = ValueNotifier<String?>(null);

  Catalog _list = Catalog.empty;
  Catalog get list => _list;

  /// Почему список не обновился; `null` — всё хорошо.
  VoiceError? _error;
  VoiceError? get error => _error;

  /// Ответил ли уже сервер (или нашлась копия): до этого «пусто» ещё не значит «пусто».
  bool _known = false;
  bool get known => _known;

  bool _closed = false;
  bool _restored = false;
  Future<void>? _loading;

  /// Обновить список. Пока идёт одна загрузка, вторая не начинается.
  Future<void> refresh() => _loading ??= _refresh().whenComplete(() => _loading = null);

  Future<void> _refresh() async {
    if (!_restored) {
      _restored = true;
      final saved = await _read('list.json');
      if (saved != null) _set(Catalog.parse(saved));
    }
    final from = server();
    if (from == null) return;
    try {
      final text = await from.catalog();
      if (!identical(from, server())) return;
      _error = null;
      _set(Catalog.parse(text));
      await _write('list.json', text ?? '{}');
    } on VoiceError catch (e) {
      _error = e;
      _changed();
    }
  }

  void _set(Catalog list) {
    _list = list;
    _known = true;
    _changed();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  // ——— Обложки ———

  final _covers = <String, Future<Uint8List?>>{};

  /// Обложка книги (одна загрузка на книгу); `null` — её нет или нет сети.
  Future<Uint8List?> cover(String id) => _covers[id] ??= _cover(id).then((bytes) {
    if (bytes == null) _covers.remove(id);
    return bytes;
  });

  Future<Uint8List?> _cover(String id) async {
    final file = await _file('$id.cover');
    try {
      final bytes = await server()?.catalogCover(id);
      if (bytes != null) await _save(file, bytes);
      return bytes;
    } on VoiceError {
      return file != null && await file.exists() ? await file.readAsBytes() : null;
    }
  }

  /// Обложка файлом: для плеера и экрана блокировки, пока играет отрывок.
  Future<String?> coverPath(String id) async {
    if (await cover(id) == null) return null;
    final file = await _file('$id.cover');
    return file != null && await file.exists() ? file.path : null;
  }

  // ——— Книги ———

  /// Что известно о книгах каталога: id на сервере → карточка с главами.
  final _books = <String, CatalogBook>{};

  /// Карточка книги с сервера, без связи — с устройства. `null` — книгу убрали.
  Future<CatalogBook?> book(String id) async {
    final saved = _books[id] ?? CatalogBook.parse(await _read('$id.json'));
    try {
      final text = await server()?.catalogBook(id);
      final fresh = CatalogBook.parse(text);
      if (fresh == null) return saved;
      // Подписка кончилась: полная копия на устройстве нужна, чтобы играть скачанное.
      if (fresh.open || saved == null || !saved.open) {
        _books[id] = fresh;
        await _write('$id.json', text!);
      } else {
        _books[id] = saved;
      }
      _changed();
      return fresh;
    } on VoiceError {
      if (saved == null) rethrow;
      _books[id] = saved;
      return saved;
    }
  }

  /// Перед открытием книги библиотеки: узнать, какие главы озвучены. Свою не трогает.
  /// Знакомая книга сеть не ждёт: свежие сведения придут следом.
  Future<void> prepare(Book book) async {
    final id = book.catalog?.id;
    if (id == null || isSample(book)) return;
    final saved = _books[id] ?? CatalogBook.parse(await _read('$id.json'));
    final fresh = this.book(id).then<void>((_) {}, onError: (Object _) {});
    if (saved == null) {
      await fresh.timeout(const Duration(seconds: 8), onTimeout: () {});
    } else {
      _books[id] ??= saved;
    }
  }

  // ——— Отрывок ———

  static const _samplePrefix = 'sample-';

  static String sampleId(String id) => '$_samplePrefix$id';

  /// Книга — бесплатный отрывок: в библиотеке её нет, место в ней не запоминается.
  static bool isSample(Book book) => book.id.startsWith(_samplePrefix);

  // ——— Главы и звук ———

  /// Готова ли глава; `null` — своя книга или пока неизвестно.
  CatalogChapterState? state(Book book, int index) {
    if (isSample(book)) return null;
    final chapters = _books[book.catalog?.id]?.chapters;
    if (chapters == null) return null;
    return index < chapters.length ? chapters[index].state : CatalogChapterState.none;
  }

  /// Главу можно слушать: своя книга — всегда, из каталога — когда озвучена.
  bool available(Book book, int index) {
    final known = state(book, index);
    return known == null || known == CatalogChapterState.ready;
  }

  /// Длина озвученной главы каталога; `null` — неизвестна.
  double? seconds(Book book, int index) {
    if (isSample(book)) return null;
    final chapter = _books[book.catalog?.id]?.chapters.elementAtOrNull(index);
    return chapter == null || chapter.seconds == 0 ? null : chapter.seconds.toDouble();
  }

  /// Ближайшая озвученная глава: эта, следующие, потом с начала.
  int nearest(Book book, int index) {
    final count = book.chapters.length;
    for (var i = 0; i < count; i++) {
      final at = (index + i) % count;
      if (available(book, at)) return at;
    }
    return index;
  }

  /// Записанный звук главы; `null` — своя книга, её читают на лету.
  Recording? recording(Book book, int index) {
    final id = book.catalog?.id;
    if (id == null) return null;
    final info = _books[id];
    final chapters = isSample(book) ? info?.sample : info?.chapters;
    final chapter = book.chapters[index];
    final made = chapters == null || index >= chapters.length
        ? null
        : Recording.of(
            chapters[index],
            chapter.text,
            chapter.paragraphs,
            (part, speech) => _audio(book, index, part, speech.spoken),
          );
    // Готовую книгу на лету не озвучивают: это тратило бы часы слушателя.
    return made ?? Recording.locked(chapter.text.length);
  }

  /// Скачанные части лежат в кеше фраз: второй раз звучат с устройства.
  Future<PhraseAudio> _audio(Book book, int chapter, int part, String text) async {
    final id = book.catalog!.id;
    Future<Uint8List> fetch() {
      final from = server();
      if (from == null) throw const VoiceError(VoiceErrorKind.notResponding);
      return from.catalogAudio(id, chapter, part);
    }

    final cache = this.cache();
    if (cache == null) return PhraseAudio(data: await fetch());
    return cache.audio(
      VoiceServer.catalogCacheKey(id, chapter, part, text),
      text,
      fetch,
      book: isSample(book) ? null : book.id,
    );
  }

  // ——— Файлы ———

  Future<File?> _file(String name) async {
    final root = await folder;
    if (root == null) return null;
    final sep = Platform.pathSeparator;
    return File('${root.path}${sep}catalog$sep$name');
  }

  Future<String?> _read(String name) async {
    try {
      final file = await _file(name);
      return file != null && await file.exists() ? await file.readAsString() : null;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _write(String name, String text) async {
    final file = await _file(name);
    try {
      await file?.parent.create(recursive: true);
      await file?.writeAsString(text);
    } on FileSystemException catch (e) {
      debugPrint('Каталог не сохранился на устройстве: $e');
    }
  }

  Future<void> _save(File? file, Uint8List bytes) async {
    try {
      await file?.parent.create(recursive: true);
      await file?.writeAsBytes(bytes);
    } on FileSystemException catch (e) {
      debugPrint('Обложка не сохранилась на устройстве: $e');
    }
  }

  @override
  void dispose() {
    _closed = true;
    sampleEnded.dispose();
    super.dispose();
  }
}
