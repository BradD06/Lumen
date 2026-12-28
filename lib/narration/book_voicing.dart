import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'ready_notice.dart';

/// Главы, которые попросили озвучить заранее (Брэд, 28.12.2026), и как это идёт.
final class VoicingJob {
  VoicingJob({
    required this.id,
    required this.bookId,
    required this.title,
    required this.chapters,
    required this.voice,
    required this.voiceName,
    required this.host,
    this.whole = false,
    this.order,
    this.state = VoicingState.going,
    this.stopped = '',
    this.total = 0,
    this.voiced = 0,
    Set<String>? bad,
  }) : bad = bad ?? {};

  final String id;
  final String bookId;
  final String title;

  /// Номера глав.
  final List<int> chapters;

  /// После этих глав книга озвучена вся.
  final bool whole;
  final String voice;
  final String voiceName;

  /// Какой сервер озвучивает: переключились на другой — заказ остаётся у прежнего.
  final String host;

  /// Номер заказа на сервере; `null` — ещё не отправлен или сервер заказов не берёт.
  String? order;
  VoicingState state;

  /// Почему остановилось.
  String stopped;

  /// Частей всего и готовых.
  int total;
  int voiced;

  /// Части, которые озвучить не вышло: их попросят, когда до них дойдёт голос.
  final Set<String> bad;

  // Только на этот запуск.

  /// Сервер заказов не берёт: приложение просит фразы само, пока открыто.
  var onDevice = false;

  /// Чего ждёт сейчас («Нет интернета»); пусто — идёт.
  var waiting = '';
  Duration? left;
  final _told = <String>{};
  var _resent = 0;

  bool get going => state == VoicingState.going;
  double get progress => total == 0 ? 0 : (voiced / total).clamp(0.0, 1.0);

  Map<String, Object?> toJson() => {
    'id': id,
    'book': bookId,
    'title': title,
    'chapters': chapters,
    'whole': whole,
    'voice': voice,
    'voiceName': voiceName,
    'host': host,
    'order': order,
    'state': state.name,
    'stopped': stopped,
    'total': total,
    'voiced': voiced,
    'bad': bad.toList(),
  };

  static VoicingJob? fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'book': final String book,
      'title': final String title,
      'chapters': final List<Object?> chapters,
      'voice': final String voice,
      'host': final String host,
    }) {
      final order = json['order'];
      final bad = json['bad'];
      return VoicingJob(
        id: id,
        bookId: book,
        title: title,
        chapters: chapters.whereType<int>().toList(),
        whole: json['whole'] == true,
        voice: voice,
        voiceName: '${json['voiceName'] ?? ''}',
        host: host,
        order: order is String ? order : null,
        state:
            VoicingState.values.where((s) => s.name == json['state']).firstOrNull ??
            VoicingState.going,
        stopped: '${json['stopped'] ?? ''}',
        total: json['total'] is int ? json['total']! as int : 0,
        voiced: json['voiced'] is int ? json['voiced']! as int : 0,
        bad: bad is List ? bad.whereType<String>().toSet() : null,
      );
    }
    return null;
  }
}

enum VoicingState { going, done, stopped }

/// Список просьб на диске: его читает и приложение, и работа в фоне (`voicing_background.dart`).
final class VoicingFile {
  const VoicingFile(this.file);

  final File file;

  Future<List<VoicingJob>> read() async {
    try {
      final json = jsonDecode(await file.readAsString());
      return [for (final item in json as List) ?VoicingJob.fromJson(item)];
    } catch (_) {
      return []; // ещё ничего не просили
    }
  }

  Future<void> write(List<VoicingJob> jobs) async {
    final temp = File('${file.path}.part');
    await temp.writeAsString(jsonEncode([for (final j in jobs) j.toJson()]), flush: true);
    await temp.rename(file.path);
  }
}

/// Имя сервера для просьбы: адрес с портом, как в кеше фраз.
String hostOf(ServerLink link) =>
    link.baseUrl.hasPort ? '${link.baseUrl.host}:${link.baseUrl.port}' : link.baseUrl.host;

/// Выбранные главы книги для сервера голоса: части с именами фраз в кеше.
typedef VoicingText = ({String? author, String? language, List<OrderChapter> chapters});

/// Озвучка глав заранее. Свой сервер получает заказ целиком и озвучивает его сам, даже когда
/// приложение закрыто; готовое скачивается в кеш книги, и она звучит без интернета. Общий сервер
/// Lumen заказов не берёт (он засыпает без запросов): там приложение просит фразы само, пока
/// открыто, и часы считаются как при прослушивании.
class BookVoicing extends ChangeNotifier {
  BookVoicing({
    required this.linkOf,
    required this.cache,
    required this.phrases,
    this.file,
    this.listening = _never,
    this.starving = _never1,
    this.makeServer = VoiceServer.new,
    this.onReady = ReadyNotice.bookVoiced,
    this.onActive,
    this.every = const Duration(seconds: 20),
  });

  static bool _never(String _) => false;
  static bool _never1() => false;

  /// Сервер по имени из просьбы; `null` — его убрали из списка.
  final Future<ServerLink?> Function(String host) linkOf;
  final Future<PhraseCache?> Function() cache;

  /// Фразы выбранных глав; `null` — книги уже нет.
  final Future<VoicingText?> Function(VoicingJob job, VoiceServer server) phrases;
  final Future<File>? file;

  /// Книгу слушают прямо сейчас: диктор тоже скачивает её фразы.
  final bool Function(String bookId) listening;

  /// Диктор ждёт фразу: просить свои рано.
  final bool Function() starving;
  VoiceServer Function(ServerLink link) makeServer;
  Future<void> Function(VoicingJob job) onReady;

  /// Есть ли что доделывать, пока приложение закрыто.
  final void Function(bool active)? onActive;
  final Duration every;

  final _jobs = <VoicingJob>[];
  final _servers = <String, VoiceServer>{};
  VoicingFile? _file;
  Future<void>? _opened;
  Future<void>? _running;
  Timer? _timer;
  Completer<void>? _nap;
  Completer<void>? _pass;
  var _kicked = false;
  var _closed = false;

  List<VoicingJob> get jobs => List.unmodifiable(_jobs);

  /// Что идёт или остановилось у книги.
  List<VoicingJob> openOf(String bookId) => [
    for (final j in _jobs)
      if (j.bookId == bookId && j.state != VoicingState.done) j,
  ];

  /// Прочитать прошлые просьбы и продолжить.
  Future<void> start() => _opened ??= () async {
    final file = await this.file;
    if (file != null) {
      _file = VoicingFile(file);
      _jobs.insertAll(0, await _file!.read());
    }
    if (_closed) return;
    await _pin();
    if (_jobs.isNotEmpty) notifyListeners();
    _go();
  }();

  /// Попросить озвучить главы [chapters] книги. [whole] — после них озвучена вся книга.
  Future<void> ask(
    Book book,
    List<int> chapters, {
    required String voice,
    required String voiceName,
    required ServerLink link,
    bool whole = false,
  }) async {
    await start();
    _jobs.add(
      VoicingJob(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        bookId: book.id,
        title: book.title,
        chapters: [...chapters]..sort(),
        whole: whole,
        voice: voice,
        voiceName: voiceName,
        host: hostOf(link),
      ),
    );
    await _changed();
    unawaited(ReadyNotice.ask());
    _go();
  }

  /// «Продолжить» после остановки.
  Future<void> resume(String bookId) async {
    for (final job in openOf(bookId)) {
      if (job.state != VoicingState.stopped) continue;
      job
        ..state = VoicingState.going
        ..stopped = ''
        ..order = null
        .._resent = 0;
    }
    await _changed();
    _go();
  }

  /// «Отменить»: сервер бросает заказ, скачанное остаётся.
  Future<void> cancel(String bookId) => _drop((j) => j.bookId == bookId && j.state != .done);

  /// Озвучку книги стёрли или книгу удалили.
  Future<void> forget(String bookId) => _drop((j) => j.bookId == bookId);
  Future<void> forgetAll() => _drop((_) => true);

  Future<void> _drop(bool Function(VoicingJob job) which) async {
    await start();
    final gone = _jobs.where(which).toList();
    if (gone.isEmpty) return;
    _jobs.removeWhere(gone.contains);
    await _changed();
    for (final job in gone) {
      final order = job.order;
      if (order == null || job.state == VoicingState.done) continue;
      // Сервер недоступен — не страшно: через месяц он сотрёт заказ сам.
      unawaited(
        _server(job)
            .then((server) => server?.cancelOrder(order))
            .catchError((Object _) {}, test: (e) => e is VoiceError),
      );
    }
  }

  /// Проверить сейчас и дождаться, пока готовое скачается (работа в фоне просит об этом
  /// живое приложение).
  Future<void> checkNow() async {
    await start();
    if (!_jobs.any((j) => j.going)) return;
    final pass = _pass ??= Completer<void>();
    _go();
    await pass.future;
  }

  void _go() {
    if (_closed || !_jobs.any((j) => j.going)) return;
    _kicked = true;
    _wake();
    _running ??= _run().whenComplete(() {
      _running = null;
      if (_kicked) _go(); // попросили, пока прошлый круг заканчивался
    });
  }

  Future<void> _run() async {
    while (!_closed && _jobs.any((j) => j.going)) {
      _kicked = false;
      final waited = _pass;
      var moved = false;
      for (final job in _jobs.where((j) => j.going).toList()) {
        if (_closed) return;
        moved = await _step(job) || moved;
      }
      if (waited != null) {
        waited.complete();
        if (identical(_pass, waited)) _pass = null;
      }
      if (_closed) return;
      if (!moved && !_kicked && _jobs.any((j) => j.going)) await _sleep();
    }
    _pass?.complete();
    _pass = null;
  }

  bool _alive(VoicingJob job) => !_closed && job.going && _jobs.contains(job);

  /// Один шаг просьбы. `true` — сразу продолжать, не дожидаясь следующей проверки.
  Future<bool> _step(VoicingJob job) async {
    try {
      final server = await _server(job);
      final cache = await this.cache();
      if (!_alive(job)) return false;
      if (server == null || cache == null) {
        await _stop(job, 'Сервер, который озвучивал книгу, убрали из списка.');
        return false;
      }
      return job.order == null
          ? await _begin(job, server, cache)
          : await _collect(job, server, cache);
    } on VoiceError catch (error) {
      if (!_alive(job)) return false;
      if (error.isTemporary) {
        _wait(job, error.title);
      } else {
        await _stop(job, error.kind == VoiceErrorKind.limit ? _limit : _reason(error));
      }
    } on FileSystemException {
      if (_alive(job)) await _stop(job, 'Не получилось записать звук: проверьте место на диске.');
    }
    return false;
  }

  static const _limit =
      'Бесплатные часы этого месяца кончились. Озвученное осталось на устройстве, '
      'дальше — по подписке или с 1-го числа.';

  static String _reason(VoiceError error) =>
      error.detail.isEmpty ? '${error.title}.' : '${error.title}: ${error.detail}';

  /// Чего ещё нет на устройстве, по главам.
  Future<VoicingText?> _missing(VoicingJob job, VoiceServer server, PhraseCache cache) async {
    final all = await phrases(job, server);
    if (all == null) return null;
    final have = await cache.keys(job.bookId);
    final missing = <OrderChapter>[];
    final total = <String>{};
    final wanted = <String>{};
    for (final chapter in all.chapters) {
      total.addAll(chapter.parts.keys);
      final parts = {
        for (final MapEntry(:key, :value) in chapter.parts.entries)
          if (!have.contains(key) && !job.bad.contains(key) && wanted.add(key)) key: value,
      };
      if (parts.isNotEmpty) {
        missing.add((index: chapter.index, title: chapter.title, parts: parts));
      }
    }
    job
      ..total = total.length
      ..voiced = total.length - wanted.length;
    return (author: all.author, language: all.language, chapters: missing);
  }

  /// Заказа ещё нет: отправить то, чего не хватает, или озвучить самим.
  Future<bool> _begin(VoicingJob job, VoiceServer server, PhraseCache cache) async {
    final missing = await _missing(job, server, cache);
    if (!_alive(job)) return false;
    if (missing == null) {
      await _drop((j) => identical(j, job));
      return false;
    }
    if (missing.chapters.isEmpty) {
      await _done(job);
      return false;
    }
    if (!job.onDevice) {
      final order = await server.addOrder(
        ref: job.id,
        book: job.bookId,
        title: job.title,
        author: missing.author,
        voice: job.voice,
        language: missing.language,
        chapters: missing.chapters,
      );
      if (order != null) {
        if (!_alive(job)) {
          // Пока отправляли текст, озвучку отменили.
          unawaited(server.cancelOrder(order.id).catchError((Object _) {}));
          return false;
        }
        job
          ..order = order.id
          ..left = order.left
          ..waiting = ''
          .._told.clear();
        await _changed();
        return false;
      }
      job.onDevice = true;
    }
    return _voiceHere(job, server, cache, missing);
  }

  /// Общий сервер: фразы просит само приложение, по одной, чтобы не мешать тому, что слушают.
  Future<bool> _voiceHere(
    VoicingJob job,
    VoiceServer server,
    PhraseCache cache,
    VoicingText missing,
  ) async {
    if (starving()) return false;
    if (!await server.isReady()) {
      _wait(job, 'Голос просыпается');
      return false;
    }
    for (final chapter in missing.chapters) {
      for (final MapEntry(:key, value: text) in chapter.parts.entries) {
        while (starving() && _alive(job)) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (!_alive(job)) return false;
        try {
          await cache.audio(
            key,
            text,
            () => server.speak(
              text,
              voice: job.voice,
              language: missing.language,
              book: job.bookId,
              title: job.title,
            ),
            book: job.bookId,
          );
          job.voiced++;
        } on VoiceError catch (error) {
          final phraseOnly =
              error.kind == VoiceErrorKind.server || error.kind == VoiceErrorKind.noSound;
          if (!phraseOnly) rethrow;
          job.bad.add(key);
          // Не выходит почти ничего: дело не в тексте.
          if (job.bad.length > 5 && job.bad.length * 4 > job.voiced) {
            job.bad.clear();
            rethrow;
          }
        }
        if (!_alive(job)) return false;
        job.waiting = '';
        notifyListeners();
      }
    }
    return true; // проверить, что всё на месте, и сказать, что готово
  }

  /// Заказ на сервере: забрать готовое.
  Future<bool> _collect(VoicingJob job, VoiceServer server, PhraseCache cache) async {
    final id = job.order!;
    if (listening(job.bookId)) await _tellHeard(job, server, cache);
    void show(BookOrder order) {
      job
        ..left = order.left
        ..waiting = switch (order.state) {
          OrderState.paused => 'На паузе на сервере',
          OrderState.failed => 'Сервер остановился: ${order.error}',
          _ => '',
        };
      final before = job.total - order.total;
      job.voiced = (before + order.done).clamp(0, job.total);
      notifyListeners();
    }

    final first = await server.order(id);
    if (!_alive(job)) return false;
    if (first != null) show(first);
    final order = first == null || first.ready.isEmpty
        ? first
        : await OrderCollector(server: server, cache: cache).collect(
            id,
            book: job.bookId,
            go: () => _alive(job),
            onProgress: (order, got) {
              job._told.addAll(got);
              if (_alive(job)) show(order);
            },
          );
    if (!_alive(job)) return false;
    if (order?.state == OrderState.cancelled) {
      await _stop(job, 'Озвучку отменили на сервере. Скачанное осталось на устройстве.');
      return false;
    }
    if (order != null && order.state != OrderState.delivered) return false;
    // Всё забрали или сервер заказ потерял: чего не хватает, попросить снова.
    job
      ..bad.addAll(order?.bad ?? const {})
      ..order = null;
    if (++job._resent > 3) {
      await _stop(job, 'Не получилось озвучить книгу до конца.');
      return false;
    }
    await _changed();
    return true;
  }

  /// Пока книгу слушают, диктор скачивает её фразы сам: серверу их озвучивать незачем.
  Future<void> _tellHeard(VoicingJob job, VoiceServer server, PhraseCache cache) async {
    final all = await phrases(job, server);
    if (all == null) return;
    final have = await cache.keys(job.bookId);
    final fresh = {
      for (final chapter in all.chapters)
        for (final key in chapter.parts.keys)
          if (have.contains(key) && !job._told.contains(key)) key,
    };
    if (fresh.isEmpty) return;
    await server.orderHave(job.order!, fresh.toList());
    job._told.addAll(fresh);
  }

  Future<void> _done(VoicingJob job) async {
    job
      ..state = VoicingState.done
      ..order = null
      ..waiting = ''
      ..left = null;
    await _changed();
    await onReady(job);
  }

  Future<void> _stop(VoicingJob job, String why) async {
    job
      ..state = VoicingState.stopped
      ..stopped = why
      ..waiting = '';
    await _changed();
  }

  void _wait(VoicingJob job, String why) {
    job
      ..waiting = why
      ..left = null;
    notifyListeners();
  }

  Future<VoiceServer?> _server(VoicingJob job) async {
    final link = await linkOf(job.host);
    if (link == null) return null;
    final old = _servers[job.host];
    if (old != null && old.link.key == link.key) return old;
    old?.close();
    return _servers[job.host] = makeServer(link);
  }

  Future<void> _changed() async {
    if (_closed) return;
    notifyListeners();
    await _pin();
    await (_writing = _writing.then((_) => _file?.write(_jobs)).catchError((Object _) {}));
  }

  Future<void> _writing = Future.value();

  Future<void> _pin() async {
    onActive?.call(_jobs.any((j) => j.going));
    (await cache())?.pinned = {for (final j in _jobs) j.bookId};
  }

  Future<void> _sleep() {
    final nap = _nap = Completer<void>();
    _timer = Timer(every, _wake);
    return nap.future;
  }

  void _wake() {
    _timer?.cancel();
    _timer = null;
    final nap = _nap;
    _nap = null;
    nap?.complete();
  }

  @override
  void dispose() {
    _closed = true;
    _wake();
    for (final server in _servers.values) {
      server.close();
    }
    super.dispose();
  }
}
