import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'sync_remote.dart';

/// Права, которые нужны синхронизации: только скрытая папка приложения в Drive.
/// Другие файлы пользователя Lumen не видит.
const driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';

/// Скрытая папка приложения в Google Drive пользователя (`appDataFolder`).
///
/// Пользователь её не видит среди своих файлов (только размер в настройках Drive),
/// место занимает в его же Drive. Сервер Lumen не нужен.
final class DriveRemote implements SyncRemote {
  DriveRemote({required this.accessToken, http.Client? client}) : _client = client ?? http.Client();

  /// Свежий токен доступа (вход через Google обновляет его сам).
  final Future<String> Function() accessToken;
  final http.Client _client;

  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';

  /// Имя файла → id в Drive (из последнего `list`).
  final _ids = <String, String>{};

  Future<http.Response> _send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final request = http.Request(method, url)
      ..headers.addAll({'Authorization': 'Bearer ${await accessToken()}', ...headers});
    if (body != null) request.bodyBytes = body;
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 60)),
      ).timeout(const Duration(minutes: 3));
    } on SocketException catch (e) {
      throw SyncRemoteException('Нет связи с Google Drive: ${e.message}', offline: true);
    } on TimeoutException {
      throw const SyncRemoteException('Google Drive не ответил', offline: true);
    } on http.ClientException catch (e) {
      throw SyncRemoteException('Нет связи с Google Drive: ${e.message}', offline: true);
    }
    if (response.statusCode == 401) {
      throw const SyncRemoteException('Вход в Google больше не действует', signedOut: true);
    }
    if (response.statusCode == 403 && response.body.contains('storageQuotaExceeded')) {
      throw const SyncRemoteException('В Google Диске кончилось место', full: true);
    }
    if (response.statusCode >= 400 && !(method == 'DELETE' && response.statusCode == 404)) {
      throw SyncRemoteException('Google Drive: ${response.statusCode} ${response.body}');
    }
    return response;
  }

  @override
  Future<Set<String>> list() async {
    _ids.clear();
    String? page;
    do {
      final url = Uri.parse(_api).replace(
        queryParameters: {
          'spaces': 'appDataFolder',
          'fields': 'nextPageToken,files(id,name)',
          'pageSize': '1000',
          'pageToken': ?page,
        },
      );
      final json = jsonDecode((await _send('GET', url)).body) as Map<String, Object?>;
      for (final f in (json['files'] as List? ?? const []).cast<Map<String, Object?>>()) {
        _ids[f['name'] as String] = f['id'] as String;
      }
      page = json['nextPageToken'] as String?;
    } while (page != null);
    return _ids.keys.toSet();
  }

  Future<String?> _idOf(String name) async {
    if (!_ids.containsKey(name)) await list();
    return _ids[name];
  }

  @override
  Future<List<int>?> read(String name) async {
    final id = await _idOf(name);
    if (id == null) return null;
    final response = await _send('GET', Uri.parse('$_api/$id?alt=media'));
    return response.bodyBytes;
  }

  @override
  Future<void> write(String name, List<int> bytes) async {
    final id = await _idOf(name);
    if (id != null) {
      await _send(
        'PATCH',
        Uri.parse('$_upload/$id?uploadType=media'),
        headers: {'Content-Type': 'application/octet-stream'},
        body: bytes,
      );
      return;
    }
    const boundary = 'lumen-sync-boundary';
    final meta = jsonEncode({
      'name': name,
      'parents': ['appDataFolder'],
    });
    final body = <int>[
      ...utf8.encode(
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n',
      ),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];
    final response = await _send(
      'POST',
      Uri.parse('$_upload?uploadType=multipart&fields=id'),
      headers: {'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body,
    );
    _ids[name] = (jsonDecode(response.body) as Map<String, Object?>)['id'] as String;
  }

  @override
  Future<void> delete(String name) async {
    final id = await _idOf(name);
    if (id == null) return;
    await _send('DELETE', Uri.parse('$_api/$id'));
    _ids.remove(name);
  }
}
