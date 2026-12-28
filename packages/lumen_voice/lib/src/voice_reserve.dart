import 'dart:async';

import 'voice_error.dart';

/// Одна фраза впереди: сколько она звучит и как положить её на устройство.
abstract interface class ReservePhrase {
  /// Имя в кеше: другой голос или другая манера героев — другое имя.
  String get key;

  /// Сколько фраза звучит (прикидка по числу знаков).
  double get seconds;

  /// Уже лежит на устройстве.
  Future<bool> has();

  /// Озвучить на сервере и положить на устройство.
  Future<void> fetch();
}

/// Запас озвучки впереди (Брэд, 22.12.2026). Сервер на арендованной видеокарте просыпается
/// около семи минут; запас на устройстве звучит сразу и закрывает это ожидание.
///
/// Пока книгу слушают, следующие [target] записи докладываются на устройство, ближние первыми.
/// Не хватает фразы — сервер будится проверкой связи, а не самой фразой: просьба к спящему
/// серверу висит минутами. Всё, что впереди, уже лежит — сервер не трогаем.
///
/// На паузе запас доделывается, но не дольше [afterPause]: сервер уже разбудили, и в
/// следующий раз начало снова будет готово. Дальше вопросы прекращаются, иначе видеокарта
/// не уснула бы.
final class VoiceReserve {
  VoiceReserve({
    required this.ahead,
    required this.isReady,
    this.target = const Duration(minutes: 20),
    this.parallel = 2,
    this.wakeEvery = const Duration(seconds: 20),
    this.afterPause = const Duration(minutes: 10),
  });

  /// Фразы от нынешнего места до конца книги; спрашивается заново на каждом шаге, поэтому
  /// переход, другая глава и другой голос подхватываются сами.
  final Iterable<ReservePhrase> Function() ahead;

  /// Сервер проснулся и готов озвучивать.
  final Future<bool> Function() isReady;
  final Duration target;

  /// Сколько фраз просить разом: ближние и так готовит очередь диктора.
  final int parallel;

  /// Как часто спрашивать сервер, который просыпается.
  final Duration wakeEvery;
  final Duration afterPause;

  /// Столько после ответа сервер точно не спит (он засыпает через две минуты тишины).
  static const _awakeFor = Duration(minutes: 1);

  /// Столько фраз подряд не вышло — дело не в тексте, до следующего «Слушать» не просим.
  static const _maxFailures = 3;

  final _known = <String>{};
  final _skipped = <String>{};
  var _failures = 0;
  var _listening = false;
  Stopwatch? _sincePause;
  Stopwatch? _sinceAnswer;

  /// Растёт при [cancel]: старый проход видит чужой номер и выходит.
  var _generation = 0;
  var _running = false;
  var _again = false;
  Timer? _timer;
  Completer<void>? _nap;

  /// Книгу слушают или поставили на паузу.
  void listen(bool playing) {
    if (playing == _listening) return;
    _listening = playing;
    if (playing) {
      _sincePause = null;
      _forgive();
      moved();
    } else {
      _sincePause = Stopwatch()..start();
    }
  }

  /// Голос ушёл дальше: доложить то, что вошло в запас.
  void moved() {
    if (!_listening) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    unawaited(_run(_generation));
  }

  /// Открыли другую книгу, сменили голос на паузе, закрыли приложение: больше не докладывать.
  void cancel() {
    _generation++;
    _listening = false;
    _sincePause = null;
    _running = false;
    _again = false;
    _forgive();
    _wakeUp();
  }

  /// Озвучку на устройстве стёрли.
  void forget() {
    _known.clear();
    if (!_listening) cancel();
  }

  void _forgive() {
    _failures = 0;
    _skipped.clear();
  }

  bool _wanted(int generation) {
    if (generation != _generation || _failures >= _maxFailures) return false;
    final pause = _sincePause;
    return _listening || (pause != null && pause.elapsed < afterPause);
  }

  Future<void> _run(int generation) async {
    do {
      _again = false;
      await _fill(generation);
    } while (_again && _wanted(generation));
    if (generation == _generation) _running = false;
  }

  Future<void> _fill(int generation) async {
    while (_wanted(generation)) {
      final missing = await _missing();
      if (missing.isEmpty || !_wanted(generation)) return;
      if (!await _awake()) {
        if (_wanted(generation)) await _sleep();
        continue;
      }
      if (!_wanted(generation)) return;
      final answered = await Future.wait(missing.map(_fetch));
      if (answered.contains(false) && _wanted(generation)) await _sleep();
    }
  }

  /// Ближние фразы запаса, которых ещё нет на устройстве.
  Future<List<ReservePhrase>> _missing() async {
    final result = <ReservePhrase>[];
    var seconds = 0.0;
    for (final phrase in ahead()) {
      if (seconds >= target.inSeconds || result.length >= parallel) break;
      seconds += phrase.seconds;
      if (_known.contains(phrase.key) || _skipped.contains(phrase.key)) continue;
      if (await phrase.has()) {
        _known.add(phrase.key);
      } else {
        result.add(phrase);
      }
    }
    return result;
  }

  Future<bool> _awake() async {
    final answer = _sinceAnswer;
    if (answer != null && answer.elapsed < _awakeFor) return true;
    if (!await isReady()) return false;
    _sinceAnswer = Stopwatch()..start();
    return true;
  }

  /// `false` — сервер пропал или занят: подождать и спросить снова.
  Future<bool> _fetch(ReservePhrase phrase) async {
    try {
      await phrase.fetch();
      _known.add(phrase.key);
      _failures = 0;
      _sinceAnswer = Stopwatch()..start();
      return true;
    } on VoiceError catch (error) {
      if (error.isTemporary) {
        _sinceAnswer = null;
        return false;
      }
      _fail(
        phrase,
        last: const {
          VoiceErrorKind.wrongKey,
          VoiceErrorKind.limit,
          VoiceErrorKind.blocked,
        }.contains(error.kind),
      );
    } catch (_) {
      // Не записалось на устройство (кончилось место).
      _fail(phrase);
    }
    return true;
  }

  /// Одна неудачная фраза запас не останавливает: дойдёт до неё голос — попросит сам.
  void _fail(ReservePhrase phrase, {bool last = false}) {
    _skipped.add(phrase.key);
    _failures = last ? _maxFailures : _failures + 1;
  }

  Future<void> _sleep() {
    _wakeUp();
    final nap = _nap = Completer<void>();
    _timer = Timer(wakeEvery, _wakeUp);
    return nap.future;
  }

  void _wakeUp() {
    _timer?.cancel();
    _timer = null;
    final nap = _nap;
    _nap = null;
    nap?.complete();
  }
}
