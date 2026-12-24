import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lumen_voice/lumen_voice.dart' show ServerLink;

/// Что даёт аккаунт: бесплатные часы, подписку, время по подарочному ключу или всё навсегда.
enum Plan { free, gift, subscription, lifetime }

/// Аккаунт слушателя, как его видит посредник (lumen-voice-server, docs/ACCOUNTS.md).
final class LumenAccount {
  const LumenAccount({
    required this.id,
    required this.plan,
    required this.used,
    required this.limit,
    required this.resets,
    this.until,
    this.linked = false,
  });

  final String id;
  final Plan plan;

  /// Озвучено в этом месяце и сколько можно бесплатно.
  final Duration used;
  final Duration limit;

  /// Когда бесплатные часы вернутся.
  final DateTime resets;

  /// До какого времени действует подписка или подарок.
  final DateTime? until;

  /// Соединён с Google: часы и подписка общие на всех устройствах.
  final bool linked;

  bool get unlimited => plan != Plan.free;

  Duration get left => used >= limit ? Duration.zero : limit - used;

  bool get exhausted => !unlimited && left == Duration.zero;

  factory LumenAccount.fromJson(Map<String, Object?> json) {
    DateTime time(Object? ms) => DateTime.fromMillisecondsSinceEpoch((ms! as num).toInt());
    return LumenAccount(
      id: json['id']! as String,
      plan: Plan.values.asNameMap()[json['plan']] ?? Plan.free,
      used: Duration(seconds: (json['used']! as num).round()),
      limit: Duration(seconds: (json['limit']! as num).round()),
      resets: time(json['resets']),
      until: json['until'] == null ? null : time(json['until']),
      linked: json['linked'] == true,
    );
  }
}

/// Отказ посредника или нет связи; [message] — готовый текст для экрана.
final class AccountException implements Exception {
  const AccountException(this.message, {this.status = 0});

  final String message;

  /// Код ответа; 0 — не дозвонились.
  final int status;

  /// Покупку стоит отправить ещё раз позже: сбой связи или магазина, а не отказ.
  bool get isTemporary => status == 0 || status == 429 || status >= 500;

  @override
  String toString() => message;
}

/// Запросы к посреднику: аккаунт, ключи, покупки.
final class AccountClient {
  AccountClient(this.address, {http.Client? client}) : _client = client ?? http.Client();

  final Uri address;
  final http.Client _client;

  /// Ссылка для голоса: тот же адрес с токеном слушателя.
  ServerLink voiceLink(String token) => ServerLink(baseUrl: address, key: token);

  /// Новый безымянный аккаунт. [device] — номер этой установки.
  Future<(String, LumenAccount)> create(String device) async {
    final json = await _send('POST', 'account', body: {'device': device});
    return (json['token']! as String, _account(json));
  }

  Future<LumenAccount> status(String token) async =>
      _account(await _send('GET', 'account', token: token));

  Future<void> delete(String token) => _send('DELETE', 'account', token: token);

  Future<LumenAccount> linkGoogle(String token, String idToken) async =>
      _account(await _send('POST', 'account/google', token: token, body: {'idToken': idToken}));

  Future<LumenAccount> redeem(String token, String key) async =>
      _account(await _send('POST', 'account/redeem', token: token, body: {'key': key}));

  /// Подписанная покупка App Store.
  Future<LumenAccount> applePurchase(String token, String transaction) async => _account(
    await _send('POST', 'purchases/apple', token: token, body: {'transaction': transaction}),
  );

  /// Токен покупки Google Play и что куплено: подписка или книга.
  Future<LumenAccount> googlePurchase(String token, String purchase, String product) async =>
      _account(
        await _send(
          'POST',
          'purchases/google',
          token: token,
          body: {'token': purchase, 'product': product},
        ),
      );

  static LumenAccount _account(Map<String, Object?> json) =>
      LumenAccount.fromJson((json['account']! as Map).cast());

  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final request = http.Request(method, address.replace(path: '/v1/$path'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request))
          .timeout(const Duration(seconds: 20));
    } on Object {
      throw const AccountException('Нет связи с Lumen. Проверьте интернет и попробуйте ещё раз');
    }
    Map<String, Object?> json;
    try {
      json = (jsonDecode(utf8.decode(response.bodyBytes)) as Map).cast();
    } on Object {
      json = const {};
    }
    if (response.statusCode != 200) {
      throw AccountException(
        json['error'] as String? ?? 'Lumen сейчас не отвечает. Попробуйте позже',
        status: response.statusCode,
      );
    }
    return json;
  }
}
