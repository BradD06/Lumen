import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'catalog.dart';
import 'language.dart';
import 'server_link.dart';
import 'voice_design.dart';
import 'voice_error.dart';

/// Голос, который знает сервер (`GET /v1/voices`).
final class VoiceInfo {
  const VoiceInfo({required this.id, required this.name, this.custom = false, this.about = ''});

  final String id;
  final String name;

  /// Короткая подпись: каким голос задуман («Низкий и весомый…»). Пусто — сервер не сказал.
  final String about;

  /// Голос сделан в приложении по описанию: его можно убрать отсюда же.
  final bool custom;

  @override
  bool operator ==(Object other) =>
      other is VoiceInfo &&
      other.id == id &&
      other.name == name &&
      other.custom == custom &&
      other.about == about;

  @override
  int get hashCode => Object.hash(id, name, custom, about);

  @override
  String toString() => 'VoiceInfo($id, $name)';
}

/// Клиент сервера голоса lumen-voice-server (Qwen3-TTS). Сервер отдаёт фразу mp3 или wav,
/// время слов считается по самому звуку (`SpeechAlignment`).
final class VoiceServer {
  VoiceServer(
    this.link, {
    http.Client? client,
    Future<bool> Function()? isOnline,
    this.speakWait = speakTimeout,
  }) : _client = client ?? http.Client(),
       _isOnline = isOnline ?? _probeInternet;

  final ServerLink link;
  final http.Client _client;
  final Future<bool> Function() _isOnline;

  /// Сколько ждать звук одной фразы.
  final Duration speakWait;

  /// Первая фраза может идти долго: сервер прогревается. Не дождались, а сервер на связи —
  /// [VoiceErrorKind.slow]: сервер доделает фразу, повтор заберёт её из кэша сервера.
  static const speakTimeout = Duration(seconds: 120);
  static const requestTimeout = Duration(seconds: 20);

  Future<List<VoiceInfo>> voices() async {
    final response = await _send(() => _client.get(link.voices, headers: _headers), requestTimeout);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return const [];
    }
    final list = json is Map ? json['voices'] : null;
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map && item['id'] is String && item['name'] is String)
          VoiceInfo(
            id: item['id'] as String,
            name: item['name'] as String,
            custom: item['custom'] == true,
            about: item['about'] is String ? (item['about'] as String).trim() : '',
          ),
    ];
  }

  // ——— Голос по описанию ———

  /// Варианты голоса бывают по 10 секунд wav: дольше обычного запроса.
  static const variantTimeout = Duration(seconds: 60);

  /// Можно ли делать голоса по описанию и что сервер делает сейчас. Старый сервер — [DesignInfo.outdated].
  Future<DesignInfo> designInfo() async {
    try {
      final response = await _send(
        () => _client.get(link.design, headers: _headers),
        requestTimeout,
      );
      return DesignInfo.fromJson(_json(response));
    } on VoiceError catch (error) {
      if (error.status == 404) return DesignInfo.outdated;
      rethrow;
    }
  }

  /// Попросить три варианта голоса. [attempt] — «ещё три»: другие варианты того же описания.
  Future<DesignJob> startDesign(String description, {int attempt = 0}) async {
    final response = await _send(
      () => _client.post(
        link.design,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'description': description, 'attempt': attempt}),
      ),
      requestTimeout,
    );
    return DesignJob.fromJson(_json(response)) ??
        (throw const VoiceError(VoiceErrorKind.server, detail: 'сервер не принял описание'));
  }

  /// Как идут дела у просьбы.
  Future<DesignJob> designStatus(String job) async {
    final response = await _send(
      () => _client.get(link.designJob(job), headers: _headers),
      requestTimeout,
    );
    return DesignJob.fromJson(_json(response)) ??
        (throw const VoiceError(VoiceErrorKind.server, detail: 'нет такого голоса'));
  }

  /// Звук варианта (wav), чтобы послушать.
  Future<Uint8List> designVariant(String job, int variant) async {
    final response = await _send(
      () => _client.get(link.designJob(job, variant), headers: _headers),
      variantTimeout,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Оставить вариант: он становится голосом сервера с именем [name].
  Future<VoiceInfo> keepDesign(String job, int variant, {required String name}) async {
    final response = await _send(
      () => _client.post(
        link.designJob(job, variant),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'name': name}),
      ),
      requestTimeout,
    );
    final voice = switch (_json(response)) {
      {
        'voice':
            {'id': final String id, 'name': final String name} && final Map<Object?, Object?> v,
      } =>
        VoiceInfo(
          id: id,
          name: name,
          custom: true,
          about: v['about'] is String ? v['about'] as String : '',
        ),
      _ => null,
    };
    return voice ?? (throw const VoiceError(VoiceErrorKind.server, detail: 'голос не сохранился'));
  }

  /// Убрать голос, сделанный в приложении.
  Future<void> deleteVoice(String id) async {
    await _send(() => _client.delete(link.voice(id), headers: _headers), requestTimeout);
  }

  // ——— Каталог ———

  /// Каталог сервера. Старый сервер без каталога — пустой каталог.
  Future<Catalog> catalog() async {
    try {
      final response = await _send(
        () => _client.get(link.catalog, headers: _headers),
        requestTimeout,
      );
      return Catalog.fromJson(_json(response));
    } on VoiceError catch (error) {
      if (error.status == 404) return Catalog.empty;
      rethrow;
    }
  }

  /// Книга каталога с текстом и состоянием глав; `null` — её убрали с сервера.
  Future<CatalogBook?> catalogBook(String id, {String? voice}) async {
    try {
      final response = await _send(
        () => _client.get(link.catalogBook(id, voice: voice), headers: _headers),
        variantTimeout,
      );
      return CatalogBook.fromJson(_json(response));
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// То же, что [catalogBook], но как пришло с сервера: приложение хранит копию на диске,
  /// чтобы слушать скачанное и без сервера.
  Future<String?> catalogBookJson(String id, {String? voice}) async {
    try {
      final response = await _send(
        () => _client.get(link.catalogBook(id, voice: voice), headers: _headers),
        variantTimeout,
      );
      return utf8.decode(response.bodyBytes);
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Обложка книги каталога; `null` — её нет.
  Future<Uint8List?> catalogCover(String id) async {
    try {
      final response = await _send(
        () => _client.get(link.catalogCover(id), headers: _headers),
        requestTimeout,
      );
      return response.bodyBytes.isEmpty ? null : response.bodyBytes;
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Звук части главы, озвученной заранее.
  Future<Uint8List> catalogAudio(String id, int chapter, int part, {String? voice}) async {
    final response = await _send(
      () => _client.get(link.catalogAudio(id, chapter, part, voice: voice), headers: _headers),
      variantTimeout,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Имя файла в кеше для части главы из каталога.
  String catalogCacheKey(String id, String voice, int chapter, int part) {
    final host = link.baseUrl.hasPort
        ? '${link.baseUrl.host}:${link.baseUrl.port}'
        : link.baseUrl.host;
    return sha256.convert(utf8.encode('catalog|$host|$id|$voice|$chapter|$part')).toString();
  }

  static Object? _json(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  /// Звук одной фразы (mp3 или wav).
  Future<Uint8List> speak(String text, {required String voice, String? language}) async {
    final body = <String, String>{'text': text, 'voice': voice};
    final code = VoiceLanguages.code(language);
    if (code != null) body['language'] = code;
    final response = await _send(
      () => _client.post(
        link.speak,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
      speakWait,
      slowIfAlive: true,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Сервер жив (`/health` без ключа).
  Future<bool> isAlive() async {
    try {
      await _send(() => _client.get(link.health), requestTimeout);
      return true;
    } on VoiceError {
      return false;
    }
  }

  /// Имя файла в кеше: от сервера, голоса, языка и текста. Другой голос — другая озвучка.
  String cacheKey(String text, {required String voice, String? language}) {
    final code = VoiceLanguages.code(language) ?? '';
    final host = link.baseUrl.hasPort
        ? '${link.baseUrl.host}:${link.baseUrl.port}'
        : link.baseUrl.host;
    return sha256.convert(utf8.encode('lumen|$host|$voice|$code|$text')).toString();
  }

  void close() => _client.close();

  Map<String, String> get _headers => {if (link.key != null) 'Authorization': 'Bearer ${link.key}'};

  Future<http.Response> _send(
    Future<http.Response> Function() request,
    Duration timeout, {
    bool slowIfAlive = false,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      if (slowIfAlive && await _answers()) throw const VoiceError(VoiceErrorKind.slow);
      throw await _unreachable();
    } on SocketException {
      throw await _unreachable();
    } on http.ClientException {
      throw await _unreachable();
    } on HandshakeException {
      throw const VoiceError(VoiceErrorKind.notResponding);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw parseError(response.statusCode, response.bodyBytes);
    }
    return response;
  }

  /// Сервер отвечает на `/health` за несколько секунд: он на связи, просто занят.
  Future<bool> _answers() async {
    try {
      final response = await _client.get(link.health).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Не дозвонились: нет сети вообще или молчит сам сервер.
  Future<VoiceError> _unreachable() async {
    final online = await _isOnline().catchError((_) => false);
    return VoiceError(online ? VoiceErrorKind.notResponding : VoiceErrorKind.noInternet);
  }

  static VoiceError parseError(int status, List<int> body) {
    var detail = '';
    try {
      final json = jsonDecode(utf8.decode(body, allowMalformed: true));
      if (json is Map && json['error'] is String) detail = json['error'] as String;
    } on FormatException {
      // Не JSON: текст ошибки не нужен.
    }
    return switch (status) {
      401 || 403 => VoiceError(VoiceErrorKind.wrongKey, status: status, detail: detail),
      502 || 503 || 504 => VoiceError(VoiceErrorKind.starting, status: status, detail: detail),
      _ => VoiceError(VoiceErrorKind.server, status: status, detail: detail),
    };
  }

  /// Есть ли интернет: удаётся ли узнать адрес хотя бы одного общеизвестного сайта.
  /// Ничего о пользователе не отправляется, только DNS-запрос.
  static Future<bool> _probeInternet() async {
    for (final host in const ['one.one.one.one', 'dns.google']) {
      try {
        final found = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
        if (found.isNotEmpty) return true;
      } catch (_) {
        // Пробуем следующий.
      }
    }
    return false;
  }
}
