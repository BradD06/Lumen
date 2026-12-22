import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';

import '../narration/prefs.dart';
import '../sync/sync_controller.dart';

/// Скачать фото по ссылке; `null` — не получилось.
typedef PhotoFetcher = Future<Uint8List?> Function(Uri url);

/// Аватарка на кнопке профиля (Брэд, 21.12.2026): своё фото, иначе фото из Google,
/// иначе первая буква имени, а без входа — значок.
///
/// Выбор лежит в настройке [choiceKey] и ходит между устройствами; само фото —
/// картинка в хранилище книг, синхронизация отправляет её вместе с настройкой.
class AvatarController extends ChangeNotifier {
  AvatarController({required this.store, required this.prefs, this.sync, PhotoFetcher? fetch})
    : _fetch = fetch ?? fetchPhoto {
    sync?.addListener(_reload);
    _reload();
  }

  final BookStore store;
  final Prefs prefs;
  final SyncController? sync;
  final PhotoFetcher _fetch;

  /// Имя своей картинки, [removed] — фото убрали, пусто — фото из Google.
  static const choiceKey = SyncController.avatarKey;
  static const removed = 'none';

  /// Скачанное фото Google, «ссылка\nимя картинки»: видно и без сети. Не синхронизируется.
  static const _googleKey = 'profile.googlePhoto';

  Uint8List? _photo;
  Uint8List? _googlePhoto;
  String? _shown;
  String? _shownGoogle;

  /// Ссылка, которая качается или не скачалась; повтор — не раньше [_retryAt].
  String? _tried;
  DateTime? _retryAt;
  bool _disposed = false;

  /// Что показать на кнопке; `null` — букву или значок.
  Uint8List? get photo => _photo;

  /// Фото аккаунта Google, если оно есть (для строки «Взять фото из Google»).
  Uint8List? get googlePhoto => _googlePhoto;

  CloudUser? get user => sync?.user;

  /// Первая буква имени или почты; `null` — вход не выполнен.
  String? get letter {
    for (final text in [user?.name, user?.email]) {
      final t = text?.trim() ?? '';
      if (t.isNotEmpty) return String.fromCharCode(t.runes.first).toUpperCase();
    }
    return null;
  }

  Future<void> useOwn(Uint8List jpg) async {
    final name = await store.savePicture(jpg);
    _choose(name);
  }

  void useGoogle() => _choose('');

  void remove() => _choose(removed);

  void _choose(String choice) {
    prefs.setString(choiceKey, choice);
    sync?.syncSoon();
    _reload();
  }

  /// Какая картинка Google подходит вошедшему. Пока вход восстанавливается,
  /// остаётся прошлая, чтобы кнопка не мигала при запуске.
  String? get _googleName {
    final saved = (prefs.getString(_googleKey) ?? '').split('\n');
    if (saved.length != 2) return null;
    final signed = user;
    if (signed == null) return sync?.remembered ?? false ? saved[1] : null;
    return signed.photo == saved[0] ? saved[1] : null;
  }

  void _reload() {
    final url = user?.photo;
    final googleName = _googleName;
    if (url != null && googleName == null) {
      final now = DateTime.now();
      if (_tried != url || (_retryAt?.isBefore(now) ?? true)) {
        _tried = url;
        _retryAt = now.add(const Duration(minutes: 4));
        unawaited(_download(url));
      }
    }
    unawaited(_show(prefs.getString(choiceKey) ?? '', googleName));
    // Имя и состояние синхронизации могли поменяться и без нового фото.
    if (!_disposed) notifyListeners();
  }

  Future<void> _show(String choice, String? googleName) async {
    if (choice == _shown && googleName == _shownGoogle) return;
    _shown = choice;
    _shownGoogle = googleName;
    final google = await _read(googleName);
    final own = choice.isEmpty || choice == removed ? null : await _read(choice);
    // Пока читали, выбрали другое.
    if (_disposed || choice != _shown || googleName != _shownGoogle) return;
    _googlePhoto = google;
    _photo = choice == removed ? null : own ?? google;
    notifyListeners();
  }

  Future<Uint8List?> _read(String? name) async {
    if (name == null || !isPictureName(name)) return null;
    try {
      final bytes = await store.readPicture(name);
      return bytes == null ? null : Uint8List.fromList(bytes);
    } on Object catch (e) {
      debugPrint('Аватарка не прочиталась: $e');
      return null;
    }
  }

  Future<void> _download(String url) async {
    try {
      final uri = googlePhotoUrl(url);
      final bytes = uri == null ? null : await _fetch(uri);
      if (bytes == null || _disposed) return;
      final name = await store.savePicture(bytes);
      if (_disposed) return;
      prefs.setString(_googleKey, '$url\n$name');
      _reload();
    } on Object catch (e) {
      debugPrint('Фото Google не скачалось: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    sync?.removeListener(_reload);
    super.dispose();
  }
}

/// Ссылка на фото Google покрупнее (по умолчанию отдают 96 точек); `null` — не адрес Google.
Uri? googlePhotoUrl(String url) {
  final uri = Uri.tryParse(url.replaceFirst(RegExp(r'=s\d+(-c)?$'), '=s512-c'));
  if (uri == null || uri.scheme != 'https') return null;
  return uri.host.endsWith('.googleusercontent.com') ? uri : null;
}

/// Скачать фото, не больше 5 МБ.
Future<Uint8List?> fetchPhoto(Uri url) async {
  const limit = 5 * 1024 * 1024;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final response = await (await client.getUrl(url)).close().timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final part in response.timeout(const Duration(seconds: 30))) {
      bytes.add(part);
      if (bytes.length > limit) return null;
    }
    return bytes.takeBytes();
  } finally {
    client.close(force: true);
  }
}
