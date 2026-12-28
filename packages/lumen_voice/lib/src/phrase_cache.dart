import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'speech_alignment.dart';
import 'speech_timing.dart';

/// Звук одной фразы и время её слов (`null` — не посчиталось, плеер разложит слова
/// равномерно по длительности, `SpeechTiming.estimated`).
final class PhraseAudio {
  const PhraseAudio({required this.data, this.words});

  final Uint8List data;
  final List<SpeechWord>? words;

  bool get isWave => AudioLevels.isWave(data);

  /// Расширение файла: сервер присылает mp3 или wav.
  String get extension => isWave ? 'wav' : 'mp3';

  /// Длительность в секундах, если её видно по самому файлу.
  double? get duration => AudioLevels.duration(data);
}

/// Время слов по звуку. По умолчанию — только для wav (`SpeechAlignment.words`);
/// плеер может подставить свой разбор mp3.
typedef WordAligner = List<SpeechWord>? Function(String text, Uint8List audio);

/// Озвученные фразы на устройстве: второй раз та же фраза не просится у сервера.
/// Файлы `<ключ>.mp3` (или `.wav`) и `<ключ>.words.json`; фразы книги — в своей папке
/// `books/<книга>/`, чтобы их можно было стереть из меню книги («Очистить озвучку»).
/// Сервер готовый звук не хранит (Брэд, 21.12.2026): озвучка книги живёт здесь.
/// Давно не звучавшие файлы удаляются, когда кеш перерастает `limit`.
final class PhraseCache {
  PhraseCache(this.directory, {this.limit = defaultLimit, WordAligner? align})
    : _align = align ?? SpeechAlignment.words;

  /// Около 70 часов озвучки в mp3: несколько книг целиком.
  static const defaultLimit = 2 * 1024 * 1024 * 1024;

  final Directory directory;
  final int limit;

  /// Книги, озвученные заранее целиком: их звук не вытесняется и в [limit] не считается,
  /// его стирает только человек («Очистить озвучку»).
  Set<String> pinned = const {};
  final WordAligner _align;

  /// Одна загрузка на фразу: две просьбы одного и того же ждут один ответ.
  final _inFlight = <String, Future<PhraseAudio>>{};
  var _writesSinceTrim = 0;

  /// Фраза из кеша или из `fetch`. Загрузка не отменяется вместе с тем, кто её попросил
  /// (пауза, переход, смена главы): звук всегда дописывается в кеш.
  /// [book] — id книги: фраза ляжет в её папку.
  Future<PhraseAudio> audio(
    String key,
    String text,
    Future<Uint8List> Function() fetch, {
    String? book,
  }) {
    final running = _inFlight[key];
    if (running != null) return running;
    // Скобки, а не `=>`: `remove` вернул бы саму загрузку, и она ждала бы себя.
    final future = _load(key, text, fetch, book).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  Future<PhraseAudio> _load(
    String key,
    String text,
    Future<Uint8List> Function() fetch,
    String? book,
  ) async {
    final cached = await read(key, text, book: book);
    if (cached != null) return cached;
    final data = await fetch();
    final audio = PhraseAudio(data: data, words: _align(text, data));
    await write(key, audio, book: book);
    return audio;
  }

  /// Имена всех фраз на устройстве, которые подходят книге [book]: для целой книги это быстрее,
  /// чем спрашивать [has] о каждой.
  Future<Set<String>> keys(String book) async {
    final result = <String>{};
    for (final folder in _folders(book)) {
      if (!await folder.exists()) continue;
      await for (final e in folder.list()) {
        if (e is! File) continue;
        final name = e.path.split(Platform.pathSeparator).last.split('/').last;
        if (name.endsWith('.mp3') || name.endsWith('.wav')) {
          result.add(name.substring(0, name.length - 4));
        }
      }
    }
    return result;
  }

  /// Фраза уже лежит в кеше.
  Future<bool> has(String key, {String? book}) async {
    for (final folder in _folders(book)) {
      for (final ext in const ['mp3', 'wav']) {
        if (await _file(folder, key, ext).exists()) return true;
      }
    }
    return false;
  }

  /// Фраза из кеша; `null`, если её нет. Без времени слов оно один раз считается по звуку.
  /// Ищется в папке книги, потом в общей (там лежат фразы, озвученные до папок по книгам).
  Future<PhraseAudio?> read(String key, String text, {String? book}) async {
    for (final folder in _folders(book)) {
      final found = await _read(folder, key, text);
      if (found != null) return found;
    }
    return null;
  }

  Future<PhraseAudio?> _read(Directory folder, String key, String text) async {
    for (final ext in const ['mp3', 'wav']) {
      final file = _file(folder, key, ext);
      if (!await file.exists()) continue;
      final data = await file.readAsBytes();
      if (data.isEmpty) continue;
      _touch(file);
      final wordsFile = _wordsFile(folder, key);
      List<SpeechWord>? words;
      if (await wordsFile.exists()) {
        words = _decodeWords(await wordsFile.readAsString());
        _touch(wordsFile);
      }
      if (words == null) {
        words = _align(text, data);
        await _saveWords(folder, key, words);
      }
      return PhraseAudio(data: data, words: words);
    }
    return null;
  }

  /// Звук фразы как есть, без времени слов; `null` — её нет.
  Future<PhraseAudio?> sound(String key, {String? book}) async {
    for (final folder in _folders(book)) {
      for (final ext in const ['mp3', 'wav']) {
        final file = _file(folder, key, ext);
        if (!await file.exists()) continue;
        final data = await file.readAsBytes();
        if (data.isNotEmpty) return PhraseAudio(data: data);
      }
    }
    return null;
  }

  /// Стереть фразы [keys] книги.
  Future<void> remove(String book, Set<String> keys) async {
    final folder = _bookFolder(book);
    for (final key in keys) {
      for (final file in [
        _file(folder, key, 'mp3'),
        _file(folder, key, 'wav'),
        _wordsFile(folder, key),
      ]) {
        if (await file.exists()) await file.delete();
      }
    }
  }

  /// Не вытеснять озвучку книги, как у [pinned]: метка лежит в её папке, поэтому её видит и
  /// работа в фоне. «Очистить озвучку» стирает и метку.
  Future<void> keep(String book, bool on) async {
    final file = File('${_bookFolder(book).path}/$_keepName');
    if (on == await file.exists()) return;
    on ? await file.create(recursive: true) : await file.delete();
  }

  static const _keepName = 'keep';

  Future<void> write(String key, PhraseAudio audio, {String? book}) async {
    final folder = _folders(book).first;
    await folder.create(recursive: true);
    final file = _file(folder, key, audio.extension);
    final temp = File('${file.path}.part');
    await temp.writeAsBytes(audio.data, flush: true);
    await temp.rename(file.path);
    await _saveWords(folder, key, audio.words);
    if (++_writesSinceTrim >= 20) {
      _writesSinceTrim = 0;
      await trim();
    }
  }

  /// Сколько байт занимает кеш (для строки «Кеш голоса: 120 МБ» в настройках);
  /// с [book] — только озвучка этой книги.
  Future<int> size({String? book}) async {
    var total = 0;
    for (final file in await _files(book == null ? directory : _bookFolder(book))) {
      total += await file.length();
    }
    return total;
  }

  /// «Очистить кеш»: после обновления сервера голоса фразы могут звучать иначе.
  Future<void> clear() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  /// «Очистить озвучку» в меню книги и удаление книги: стереть фразы только этой книги.
  Future<void> clearBook(String book) async {
    final folder = _bookFolder(book);
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  /// Удаляет самые давние файлы, пока кеш больше `limit`. Книги из [pinned] не трогает.
  Future<void> trim() async {
    final all = await _files(directory);
    final kept = {
      for (final book in pinned) _bookFolder(book).uri.pathSegments.lastNonEmpty,
      for (final f in all)
        if (f.uri.pathSegments.last == _keepName) f.parent.uri.pathSegments.lastNonEmpty,
    };
    final files = [
      for (final f in all)
        if (!kept.contains(f.parent.uri.pathSegments.lastNonEmpty)) f,
    ];
    final stats = <(File, FileStat)>[for (final f in files) (f, await f.stat())];
    var total = stats.fold<int>(0, (sum, s) => sum + s.$2.size);
    if (total <= limit) return;
    stats.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (file, stat) in stats) {
      if (total <= limit * 0.9) break;
      try {
        await file.delete();
        total -= stat.size;
      } on FileSystemException {
        // Файл уже удалили.
      }
    }
  }

  Future<List<File>> _files(Directory folder) async {
    if (!await folder.exists()) return const [];
    return [
      await for (final e in folder.list(recursive: true))
        if (e is File) e,
    ];
  }

  /// Папка книги: id книги может быть любым, в имя папки идут только безопасные знаки.
  Directory _bookFolder(String book) {
    final safe = book.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return Directory('${directory.path}/books/$safe');
  }

  /// Где искать фразу: сначала папка книги, потом общая.
  List<Directory> _folders(String? book) => [
    if (book != null && book.isNotEmpty) _bookFolder(book),
    directory,
  ];

  File _file(Directory folder, String key, String ext) => File('${folder.path}/$key.$ext');
  File _wordsFile(Directory folder, String key) => File('${folder.path}/$key.words.json');

  Future<void> _saveWords(Directory folder, String key, List<SpeechWord>? words) async {
    if (words == null) return;
    await folder.create(recursive: true);
    await _wordsFile(folder, key).writeAsString(jsonEncode([for (final w in words) w.toJson()]));
  }

  static List<SpeechWord>? _decodeWords(String json) {
    try {
      final list = jsonDecode(json) as List;
      return [for (final item in list) SpeechWord.fromJson((item as Map).cast<String, Object?>())];
    } catch (_) {
      return null;
    }
  }

  /// Свежая дата: давно не звучавшие фразы удаляются первыми.
  static void _touch(File file) {
    try {
      file.setLastModifiedSync(DateTime.now());
    } on FileSystemException {
      // Не страшно: удалится чуть раньше.
    }
  }
}

extension on List<String> {
  /// Имя папки: у её адреса в конце бывает пустая часть.
  String get lastNonEmpty => lastWhere((part) => part.isNotEmpty, orElse: () => '');
}
