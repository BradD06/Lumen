import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'prefs.dart';

/// Разметка книг для музыки по сценам (Брэд, 01.01.2027): один раз, при добавлении книги, сервер
/// Lumen читает её и говорит, где какое настроение. Дальше сервер не нужен: разметка лежит в
/// настройках и уходит на другие устройства вместе с ними.
///
/// Книга уходит по кускам; готовое сохраняется сразу, поэтому закрытое приложение продолжит с того
/// же места. Сервер просыпается минуту-две: первый кусок ждёт его один, остальные идут по нескольку.
class BookMarking extends ChangeNotifier {
  BookMarking({
    required this._prefs,
    required this.book,
    required this.server,
    required this.allowed,
    this.pause = _sleep,
  });

  final Prefs _prefs;

  /// Книга целиком; `null` — её уже удалили.
  final Future<Book?> Function(String id) book;

  /// Сервер, к которому приложение подключено; `null` — пока никакого.
  final VoiceServer? Function() server;

  /// Человек согласился отправлять текст книг серверу.
  final bool Function() allowed;
  final Future<void> Function(Duration) pause;

  static Future<void> _sleep(Duration time) => Future<void>.delayed(time);

  /// Разметка каждой книги — под своим именем; эти имена синхронизируются.
  static const prefix = 'moods.';

  /// Очередь — только этого устройства: второе устройство ту же книгу не размечает.
  static const _queueKey = 'moodsQueue';

  /// Столько кусков сразу.
  static const _together = 6;

  /// Сколько ждать, пока сервер проснётся. Дальше — до следующего запуска или «Слушать»: без
  /// конца стучаться нельзя, каждый стук будит видеокарту.
  static const _waits = [5, 10, 20, 30, 45, 60, 60, 90];

  final _known = <String, (String, BookMoods?)>{};
  var _running = false;
  var _closed = false;

  List<String> get _queue => [
    for (final id in (_prefs.getString(_queueKey) ?? '').split(','))
      if (id.isNotEmpty) id,
  ];

  /// Что известно о книге; `null` — её ещё не размечали.
  BookMoods? of(String bookId) {
    final text = _prefs.getString('$prefix$bookId');
    if (text == null) return null;
    final known = _known[bookId];
    if (known != null && known.$1 == text) return known.$2;
    final moods = BookMoods.decode(text);
    _known[bookId] = (text, moods);
    return moods;
  }

  /// Книга размечается прямо сейчас.
  bool isMarking(String bookId) => _running && _queue.firstOrNull == bookId;

  /// Разметить книгу, если ещё не размечена; [first] — раньше остальных: её открыли.
  void add(String bookId, {bool first = false}) {
    if (!(of(bookId)?.isReady ?? false)) {
      final queue = _queue;
      if (first && queue.firstOrNull != bookId) {
        final rest = queue.where((other) => other != bookId);
        _prefs.setString(_queueKey, [bookId, ...rest].join(','));
      } else if (!queue.contains(bookId)) {
        _prefs.setString(_queueKey, [...queue, bookId].join(','));
      }
    }
    kick();
  }

  /// Продолжить очередь, если можно.
  void kick() {
    if (_running || _closed || _queue.isEmpty || !allowed() || server() == null) return;
    _running = true;
    unawaited(
      _work().catchError((Object error) => debugPrint('Разметка книги: $error')).whenComplete(() {
        _running = false;
        _tell();
      }),
    );
    // Не сразу: просят и посреди построения экрана.
    scheduleMicrotask(_tell);
  }

  void _tell() {
    if (!_closed) notifyListeners();
  }

  Future<void> _work() async {
    while (!_closed) {
      final id = _queue.firstOrNull;
      if (id == null) return;
      if (!await _mark(id)) return;
      // Посреди книги открыли другую: сначала она, эта продолжится с того же места.
      if (_queue.firstOrNull != id && !(of(id)?.isReady ?? true)) continue;
      _prefs.setString(_queueKey, _queue.where((other) => other != id).join(','));
      _tell();
    }
  }

  /// `false` — сейчас не получается, книга остаётся в очереди.
  Future<bool> _mark(String id) async {
    final whole = await book(id);
    if (whole == null) return true;
    final pieces = BookMoods.piecesOf(whole);
    if (pieces.isEmpty) return true;
    var moods = of(id) ?? const BookMoods();
    if (moods.total != pieces.length) moods = BookMoods(total: pieces.length);
    final sent = Queue<Future<List<MoodScene>?>>();
    var next = moods.done;
    while (moods.done < pieces.length) {
      // Первым идёт один кусок: он будит сервер.
      if (sent.isEmpty) sent.add(_ask(pieces[next++].texts));
      final List<MoodScene>? scenes;
      try {
        scenes = await sent.removeFirst();
      } on VoiceError catch (error) {
        debugPrint('Разметка книги: ${error.title} ${error.detail}');
        return false;
      }
      if (_closed) return false;
      moods = moods.plus(pieces[moods.done], scenes ?? const [], total: pieces.length);
      _prefs.setString('$prefix$id', moods.encode());
      _tell();
      if (_queue.firstOrNull != id) return true;
      // Сервер проснулся: дальше по нескольку. Ошибку куска покажет `await`, когда дойдёт до него.
      while (sent.length < _together && next < pieces.length) {
        sent.add(_ask(pieces[next++].texts)..ignore());
      }
    }
    return true;
  }

  Future<List<MoodScene>?> _ask(List<String> texts) async {
    var bad = 0;
    for (var turn = 0; ; turn++) {
      final now = server();
      if (now == null || _closed) throw const VoiceError(VoiceErrorKind.notResponding);
      try {
        final scenes = await now.moods(texts);
        // Негодный ответ — ещё раз; снова негодный — кусок остаётся с прежним настроением.
        if (scenes != null || ++bad > 1) return scenes;
      } on VoiceError catch (error) {
        final wait = switch (error.kind) {
          VoiceErrorKind.starting ||
          VoiceErrorKind.notResponding ||
          VoiceErrorKind.noInternet => _waits.elementAtOrNull(turn),
          _ => null,
        };
        if (wait == null) rethrow;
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
