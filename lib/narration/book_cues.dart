import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'book_voicing.dart' show hostOf;
import 'prefs.dart';

/// Интонации книги заранее (Брэд, 02.01.2027): при первом открытии книги сервер голоса проходит её
/// целиком и решает, где шёпот, крик, вздох или пауза. Решения лежат на сервере, и во время
/// прослушивания он на это время не тратит. Не дошли до какого-то места — сервер решит там на ходу.
///
/// Книга уходит по кускам; готовые главы записаны, поэтому закрытое приложение продолжит с той же.
class BookCues extends ChangeNotifier {
  BookCues({
    required this._prefs,
    required this.book,
    required this.server,
    required this.allowed,
    required this.textOf,
    this.onReady,
    this.onActive,
    this.pause = _sleep,
  });

  final Prefs _prefs;

  /// Книга целиком; `null` — её уже удалили.
  final Future<Book?> Function(String id) book;
  final VoiceServer? Function() server;

  /// Человек согласился отправлять текст книг серверу.
  final bool Function() allowed;

  /// Глава теми же частями, какими её просит диктор; `null` — её прочтёт другой голос.
  final ({String? language, List<String> parts})? Function(Book book, int chapter, VoiceServer)
  textOf;

  /// Книга размечена; сколько времени это заняло.
  final void Function(Book book, Duration took)? onReady;

  /// Работа началась или кончилась.
  final void Function(bool active)? onActive;
  final Future<void> Function(Duration) pause;

  static Future<void> _sleep(Duration time) => Future<void>.delayed(time);

  static const _prefix = 'cues.';
  static const _queueKey = 'cuesQueue';

  /// Знаков и частей в одном куске: полоса прогресса двигается раз в несколько секунд.
  static const _chars = 8000;
  static const _parts = 40;

  /// Сколько ждать сервер, пока он проснётся; дальше — до следующего открытия книги.
  static const _waits = [5, 10, 20, 30, 45, 60, 60, 90];

  /// Серверы, которые книги заранее не размечают.
  final _without = <String>{};

  var _running = false;
  var _closed = false;
  var _stuck = false;
  var _awake = false;

  /// Сколько кусков подряд пропущено: нейросеть на сервере о них не ответила.
  var _skipped = 0;
  var _share = 0.0;
  Future<void>? _run;

  List<String> get _queue => [
    for (final id in (_prefs.getString(_queueKey) ?? '').split(','))
      if (id.isNotEmpty) id,
  ];

  String? _key(String id) => switch (server()) {
    final s? => '$_prefix${hostOf(s.link)}|$id',
    null => null,
  };

  int _done(String key) => int.tryParse((_prefs.getString(key) ?? '').split('/').first) ?? 0;

  /// Все интонации книги уже на нынешнем сервере.
  bool isReady(String id) {
    final key = _key(id);
    final parts = key == null ? const <String>[] : (_prefs.getString(key) ?? '').split('/');
    return parts.length == 2 && parts[0] == parts[1];
  }

  /// Книга размечается прямо сейчас, и сервер на связи (или просыпается).
  bool isMarking(String id) => _running && !_stuck && _queue.firstOrNull == id;

  /// Сервер уже проснулся и отвечает.
  bool get awake => _awake;

  /// Какая часть открытой книги размечена, 0…1.
  double get share => _share;

  /// Книгу открыли: она размечается первой.
  void add(String id) {
    if (!isReady(id)) {
      final queue = _queue;
      if (queue.firstOrNull != id) {
        _prefs.setString(_queueKey, [id, ...queue.where((other) => other != id)].join(','));
        _share = 0;
      }
    }
    kick();
  }

  /// Озвучку книги очистили: при следующем открытии интонации проверяются заново.
  void forget(String id) {
    for (final key in _prefs.keys.toList()) {
      if (key.startsWith(_prefix) && key.endsWith('|$id')) _prefs.setString(key, '');
    }
  }

  /// Продолжить очередь, если можно. Возвращает работу, которая идёт.
  Future<void> kick() {
    final now = server();
    if (_running ||
        _closed ||
        _queue.isEmpty ||
        !allowed() ||
        now == null ||
        _without.contains(hostOf(now.link))) {
      return _run ?? Future.value();
    }
    _running = true;
    _stuck = _awake = false;
    _skipped = 0;
    _share = 0;
    onActive?.call(true);
    _run = _work().catchError((Object error) => debugPrint('Интонации книги: $error')).whenComplete(
      () {
        _running = false;
        _run = null;
        if (_closed) return;
        onActive?.call(false);
        notifyListeners();
      },
    );
    notifyListeners();
    return _run!;
  }

  Future<void> _work() async {
    while (!_closed) {
      final id = _queue.firstOrNull;
      if (id == null) return;
      final clock = Stopwatch()..start();
      final whole = await book(id);
      if (whole != null && whole.chapters.isNotEmpty && whole.catalog == null) {
        final done = await _mark(whole);
        if (_closed || done == null) return;
        if (!done) continue;
      }
      _prefs.setString(_queueKey, _queue.where((other) => other != id).join(','));
      if (whole != null && isReady(id)) onReady?.call(whole, clock.elapsed);
      if (!_closed) notifyListeners();
    }
  }

  /// `true` — готово, `false` — открыли другую книгу, `null` — сейчас не получается.
  Future<bool?> _mark(Book book) async {
    final chapters = book.chapters;
    final total = chapters.fold(0, (n, c) => n + c.text.length);
    final key = _key(book.id);
    if (key == null) return null;
    final from = _done(key).clamp(0, chapters.length);
    var passed = 0;
    void show(int chars) {
      _share = total == 0 ? 1 : (chars / total).clamp(0.0, 1.0);
      if (!_closed) notifyListeners();
    }

    for (final (i, chapter) in chapters.indexed) {
      if (i >= from) {
        if (_key(book.id) != key) return false; // сменили сервер
        // Книга делится на части долго: экран между главами не замирает.
        await Future<void>.delayed(Duration.zero);
        final now = server();
        if (now == null || _closed) return null;
        final text = textOf(book, i, now);
        var sent = 0;
        for (final parts in _pieces(text?.parts ?? const [])) {
          if (!await _ask(key, book.id, parts, text!.language)) return null;
          if (_queue.firstOrNull != book.id) return false;
          sent += parts.fold(0, (n, p) => n + p.length);
          show(passed + sent.clamp(0, chapter.text.length));
        }
        _prefs.setString(key, '${i + 1}/${chapters.length}');
      }
      passed += chapter.text.length;
      if (i >= from - 1) show(passed);
    }
    return true;
  }

  static Iterable<List<String>> _pieces(List<String> parts) sync* {
    var piece = <String>[];
    var size = 0;
    for (final part in parts) {
      if (piece.isNotEmpty && (size + part.length > _chars || piece.length >= _parts)) {
        yield piece;
        piece = [];
        size = 0;
      }
      piece.add(part);
      size += part.length;
    }
    if (piece.isNotEmpty) yield piece;
  }

  /// `false` — дальше не получается: сервер молчит или книги не размечает.
  Future<bool> _ask(String key, String id, List<String> parts, String? language) async {
    for (var turn = 0; ; turn++) {
      final now = server();
      if (now == null || _closed || _key(id) != key) return false;
      try {
        await now.prepareMarks(parts, language: language, book: id);
        _awake = true;
        _stuck = false;
        _skipped = 0;
        return true;
      } on VoiceError catch (error) {
        if (error.status == 404) _without.add(hostOf(now.link));
        // С самим куском что-то не так: его интонации сервер решит при чтении.
        if (const {400, 413}.contains(error.status)) return true;
        final wait = switch (error.kind) {
          VoiceErrorKind.starting ||
          VoiceErrorKind.notResponding ||
          VoiceErrorKind.noInternet => _waits.elementAtOrNull(turn),
          _ => null,
        };
        // Сервер работает, а этот кусок ему не даётся: дальше без него, но не без конца.
        if (_awake && error.kind == VoiceErrorKind.starting && turn >= 4 && _skipped < 2) {
          _skipped++;
          return true;
        }
        if (wait == null) {
          debugPrint('Интонации книги: ${error.title} ${error.detail}');
          return false;
        }
        // Сервер не просыпается, а молчит: «Слушать» из-за этого не держим.
        _stuck = error.kind != VoiceErrorKind.starting;
        if (!_closed) notifyListeners();
        await pause(Duration(seconds: wait));
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
