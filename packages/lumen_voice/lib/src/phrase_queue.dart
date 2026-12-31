import 'dart:async';

import 'phrase_cache.dart';
import 'speech_text.dart';
import 'voice_error.dart';

/// Как получить звук части: обычно кеш + сервер (`PhraseQueue.forServer`).
typedef PhraseLoader = Future<PhraseAudio> Function(SpeechPart part);

/// Очередь озвучки: пока звучит фраза, следующие готовятся заранее, поэтому между ними нет
/// пауз. Сервер голоса готовит несколько частей разом быстрее, чем по одной, поэтому
/// `lookahead` частей просятся сразу.
///
/// Каждая `take` — переход: ответ для старого перехода приходит как `null` и ничего не
/// включит (опоздавшие загрузки). Начатая загрузка не отменяется, она всё равно ляжет в кеш.
/// Временный сбой (сеть моргнула, сервер просыпается или перезапускается) — `onWaiting`,
/// очередь ждёт и пробует снова, сколько нужно: паузы растут по `retryDelays`, дальше
/// повторяется последняя. Системный голос вместо сервера не нужен (Брэд, 20.12.2026: сервер
/// на арендованной видеокарте после простоя просыпается минуты). Наверх уходят только сбои,
/// которые сами не пройдут: неподходящий ключ, ошибка сервера.
final class PhraseQueue {
  PhraseQueue({
    required this.load,
    this.lookahead = 3,
    this.headingGrace = const Duration(seconds: 3),
    this.retryDelays = defaultRetryDelays,
    Future<void> Function(Duration)? sleep,
    this.onWaiting,
    this.onLoading,
  }) : _sleep = sleep ?? Future<void>.delayed;

  static const defaultRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  /// Как получить звук части.
  final PhraseLoader load;
  final Future<void> Function(Duration) _sleep;

  /// Сколько следующих частей готовить, пока звучит эта.
  final int lookahead;

  /// Сколько ждать название главы, когда текст за ним уже готов. Главы, озвученные раньше,
  /// лежат на устройстве без названия: без сети или пока сервер спит они начинаются с текста.
  final Duration headingGrace;
  final List<Duration> retryDelays;

  /// Сбой временный, очередь ждёт и пробует снова. Только про фразу, которую ждёт плеер:
  /// пока звучит готовое, сервер может спокойно просыпаться.
  final void Function(VoiceError error)? onWaiting;

  /// Звук текущей части ещё не готов (`true`) или уже пришёл (`false`): плеер показывает,
  /// что фраза готовится, а не зависла.
  final void Function(bool loading)? onLoading;

  List<SpeechPart> _parts = const [];
  var _closed = false;
  final _loads = <int, Future<PhraseAudio>>{};
  var _generation = 0;

  /// Какую часть сейчас ждёт плеер и на чём споткнулись загрузки, которые пробуют снова.
  int? _awaited;
  final _troubles = <Future<PhraseAudio>, VoiceError>{};

  List<SpeechPart> get parts => _parts;

  /// Растёт при каждом переходе.
  int get generation => _generation;

  /// Новые части (другая глава, другое место старта). Та же глава — готовые загрузки остаются.
  void start(List<SpeechPart> parts) {
    final same = _sameParts(parts, _parts);
    _parts = List.unmodifiable(parts);
    _generation++;
    if (!same) _loads.clear();
  }

  /// Сменили голос: всё приготовленное не годится, со следующей `take` — новый голос.
  void invalidate() {
    _generation++;
    _loads.clear();
  }

  /// Очередь больше не нужна (другой сервер, плеер закрыт): ждущие загрузки перестают
  /// спрашивать сервер.
  void close() {
    _closed = true;
    _generation++;
    _loads.clear();
  }

  /// Звук части `index`, заодно просит следующие. `null` — пока ждали, был другой переход.
  Future<PhraseAudio?> take(int index) async {
    if (index < 0 || index >= _parts.length) return null;
    final generation = ++_generation;
    _forget(index);
    final current = _ensure(index);
    for (var i = index + 1; i <= index + lookahead && i < _parts.length; i++) {
      _ensure(i);
    }
    _awaited = index;
    if (_troubles[current] case final error?) onWaiting?.call(error);
    onLoading?.call(true);
    try {
      final audio = await (_parts[index].isHeading ? _heading(index, current) : current);
      return generation == _generation ? audio : null;
    } finally {
      if (generation == _generation) {
        _awaited = null;
        onLoading?.call(false);
      }
    }
  }

  /// Название главы или [VoiceError], если текст за ним готов, а его всё нет.
  Future<PhraseAudio> _heading(int index, Future<PhraseAudio> heading) async {
    final next = _loads[index + 1];
    if (next == null) return heading;
    final result = Completer<PhraseAudio>();
    Timer? timer;
    unawaited(
      heading.then(
        (audio) {
          if (!result.isCompleted) result.complete(audio);
        },
        onError: (Object error, StackTrace stack) {
          if (!result.isCompleted) result.completeError(error, stack);
        },
      ),
    );
    unawaited(
      next.then((_) {
        if (result.isCompleted) return;
        timer = Timer(headingGrace, () {
          if (!result.isCompleted) result.completeError(const VoiceError(VoiceErrorKind.noSound));
        });
      }, onError: (Object _) {}),
    );
    try {
      return await result.future;
    } finally {
      timer?.cancel();
    }
  }

  /// Уже приготовленные части не держим вечно: только текущая и следующие.
  void _forget(int index) {
    _loads.removeWhere((i, _) => i < index || i > index + lookahead);
  }

  Future<PhraseAudio> _ensure(int index) {
    final running = _loads[index];
    if (running != null) return running;
    final part = _parts[index];
    late final Future<PhraseAudio> future;
    future = _withRetries(part, () => !_closed && _loads.containsKey(index), (error) {
      _troubles[future] = error;
      if (_awaited == index && identical(_loads[index], future)) onWaiting?.call(error);
    }).whenComplete(() => _troubles.remove(future));
    _loads[index] = future;
    // Сбой загрузки, которую никто не ждёт, не должен ронять приложение; провалившуюся
    // загрузку забываем, чтобы следующая `take` попробовала снова.
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_loads[index], future)) _loads.remove(index);
        },
      ),
    );
    return future;
  }

  /// [wanted] — часть ещё нужна: после перехода или смены голоса старая загрузка не
  /// стучится в сервер бесконечно.
  Future<PhraseAudio> _withRetries(
    SpeechPart part,
    bool Function() wanted,
    void Function(VoiceError error) onTrouble,
  ) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await load(part);
      } on VoiceError catch (error) {
        if (!error.isTemporary || !wanted()) rethrow;
        // Сервер работает над фразой: ждём недолго. Не на связи: паузы растут.
        final delays = retryDelays.isEmpty ? const [Duration.zero] : retryDelays;
        final slow = error.kind == VoiceErrorKind.slow;
        onTrouble(error);
        await _sleep(slow ? delays.first : delays[attempt.clamp(0, delays.length - 1)]);
        if (slow) attempt = -1;
      }
    }
  }

  static bool _sameParts(List<SpeechPart> a, List<SpeechPart> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
