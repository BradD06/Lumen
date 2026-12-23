import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'drive_remote.dart';
import 'sync_remote.dart';

/// Кто вошёл: id аккаунта Google, почта, имя и ссылка на фото.
final class CloudUser {
  const CloudUser({required this.id, this.email, this.name, this.photo});

  final String id;
  final String? email;
  final String? name;

  /// Ссылка на фото аккаунта.
  final String? photo;

  Map<String, Object?> toJson() => {'id': id, 'email': ?email, 'name': ?name, 'photo': ?photo};

  factory CloudUser.fromJson(Map<String, Object?> json) => CloudUser(
    id: json['id'] as String,
    email: json['email'] as String?,
    name: json['name'] as String?,
    photo: json['photo'] as String?,
  );
}

/// Где хранится вход (токен обновления): только защищённое хранилище системы.
abstract interface class TokenVault {
  Future<String?> read();
  Future<void> write(String? value);
}

/// Вход через Google на компьютере (Mac, Windows): браузер открывает страницу Google,
/// ответ приходит на временный адрес `http://127.0.0.1:<порт>` в самом приложении
/// (так Google советует для программ на компьютере, PKCE).
///
/// У «Desktop app» клиента Google есть «секрет», но Google сам пишет, что у программ
/// на устройстве он секретом не считается: защищает PKCE.
final class GoogleDesktopAuth {
  GoogleDesktopAuth({
    required this.clientId,
    required this.clientSecret,
    required this.openUrl,
    required this.vault,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String clientId;
  final String clientSecret;

  /// Открыть ссылку в браузере.
  final Future<void> Function(Uri url) openUrl;
  final TokenVault vault;
  final http.Client _client;

  static const scopes = ['openid', 'email', 'profile', driveAppDataScope];
  static const _tokenUrl = 'https://oauth2.googleapis.com/token';

  String? _refresh;
  String? _access;
  String? _idToken;
  DateTime _expires = DateTime(0);
  CloudUser? user;

  /// Вход, сохранённый с прошлого раза; `null` — не входили.
  Future<CloudUser?> restore() async {
    final saved = await vault.read();
    if (saved == null) return null;
    try {
      final json = jsonDecode(saved) as Map<String, Object?>;
      _refresh = json['refresh'] as String;
      return user = CloudUser.fromJson((json['user'] as Map).cast<String, Object?>());
    } on Object {
      return null;
    }
  }

  /// Открыть страницу входа Google и дождаться ответа (до 5 минут).
  Future<CloudUser> signIn() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final redirect = 'http://127.0.0.1:${server.port}';
      final verifier = _randomString(64);
      final state = _randomString(24);
      final challenge = base64Url
          .encode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');
      await openUrl(
        Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
          'client_id': clientId,
          'redirect_uri': redirect,
          'response_type': 'code',
          'scope': scopes.join(' '),
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
          'state': state,
          'access_type': 'offline',
          'prompt': 'consent',
        }),
      );
      String? code;
      String? error;
      await for (final request in server.timeout(const Duration(minutes: 5))) {
        final q = request.uri.queryParameters;
        if (q['state'] != state) {
          request.response.statusCode = 404;
          await request.response.close();
          continue;
        }
        code = q['code'];
        error = q['error'];
        request.response.headers.contentType = ContentType.html;
        request.response.write(_page(code != null));
        await request.response.close();
        break;
      }
      if (code == null) {
        throw SyncRemoteException(
          error == 'access_denied' ? 'Вход отменён' : 'Google не пустил: ${error ?? 'нет ответа'}',
        );
      }
      final json = await _token({
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirect,
        'grant_type': 'authorization_code',
      });
      _refresh = json['refresh_token'] as String?;
      if (_refresh == null) throw const SyncRemoteException('Google не выдал вход надолго');
      final signed = user = _userOf(json['id_token'] as String?);
      await vault.write(jsonEncode({'refresh': _refresh, 'user': signed.toJson()}));
      return signed;
    } on TimeoutException {
      throw const SyncRemoteException('Вход не завершён за 5 минут');
    } finally {
      await server.close(force: true);
    }
  }

  /// Свежий токен доступа для Drive.
  Future<String> accessToken() async {
    if (_access != null && DateTime.now().isBefore(_expires)) return _access!;
    final refresh = _refresh;
    if (refresh == null) throw const SyncRemoteException('Не выполнен вход', signedOut: true);
    final json = await _token({'refresh_token': refresh, 'grant_type': 'refresh_token'});
    await _refreshUser(json['id_token'] as String?);
    return _access!;
  }

  /// Свежее подтверждение, кто вошёл: Google присылает его вместе с токеном доступа.
  Future<String?> idToken() async {
    _access = null;
    await accessToken();
    return _idToken;
  }

  /// С новым токеном Google обычно присылает и свежие имя с фото: так фото появляется
  /// у тех, кто вошёл до аватарок, и обновляется, если его сменили.
  Future<void> _refreshUser(String? idToken) async {
    final old = user;
    if (idToken == null || old == null || _refresh == null) return;
    final CloudUser fresh;
    try {
      fresh = _userOf(idToken);
    } on Object {
      return;
    }
    if (fresh.id != old.id || fresh.photo == null || fresh.photo == old.photo) return;
    final next = user = CloudUser(
      id: old.id,
      email: fresh.email ?? old.email,
      name: fresh.name ?? old.name,
      photo: fresh.photo,
    );
    await vault.write(jsonEncode({'refresh': _refresh, 'user': next.toJson()}));
  }

  Future<void> signOut() async {
    final token = _refresh;
    _refresh = _access = _idToken = user = null;
    await vault.write(null);
    if (token != null) {
      try {
        await _client.post(Uri.https('oauth2.googleapis.com', '/revoke', {'token': token}));
      } on Object {
        // Без сети вход всё равно забыт на устройстве.
      }
    }
  }

  Future<Map<String, Object?>> _token(Map<String, String> fields) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_tokenUrl),
            body: {'client_id': clientId, 'client_secret': clientSecret, ...fields},
          )
          .timeout(const Duration(seconds: 30));
    } on Object catch (e) {
      throw SyncRemoteException('Нет связи с Google: $e', offline: true);
    }
    final json = jsonDecode(response.body) as Map<String, Object?>;
    if (response.statusCode != 200) {
      final signedOut = json['error'] == 'invalid_grant';
      if (signedOut) await vault.write(null);
      throw SyncRemoteException(
        'Google: ${json['error_description'] ?? json['error']}',
        signedOut: signedOut,
      );
    }
    _access = json['access_token'] as String;
    _idToken = json['id_token'] as String?;
    _expires = DateTime.now().add(
      Duration(seconds: ((json['expires_in'] as num?)?.toInt() ?? 3600) - 60),
    );
    return json;
  }

  /// Кто вошёл — из id_token (пришёл прямо от Google по TLS, подпись не проверяем).
  static CloudUser _userOf(String? idToken) {
    final parts = idToken?.split('.');
    if (parts == null || parts.length < 2) return const CloudUser(id: 'google');
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    ) as Map<String, Object?>;
    return CloudUser(
      id: payload['sub'] as String? ?? 'google',
      email: payload['email'] as String?,
      name: payload['name'] as String?,
      photo: payload['picture'] as String?,
    );
  }

  static String _randomString(int length) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return String.fromCharCodes(
      List.generate(length, (_) => chars.codeUnitAt(random.nextInt(chars.length))),
    );
  }

  static String _page(bool ok) =>
      '<!doctype html><meta charset="utf-8"><title>Lumen</title>'
      '<body style="background:#1c1c1e;color:#eee;font:18px -apple-system,Segoe UI,sans-serif;'
      'display:flex;align-items:center;justify-content:center;height:90vh">'
      '<p>${ok ? 'Готово, можно вернуться в Lumen.' : 'Вход не получился. Вернитесь в Lumen и попробуйте ещё раз.'}</p>';
}
