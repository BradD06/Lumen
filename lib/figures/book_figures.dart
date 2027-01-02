import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart';

import '../narration/prefs.dart';

/// Фигурки за прочитанные книги (Брэд, 02.01.2027). Брэд загружает их в панели сервера и говорит,
/// за какую книгу; кто дочитал или дослушал её в приложении, получает фигурку на полку рядом с
/// книгой. Список и нужные картинки лежат на устройстве: получить фигурку можно и без сети.
class BookFigures extends ChangeNotifier {
  BookFigures({
    required this._prefs,
    required this.server,
    required this.folder,
    this.hold = _never,
    this.onGiven,
    this.delay = const Duration(seconds: 2),
  });

  final Prefs _prefs;
  final VoiceServer? Function() server;
  final Future<Directory>? folder;

  /// Пока `true`, ничего не вручать: с других устройств ещё не пришла полка.
  final bool Function() hold;
  final void Function(List<(BookFigure, Book)> given)? onGiven;

  /// Сколько ждать после изменений: они приходят пачкой.
  final Duration delay;

  static bool _never() => false;

  /// Кому что вручено: `figure.<id>` → имя картинки. Эти имена синхронизируются: фигурка, которую
  /// с полки убрали, второй раз сама не вернётся ни на одном устройстве.
  static const prefix = 'figure.';

  /// Только что вручённые: главный экран поздравляет и очищает.
  final arrived = ValueNotifier<List<(BookFigure, Book)>>(const []);

  BookStore? _store;
  List<BookFigure> _list = const [];
  List<Book> _books = const [];
  Set<String> _onShelf = const {};
  var _subs = <StreamSubscription<Object?>>[];
  final _pictures = <String, Uint8List>{};
  Timer? _soon;
  Future<void>? _loading;
  var _checking = false;
  var _again = false;
  var _restored = false;
  var _closed = false;

  void attach(BookStore store) {
    if (_store != null || _closed) return;
    _store = store;
    _subs = [
      store.watchBooks().listen((books) {
        _books = books;
        _checkSoon();
      }),
      // Дату «Дочитано» книга получает, когда дошла до конца (`noteFinished`).
      store.watchInfos().listen((_) => _checkSoon()),
      store.watchShelves().listen((shelves) {
        _onShelf = {for (final shelf in shelves) ...shelf.pictures};
        _tell();
      }),
    ];
    unawaited(refresh());
  }

  /// Фигурка за книгу; `null` — за неё не дают.
  BookFigure? of(Book book) => _list.where((f) => f.isFor(book.title, book.author)).firstOrNull;

  bool isGiven(BookFigure figure) => _prefs.getString('$prefix${figure.id}') != null;

  /// Вручённая фигурка стоит на полке.
  bool isOnShelf(BookFigure figure) => _onShelf.contains(_prefs.getString('$prefix${figure.id}'));

  /// Картинка, если она уже на устройстве.
  Uint8List? picture(BookFigure figure) => _pictures[figure.hash];

  /// Обновить список с сервера. Пока идёт одна загрузка, вторая не начинается.
  Future<void> refresh() => _loading ??= _refresh().whenComplete(() => _loading = null);

  Future<void> _refresh() async {
    if (!_restored) {
      _restored = true;
      final saved = await _file('list.json');
      if (saved != null && await saved.exists()) {
        _set(BookFigure.parseList(await saved.readAsString()));
      }
    }
    try {
      final text = await server()?.figures();
      // Сервер фигурок не знает (свой, домашний) — остаётся прежний список.
      if (text == null || _closed) return;
      _set(BookFigure.parseList(text));
      await _write('list.json', utf8.encode(text));
    } on VoiceError catch (error) {
      debugPrint('Фигурки: ${error.title}');
    }
  }

  void _set(List<BookFigure> list) {
    _list = list;
    _tell();
    _checkSoon();
  }

  void _tell() {
    if (!_closed) notifyListeners();
  }

  void _checkSoon() {
    if (_list.isEmpty || _closed) return;
    _soon?.cancel();
    _soon = Timer(delay, () => unawaited(check()));
  }

  /// Скачать картинки обещанных фигурок и вручить те, чьи книги дочитаны.
  Future<void> check() async {
    _again = true;
    if (_checking) return;
    _checking = true;
    try {
      while (_again && !_closed) {
        _again = false;
        await _check();
      }
    } catch (error) {
      debugPrint('Фигурки: $error');
    } finally {
      _checking = false;
    }
  }

  Future<void> _check() async {
    final store = _store;
    if (store == null) return;
    // Своя отметка «Дочитана» не считается: фигурку дают за чтение в приложении.
    final finished = await store.finishedBooks();
    final given = <(BookFigure, Book)>[];
    for (final figure in _list) {
      final books = [
        for (final book in _books)
          if (figure.isFor(book.title, book.author)) book,
      ];
      if (books.isEmpty) continue;
      final bytes = await _load(figure);
      if (_closed) return;
      final book = books.where((b) => finished.contains(b.id)).firstOrNull;
      if (bytes == null || book == null || hold() || isGiven(figure)) continue;
      await _put(figure, book, bytes);
      given.add((figure, book));
    }
    if (given.isEmpty || _closed) return;
    arrived.value = [...arrived.value, ...given];
    onGiven?.call(given);
    _tell();
  }

  /// Вернуть вручённую фигурку, если её убрали с полки.
  Future<bool> putBack(BookFigure figure, Book book) async {
    final bytes = await _load(figure);
    if (bytes == null || _closed) return false;
    await _put(figure, book, bytes);
    return true;
  }

  Future<void> _put(BookFigure figure, Book book, Uint8List bytes) async {
    final store = _store!;
    final name = await store.savePicture(bytes, extension: 'png');
    final shelf = Shelf.common(await store.watchShelves().first, await store.watchBooks().first);
    if (!shelf.pictures.contains(name)) {
      final at = shelf.items.indexWhere((i) => i.bookId == book.id);
      final items = [...shelf.items];
      items.insert(
        at < 0 ? items.length : at + 1,
        ShelfItem.figure(
          Figure(picture: name, aspect: figure.aspect),
          group: at < 0 ? null : items[at].group,
        ),
      );
      await store.saveShelf(shelf.copyWith(items: items));
    }
    _prefs.setString('$prefix${figure.id}', name);
  }

  Future<Uint8List?> _load(BookFigure figure) async {
    final known = _pictures[figure.hash];
    if (known != null) return known;
    try {
      final name = '${figure.id}-${figure.hash}.png';
      final file = await _file(name);
      var bytes = file != null && await file.exists() ? await file.readAsBytes() : null;
      if (bytes == null) {
        bytes = await server()?.figurePicture(figure.id, figure.hash);
        if (bytes == null || bytes.isEmpty) return null;
        await _write(name, bytes);
      }
      _pictures[figure.hash] = bytes;
      _tell();
      return bytes;
    } on VoiceError catch (error) {
      debugPrint('Фигурка не скачалась: ${error.title}');
      return null;
    }
  }

  Future<File?> _file(String name) async {
    final root = await folder;
    final sep = Platform.pathSeparator;
    return root == null ? null : File('${root.path}${sep}figures$sep$name');
  }

  Future<void> _write(String name, Uint8List bytes) async {
    try {
      final file = await _file(name);
      await file?.parent.create(recursive: true);
      await file?.writeAsBytes(bytes, flush: true);
    } on FileSystemException catch (error) {
      debugPrint('Фигурка не сохранилась на устройстве: $error');
    }
  }

  @override
  void dispose() {
    _closed = true;
    _soon?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    arrived.dispose();
    super.dispose();
  }
}
