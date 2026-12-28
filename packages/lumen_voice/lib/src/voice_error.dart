import 'server_state.dart';

/// Что пошло не так с голосом сервера. Текст — для окна в приложении: сервер не всегда стоит
/// у Брэда дома, поэтому нигде не «ПК» и не «компьютер», только «сервер».
enum VoiceErrorKind {
  /// Интернет есть, а сервер не ответил (выключен, закрыт, не та сеть).
  notResponding,

  /// Нет сети вообще.
  noInternet,

  /// Сервер на связи, но фраза озвучивается дольше, чем телефон ждёт ответа. Сервер её
  /// доделает и положит в кэш, повтор заберёт готовую.
  slow,

  /// Сервер ответил, но ключ не подошёл (401, 403).
  wrongKey,

  /// Владелец Lumen закрыл этому человеку доступ (403, `code: blocked`).
  blocked,

  /// Сервер ответил, но модель ещё запускается или упала (502, 503, 504).
  starting,

  /// Сервер голоса остановлен его владельцем, например кончились деньги на видеокарту
  /// (503, `code: paused`, или 402 без кода). Часы слушателя тут ни при чём.
  paused,

  /// Бесплатные часы этого месяца кончились (402, `code: limit`): дальше подписка.
  limit,

  /// Книгу из каталога слушают по подписке или после покупки (402, `code: book`).
  book,

  /// В поле адреса не адрес.
  badAddress,

  /// Ответ пришёл без звука.
  noSound,

  /// Прочая ошибка сервера с его текстом.
  server,
}

final class VoiceError implements Exception {
  const VoiceError(this.kind, {this.status = 0, this.detail = ''});

  final VoiceErrorKind kind;
  final int status;

  /// Текст ошибки от сервера (`{"error": "…"}`), если был.
  final String detail;

  /// Сбой, который проходит сам: сеть моргнула, сервер занят или перезапускается.
  /// Голос ждёт и пробует снова, а не сразу уходит на системный.
  bool get isTemporary => switch (kind) {
    VoiceErrorKind.notResponding ||
    VoiceErrorKind.noInternet ||
    VoiceErrorKind.starting ||
    VoiceErrorKind.paused ||
    VoiceErrorKind.slow => true,
    _ => false,
  };

  /// Что показать в состоянии связи.
  ServerState get state => switch (kind) {
    VoiceErrorKind.noInternet => ServerState.noInternet,
    VoiceErrorKind.wrongKey => ServerState.wrongKey,
    VoiceErrorKind.badAddress => ServerState.notSet,
    VoiceErrorKind.slow ||
    VoiceErrorKind.limit ||
    VoiceErrorKind.book ||
    VoiceErrorKind.blocked => ServerState.connected,
    _ => ServerState.notResponding,
  };

  /// Заголовок окна: «Сервер не отвечает», «Нет интернета»…
  String get title => switch (kind) {
    VoiceErrorKind.notResponding => 'Сервер не отвечает',
    VoiceErrorKind.noInternet => 'Нет интернета',
    VoiceErrorKind.slow => 'Фраза ещё готовится',
    VoiceErrorKind.wrongKey => 'Ключ не подходит',
    VoiceErrorKind.blocked => 'Доступ закрыт',
    VoiceErrorKind.starting => 'Голос запускается',
    VoiceErrorKind.paused => 'Голос Lumen временно недоступен',
    VoiceErrorKind.limit => 'Бесплатные часы закончились',
    VoiceErrorKind.book => 'Дальше по подписке',
    VoiceErrorKind.badAddress => 'Нет адреса сервера',
    VoiceErrorKind.noSound => 'Нет звука',
    VoiceErrorKind.server => 'Ошибка сервера',
  };

  /// Пояснение под заголовком.
  String get message => switch (kind) {
    VoiceErrorKind.notResponding => 'Сервер голоса не отвечает. Жду его, голос продолжит сам.',
    VoiceErrorKind.noInternet =>
      'Нет подключения к интернету. Голос вернётся сам, когда сеть появится.',
    VoiceErrorKind.slow =>
      'Сервер на связи, но эта фраза озвучивается дольше обычного. Жду её, голос продолжит сам.',
    VoiceErrorKind.wrongKey =>
      'Ключ не подходит. Вставьте ссылку с ключом из окна сервера целиком.',
    VoiceErrorKind.blocked =>
      'Голос Lumen и каталог для вас закрыты. Ваши книги на месте: читайте глазами '
          'или слушайте голосом устройства.',
    VoiceErrorKind.starting => 'Сервер голоса просыпается. Жду его, голос продолжит сам.',
    VoiceErrorKind.paused =>
      'Сервер голоса сейчас остановлен. Ваши часы не тратятся, голос продолжит сам, '
          'когда сервер включат.',
    VoiceErrorKind.limit =>
      'Часы озвучки на этот месяц закончились. Они вернутся в начале следующего месяца, '
          'а подписка снимает лимит. Читать глазами можно сколько угодно.',
    VoiceErrorKind.book =>
      'Отрывок закончился. Дальше эту книгу можно слушать по подписке или купить навсегда.',
    VoiceErrorKind.badAddress => 'Не вижу адреса сервера. Вставьте ссылку из окна сервера голоса.',
    VoiceErrorKind.noSound => 'Сервер ответил без звука.',
    VoiceErrorKind.server =>
      detail.isEmpty ? 'Ошибка сервера ($status).' : 'Ошибка сервера ($status): $detail',
  };

  @override
  bool operator ==(Object other) =>
      other is VoiceError && other.kind == kind && other.status == status && other.detail == detail;

  @override
  int get hashCode => Object.hash(kind, status, detail);

  @override
  String toString() => 'VoiceError($kind, $status, $detail)';
}
