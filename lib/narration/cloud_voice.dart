import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:lumen_voice/lumen_voice.dart';

import 'prefs.dart';

/// Глава, которую надо отправить в облако: каким голосом и каким сервером она озвучена
/// (от них зависят имена фраз в кеше).
final class VoiceToSend {
  VoiceToSend({
    required this.book,
    required this.chapter,
    required this.voice,
    required this.voiceName,
    required this.host,
    this.stamp,
  });

  final String book;
  final int chapter;
  final String voice;
  final String voiceName;
  final String host;

  /// Номер отправки, когда она началась: прерванная продолжается с тем же номером.
  int? stamp;

  Map<String, Object?> toJson() => {
    'book': book,
    'chapter': chapter,
    'voice': voice,
    'voiceName': voiceName,
    'host': host,
    'stamp': stamp,
  };

  static VoiceToSend? fromJson(Object? json) => switch (json) {
    {
      'book': final String book,
      'chapter': final int chapter,
      'voice': final String voice,
      'voiceName': final String voiceName,
      'host': final String host,
    } =>
      VoiceToSend(
        book: book,
        chapter: chapter,
        voice: voice,
        voiceName: voiceName,
        host: host,
        stamp: json['stamp'] is int ? json['stamp'] as int : null,
      ),
    _ => null,
  };
}

/// Что делается прямо сейчас.
typedef CloudVoiceWork = ({String book, int chapter, bool sending, int bytes});

/// Озвученные главы на всех устройствах (Брэд, 28.12.2026): главы, озвученные заранее на одном
/// устройстве, сохраняются в облако пользователя (`VoiceCloud`), другое скачивает выбранные
/// книги и играет их без сервера и интернета. Все устройства равны: каждое и отправляет, и
/// скачивает.
///
/// Скачанный звук лежит в обычном кеше фраз книги. Прослушанные главы стираются с устройства,
/// в облаке остаются.
class CloudVoice extends ChangeNotifier {
  CloudVoice({
    required this.cache,
    required this.describe,
    required this.progress,
    required this.busy,
    required this.prefs,
    this.file,
    this.onChapter,
    this.onActive,
    this.retry = const Duration(seconds: 30),
  });

  final Future<PhraseCache?> Function() cache;

  /// Из каких фраз состоит глава; `null` — книги или сервера, которым её озвучили, уже нет.
  final Future<VoicedChapter?> Function(VoiceToSend ask) describe;
  final Future<ReadingProgress> Function(String book) progress;

  /// Глава открыта в плеере: её звук не трогать.
  final bool Function(String book, int chapter) busy;
  final Prefs prefs;
  final Future<File>? file;

  /// Глава скачалась.
  final void Function(String book, int chapter)? onChapter;

  /// Есть ли что докачивать, пока приложение свёрнуто.
  final void Function(bool active)? onActive;
  final Duration retry;

  static const _sendKey = 'cloudVoice.send';
  static const _heardKey = 'cloudVoice.deleteHeard';

  /// Озвученное заранее само уходит в облако.
  bool get autoSend => prefs.getBool(_sendKey) ?? true;
  set autoSend(bool on) {
    prefs.setBool(_sendKey, on);
    // Выключили — и начатое не досылается; нужную книгу можно сохранить кнопкой.
    if (!on) _out.clear();
    _changed();
  }

  /// Прослушанные главы, скачанные из облака, стираются с устройства.
  bool get deleteHeard => prefs.getBool(_heardKey) ?? true;
  set deleteHeard(bool on) {
    prefs.setBool(_heardKey, on);
    notifyListeners();
    unawaited(kick());
  }

  // На диске.
  String? _account;
  final _out = <VoiceToSend>[];

  /// Просьбы «озвучить заранее», чьи главы уже поставлены в очередь на отправку.
  final _jobs = <String>{};

  /// Книги, озвучку которых скачивает это устройство (и новые главы тоже).
  final _follow = <String>{};

  /// Главы, которые попросили скачать, хотя они уже прослушаны.
  final _asked = <(String, int)>{};

  /// Номера озвучек, отправленных отсюда: их звук и так на устройстве.
  final _mine = <int>{};

  /// Скачанные главы и номер их озвучки.
  final _here = <(String, int), (int, VoicedChapter)>{};

  // На этот запуск.
  SyncRemote? _remote;
  List<CloudChapter> _cloud = const [];
  final _heard = <String, Set<int>>{};
  var _deleted = <String>{};
  CloudVoiceWork? _work;
  String? _problem;
  Future<void>? _started;
  Future<void>? _running;
  var _again = false;
  var _cleaned = false;
  var _closed = false;
  Timer? _timer;

  /// Облако подключено, и что в нём лежит, известно.
  bool get signedIn => _remote != null;
  CloudVoiceWork? get work => _work;

  /// Почему остановилось; `null` — всё хорошо.
  String? get problem => _problem;

  /// Сколько места озвучка занимает в облаке.
  int get cloudBytes => _cloud.fold(0, (sum, c) => sum + c.bytes);
  int get cloudBooks => {for (final c in _cloud) c.book}.length;

  /// Озвученные главы книги в облаке.
  List<CloudChapter> cloudOf(String book) => [
    for (final c in _cloud)
      if (c.book == book) c,
  ];

  /// Главы книги из облака, которых на этом устройстве нет.
  List<CloudChapter> missing(String book) => [
    for (final c in cloudOf(book))
      if (!_isHere(c)) c,
  ];

  /// То же без прослушанных: их скачают, только если попросить отдельно.
  List<CloudChapter> toDownload(String book) => missing(book).where(_worth).toList();

  bool following(String book) => _follow.contains(book);

  /// Скачанная глава; `null` — её здесь нет.
  VoicedChapter? chapterOf(String book, int chapter) => _here[(book, chapter)]?.$2;

  /// Сколько глав книги ждут отправки.
  int waitingToSend(String book) => _out.where((o) => o.book == book).length;

  bool _isHere(CloudChapter c) =>
      _mine.contains(c.stamp) || _here[(c.book, c.chapter)]?.$1 == c.stamp;

  bool _worth(CloudChapter c) =>
      !deleteHeard ||
      !(_heard[c.book]?.contains(c.chapter) ?? false) ||
      _asked.contains((c.book, c.chapter));

  /// Прочитать, что скачано и что ждёт отправки.
  Future<void> start() => _started ??= () async {
    final file = await this.file;
    if (file == null) return;
    try {
      final json = jsonDecode(utf8.decode(gzip.decode(await file.readAsBytes()))) as Map;
      _account = json['account'] as String?;
      _out.addAll([for (final o in json['out'] as List) ?VoiceToSend.fromJson(o)]);
      _jobs.addAll((json['jobs'] as List).cast());
      _follow.addAll((json['follow'] as List).cast());
      _mine.addAll((json['mine'] as List).cast());
      _asked.addAll([
        for (final a in json['asked'] as List) ((a as List)[0] as String, a[1] as int),
      ]);
      for (final h in json['here'] as List) {
        final chapter = VoicedChapter.fromJson(h);
        if (chapter == null) continue;
        _here[(chapter.book, chapter.index)] = ((h as Map)['stamp'] as int, chapter);
      }
    } on Object {
      return; // ещё ничего не скачивали и не отправляли
    }
    if (_here.isNotEmpty && !_closed) notifyListeners();
  }();

  Future<void> _save() => _saving = _saving
      .then((_) async {
        final file = await this.file;
        if (file == null) return;
        final json = jsonEncode({
          'account': _account,
          'out': [for (final o in _out) o.toJson()],
          'jobs': _jobs.toList(),
          'follow': _follow.toList(),
          'mine': _mine.toList(),
          'asked': [
            for (final (book, chapter) in _asked) [book, chapter],
          ],
          'here': [
            for (final (stamp, chapter) in _here.values) {...chapter.toJson(), 'stamp': stamp},
          ],
        });
        final temp = File('${file.path}.part');
        await temp.writeAsBytes(gzip.encode(utf8.encode(json)), flush: true);
        await temp.rename(file.path);
      })
      .catchError((Object e) => debugPrint('Озвучка в облаке: список не записался: $e'));
  Future<void> _saving = Future.value();

  /// Круг закончен и список записан: тесты ждут этого, прежде чем стереть папку.
  @visibleForTesting
  Future<void> settled() async {
    await _running;
    await _saving;
  }

  // ——— Просьбы ———

  /// Главы попросили озвучить заранее: каждая уйдёт в облако, когда озвучится целиком.
  Future<void> offerJob(
    String job,
    String book,
    List<int> chapters, {
    required String voice,
    required String voiceName,
    required String host,
  }) async {
    await start();
    if (!autoSend || !_jobs.add(job)) return;
    offer(book, chapters, voice: voice, voiceName: voiceName, host: host);
  }

  /// Сохранить главы в облако. Чего ещё нет на устройстве целиком, подождёт.
  void offer(
    String book,
    List<int> chapters, {
    required String voice,
    required String voiceName,
    required String host,
  }) {
    _out
      ..removeWhere((o) => o.book == book && chapters.contains(o.chapter))
      ..addAll([
        for (final chapter in chapters)
          VoiceToSend(book: book, chapter: chapter, voice: voice, voiceName: voiceName, host: host),
      ]);
    _changed();
  }

  /// Скачать озвучку книги и дальше скачивать её новые главы; с [chapter] — только эту главу.
  void download(String book, {int? chapter}) {
    if (chapter == null) {
      _follow.add(book);
    } else {
      _asked.add((book, chapter));
    }
    _changed();
  }

  /// Больше не скачивать; скачанное остаётся.
  void stopDownload(String book) {
    _follow.remove(book);
    _asked.removeWhere((a) => a.$1 == book);
    _changed();
  }

  void _changed() {
    unawaited(_save());
    if (!_closed) notifyListeners();
    unawaited(kick());
  }

  /// Озвучку книги стёрли с устройства. В облаке она остаётся.
  Future<void> forget(String book) async {
    await start();
    _here.removeWhere((key, _) => key.$1 == book);
    _out.removeWhere((o) => o.book == book);
    _follow.remove(book);
    _asked.removeWhere((a) => a.$1 == book);
    _mine.removeAll([for (final c in cloudOf(book)) c.stamp]);
    await _save();
    if (!_closed) notifyListeners();
  }

  /// Стёрли озвучку всех книг.
  Future<void> forgetAll() async {
    await start();
    _here.clear();
    _out.clear();
    _follow.clear();
    _asked.clear();
    _mine.clear();
    await _save();
    if (!_closed) notifyListeners();
  }

  /// Звук скачанной главы пропал с диска.
  void lost(String book, int chapter) {
    if (_here.remove((book, chapter)) != null) _changed();
  }

  /// Убрать озвучку книги из облака; на устройствах она остаётся.
  Future<void> removeFromCloud(String book) async {
    final remote = _remote;
    if (remote == null) return;
    _out.removeWhere((o) => o.book == book);
    _follow.remove(book);
    await _save();
    try {
      await VoiceCloud(remote).deleteBook(book);
      _cloud = [
        for (final c in _cloud)
          if (c.book != book) c,
      ];
      _problem = null;
    } on SyncRemoteException catch (e) {
      _problem = e.message;
    }
    if (!_closed) notifyListeners();
  }

  // ——— Работа ———

  /// Библиотека только что синхронизировалась: книги и места в них свежие.
  Future<void> synced(
    SyncRemote remote, {
    required String account,
    Set<String> deletedBooks = const {},
  }) async {
    await start();
    if (_account != account) {
      // Другой аккаунт: его озвучку сюда ещё не просили.
      if (_account != null) {
        _follow.clear();
        _asked.clear();
        _mine.clear();
      }
      _account = account;
      _remote = null;
      await _save();
    }
    // Тот же аккаунт: начатая отправка идёт дальше, не прерываясь на каждой синхронизации.
    _remote ??= remote;
    _deleted = deletedBooks;
    return kick();
  }

  /// Вышли из аккаунта. Скачанное остаётся и играет.
  Future<void> signedOut() async {
    _remote = null;
    _cloud = const [];
    _problem = null;
    _timer?.cancel();
    await _running;
    _work = null;
    if (!_closed) notifyListeners();
    onActive?.call(false);
  }

  /// Проверить, что отправить и что скачать. Ждёт, пока всё закончится.
  Future<void> kick() {
    if (_closed) return Future.value();
    _again = true;
    return _running ??= _run().whenComplete(() {
      _running = null;
      if (_again) unawaited(kick()); // попросили, пока прошлый круг заканчивался
    });
  }

  Future<void> _run() async {
    await start();
    while (_again && !_closed) {
      _again = false;
      _timer?.cancel();
      final remote = _remote;
      var left = false;
      try {
        await _dropHeard();
        if (remote == null) continue;
        await _pass(remote);
        _problem = null;
      } on SyncRemoteException catch (e) {
        // Вышли из аккаунта посреди дела — это не сбой.
        if (!identical(remote, _remote)) continue;
        left = e.offline;
        _problem = e.offline ? 'Нет связи с облаком, продолжу сам' : e.message;
        if (e.offline) _timer = Timer(retry, () => unawaited(kick()));
      } on FileSystemException {
        _problem = 'Не получилось записать звук: проверьте место на устройстве';
      } on Object catch (e) {
        _problem = 'Не получилось обменяться озвучкой, попробую позже';
        debugPrint('Озвучка в облаке: $e');
      }
      _work = null;
      if (_closed) return;
      onActive?.call(left);
      notifyListeners();
    }
  }

  Future<void> _pass(SyncRemote remote) async {
    final cloud = VoiceCloud(remote);
    await _refresh(remote);
    for (final book in _deleted.intersection({
      for (final c in _cloud) c.book,
      ..._follow,
      for (final (book, _) in _here.keys) book,
      for (final o in _out) o.book,
    })) {
      await cloud.deleteBook(book);
      await forget(book);
      await (await cache())?.clearBook(book);
      await _refresh(remote);
    }
    if (!_cleaned) {
      _cleaned = true;
      await cloud.clean(now: DateTime.now().millisecondsSinceEpoch);
    }
    // Чего сейчас не выйдет: главу ещё не озвучили или уже убрали из облака.
    final skipped = <Object>{};
    bool alive() => !_closed && identical(remote, _remote);
    while (alive()) {
      if (_nextDownload(skipped) case final next?) {
        onActive?.call(true);
        if (!await _receive(cloud, next, alive)) skipped.add(next.stamp);
      } else if (_out.where((o) => !skipped.contains(o)).firstOrNull case final next?) {
        // Попросили скачать — отправка уступает и потом продолжится.
        if (!await _send(cloud, next, () => alive() && _nextDownload(skipped) == null)) {
          if (_nextDownload(skipped) == null) skipped.add(next);
        }
      } else {
        return;
      }
    }
  }

  Future<void> _refresh(SyncRemote remote) async {
    final chapters = VoiceCloud.chapters(await remote.list());
    if (!identical(remote, _remote)) return;
    _cloud = chapters;
    for (final book in {for (final c in chapters) c.book}) {
      _heard[book] = await _heardOf(book);
    }
    _mine.retainAll({for (final c in chapters) c.stamp});
    if (!_closed) notifyListeners();
  }

  Future<Set<int>> _heardOf(String book) async => {
    for (final MapEntry(key: chapter, value: share) in (await progress(book)).chapters.entries)
      if (share >= 0.999) chapter,
  };

  CloudChapter? _nextDownload(Set<Object> skipped) => _cloud
      .where((c) => _follow.contains(c.book) || _asked.contains((c.book, c.chapter)))
      .where((c) => !_isHere(c) && _worth(c) && !skipped.contains(c.stamp))
      .firstOrNull;

  Future<bool> _receive(VoiceCloud cloud, CloudChapter next, bool Function() alive) async {
    final cache = await this.cache();
    if (cache == null) return false;
    final (:book, :chapter, :stamp, :bytes, :voice) = next;
    bool go() => alive() && (_follow.contains(book) || _asked.contains((book, chapter)));
    void show(int done) {
      _work = (book: book, chapter: chapter, sending: false, bytes: done);
      if (!_closed) notifyListeners();
    }

    show(0);
    await cache.keep(book, true);
    final have = await cache.keys(book);
    final info = await cloud.receive(
      next,
      has: (key) async => have.contains(key),
      save: (key, sound) async {
        await cache.write(key, PhraseAudio(data: Uint8List.fromList(sound.bytes)), book: book);
        have.add(key);
      },
      go: go,
      onProgress: show,
    );
    if (info == null || !go()) return false;
    // Главу озвучили заново: прежний звук больше не нужен.
    final old = _here[(book, chapter)]?.$2.keys ?? const <String>{};
    _here[(book, chapter)] = (stamp, info);
    await cache.remove(book, old.difference(_keysOf(book)));
    await _save();
    onChapter?.call(book, chapter);
    if (!_closed) notifyListeners();
    return true;
  }

  Future<bool> _send(VoiceCloud cloud, VoiceToSend next, bool Function() go) async {
    final cache = await this.cache();
    final info = cache == null ? null : await describe(next);
    if (cache == null || info == null) return false;
    if (!(await cache.keys(next.book)).containsAll(info.keys)) return false;
    onActive?.call(true);
    _work = (book: next.book, chapter: next.chapter, sending: true, bytes: 0);
    if (!_closed) notifyListeners();
    await cache.keep(next.book, true);
    // Давно прерванную отправку продолжать нельзя: её куски уже могли убрать (`clean`).
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (next.stamp ?? 0) > const Duration(hours: 12).inMilliseconds) {
      next.stamp = now;
      await _save();
    }
    final sent = await cloud.send(
      info,
      stamp: next.stamp!,
      // Пока отправляли, озвучку стёрли или попросили другим голосом: эта уже не нужна.
      go: () => go() && _out.contains(next),
      sound: (key) async {
        final audio = await cache.sound(key, book: next.book);
        return audio == null ? null : (extension: audio.extension, bytes: audio.data);
      },
    );
    if (sent == null) return false;
    _out.remove(next);
    _mine.add(sent.stamp);
    _cloud = [
      for (final c in _cloud)
        if (c.book != sent.book || c.chapter != sent.chapter) c,
      sent,
    ]..sort((a, b) => a.chapter.compareTo(b.chapter));
    await _save();
    if (!_closed) notifyListeners();
    return true;
  }

  /// Стереть скачанные главы, которые уже прослушаны.
  Future<void> _dropHeard() async {
    if (!deleteHeard || _here.isEmpty) return;
    final cache = await this.cache();
    if (cache == null) return;
    for (final book in {for (final (book, _) in _here.keys) book}) {
      final heard = _heard[book] = await _heardOf(book);
      for (final chapter in heard) {
        if (busy(book, chapter)) continue;
        final gone = _here[(book, chapter)];
        if (gone == null ||
            _asked.contains((book, chapter)) && !_played.contains((book, chapter))) {
          continue;
        }
        _here.remove((book, chapter));
        _asked.remove((book, chapter));
        _played.remove((book, chapter));
        await cache.remove(book, gone.$2.keys.difference(_keysOf(book)));
        await _save();
      }
    }
  }

  /// Фразы скачанных глав книги: одинаковые бывают в разных главах.
  Set<String> _keysOf(String book) => {
    for (final MapEntry(:key, :value) in _here.entries)
      if (key.$1 == book) ...value.$2.keys,
  };

  final _played = <(String, int)>{};

  /// Главу дослушали до конца: стереть её, даже если её скачивали, чтобы переслушать.
  void heard(String book, int chapter) {
    _played.add((book, chapter));
    unawaited(kick());
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    super.dispose();
  }
}
