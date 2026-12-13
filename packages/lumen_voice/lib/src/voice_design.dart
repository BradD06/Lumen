/// Голос по описанию: человек пишет, каким должен быть голос, сервер делает три варианта
/// моделью Qwen3-TTS VoiceDesign, понравившийся становится голосом сервера.
library;

/// Где сейчас просьба «сделай голос».
enum DesignState {
  /// Ждёт своей очереди.
  queued,

  /// Сервер переводит описание, запускает модель или делает варианты.
  working,

  /// Варианты готовы: можно слушать и выбирать.
  ready,

  /// Не получилось, причина в [DesignJob.error].
  failed;

  static DesignState parse(Object? value) => switch (value) {
    'queued' => queued,
    'ready' => ready,
    'failed' => failed,
    _ => working,
  };
}

/// Одна просьба «сделай голос» (`/v1/voices/design/<job>`).
final class DesignJob {
  const DesignJob({
    required this.id,
    required this.state,
    this.step = '',
    this.error,
    this.variants = const [],
    this.total = 3,
    this.description = '',
    this.elapsed,
    this.left,
    this.progress,
  });

  final String id;
  final DesignState state;

  /// Что сервер делает сейчас, по-русски: «Запускаю модель…».
  final String step;
  final String? error;

  /// Номера готовых вариантов (1, 2, 3).
  final List<int> variants;
  final int total;
  final String description;

  /// Сколько секунд сервер уже делает голос (старый сервер не присылает).
  final int? elapsed;

  /// Сколько примерно осталось, секунды: сервер считает по прошлым замерам.
  final int? left;

  /// Плавная доля готовности 0…1 (старый сервер не присылает).
  final double? progress;

  bool get busy => state == DesignState.queued || state == DesignState.working;

  static DesignJob? fromJson(Object? json) {
    if (json is! Map || json['job'] is! String) return null;
    final variants = json['variants'];
    final total = json['total'];
    return DesignJob(
      id: json['job'] as String,
      state: DesignState.parse(json['state']),
      step: json['step'] is String ? json['step'] as String : '',
      error: json['error'] is String ? json['error'] as String : null,
      variants: [
        if (variants is List)
          for (final n in variants)
            if (n is int) n,
      ],
      total: total is int && total > 0 ? total : 3,
      description: json['description'] is String ? json['description'] as String : '',
      elapsed: json['elapsed'] is num ? (json['elapsed'] as num).round() : null,
      left: json['left'] is num ? (json['left'] as num).round() : null,
      progress: json['progress'] is num ? (json['progress'] as num).toDouble().clamp(0, 1) : null,
    );
  }
}

/// Умеет ли сервер делать голоса по описанию, и что он делает сейчас (`GET /v1/voices/design`).
final class DesignInfo {
  const DesignInfo({required this.available, this.reason, this.job, this.maxDescription = 500});

  /// Старый сервер не знает голосов по описанию.
  static const outdated = DesignInfo(
    available: false,
    reason:
        'Сервер голоса пока не умеет делать голоса по описанию. Обновите его: '
        'скачайте новую версию и запустите сервер снова.',
  );

  final bool available;

  /// Почему нельзя, по-русски.
  final String? reason;

  /// Просьба, которую сервер делает или уже сделал (её можно продолжить после закрытия окна).
  final DesignJob? job;
  final int maxDescription;

  static DesignInfo fromJson(Object? json) {
    if (json is! Map) return outdated;
    final max = json['max_description'];
    return DesignInfo(
      available: json['available'] == true,
      reason: json['reason'] is String ? json['reason'] as String : null,
      job: DesignJob.fromJson(json['job']),
      maxDescription: max is int && max > 0 ? max : 500,
    );
  }
}
