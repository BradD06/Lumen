import 'dart:convert';

import 'server_link.dart';

/// Защищённое хранилище системы (Связка ключей на Mac и iPhone, Keystore на Android,
/// диспетчер учётных данных на Windows). Само хранилище — в приложении
/// (`lib/narration/secure_secret_store.dart`), здесь только то, что ему нужно уметь.
abstract interface class SecretStore {
  Future<String?> read(String name);
  Future<void> write(String name, String value);
  Future<void> delete(String name);
}

/// Хранилище в памяти: для тестов и пока приложение не запущено на устройстве.
final class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;

  @override
  Future<void> delete(String name) async => values.remove(name);
}

/// Сервер, к которому уже подключались: «Домашний» или «Удалённый», чтобы переключаться
/// между ними, не ища ссылку заново (Брэд, 21.12.2026).
final class SavedServer {
  const SavedServer({required this.name, required this.link});

  final String name;
  final ServerLink link;

  Uri get baseUrl => link.baseUrl;

  /// Тот же сервер: адрес совпадает (ключ мог смениться).
  bool sameAs(ServerLink other) => baseUrl.toString() == other.baseUrl.toString();

  Map<String, Object?> toJson() => {
    'name': name,
    'address': baseUrl.toString(),
    if (link.key != null) 'key': link.key,
  };

  static SavedServer? fromJson(Object? json) {
    if (json is! Map) return null;
    final address = json['address'];
    final link = address is String ? ServerLink.parse(address) : null;
    if (link == null) return null;
    final name = json['name'];
    final key = json['key'];
    return SavedServer(
      name: name is String && name.isNotEmpty ? name : kindName(link),
      link: ServerLink(baseUrl: link.baseUrl, key: key is String ? key : null),
    );
  }

  /// «Домашний» — сервер в своей сети (этот компьютер, домашняя сеть, Tailscale),
  /// иначе «Удалённый» (арендованный, через интернет).
  static String kindName(ServerLink link) => isHome(link.baseUrl.host) ? 'Домашний' : 'Удалённый';

  static bool isHome(String host) {
    final h = host.toLowerCase();
    if (h == 'localhost' || h.endsWith('.local') || h.endsWith('.ts.net')) return true;
    final parts = h.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 127 ||
        a == 10 ||
        (a == 192 && b == 168) ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 100 && b >= 64 && b <= 127); // адреса Tailscale
  }
}

/// Адрес и ключ сервера голоса. Ключ лежит только в защищённом хранилище, никогда в обычных
/// настройках или в репозитории; адрес — там же, чтобы они не разошлись. Там же список
/// серверов, к которым подключались, с их ключами.
final class VoiceServerSettings {
  const VoiceServerSettings(this.store);

  final SecretStore store;

  static const addressName = 'voice.server.address';
  static const keyName = 'voice.server.key';
  static const savedName = 'voice.server.saved';

  /// Сервер, к которому подключились последним; `null`, если его ещё не задали
  /// или отключились.
  Future<ServerLink?> load() async {
    final address = await store.read(addressName);
    if (address == null) return null;
    final link = ServerLink.parse(address);
    if (link == null) return null;
    return ServerLink(baseUrl: link.baseUrl, key: await store.read(keyName));
  }

  /// Сделать [link] нынешним сервером и запомнить его в списке.
  Future<List<SavedServer>> save(ServerLink link) async {
    await store.write(addressName, link.baseUrl.toString());
    final key = link.key;
    if (key == null) {
      await store.delete(keyName);
    } else {
      await store.write(keyName, key);
    }
    return remember(link);
  }

  /// Отключиться: дальше читает системный голос. Список серверов остаётся.
  Future<void> forget() async {
    await store.delete(addressName);
    await store.delete(keyName);
  }

  /// Серверы, к которым подключались. Сервер, заданный до появления списка, попадает в него.
  Future<List<SavedServer>> saved() async {
    final list = await _readSaved();
    if (list.isNotEmpty) return list;
    final current = await load();
    return current == null ? const [] : remember(current);
  }

  /// Добавить сервер в список или обновить ключ уже известного.
  Future<List<SavedServer>> remember(ServerLink link) async {
    final list = await _readSaved();
    final i = list.indexWhere((s) => s.sameAs(link));
    if (i >= 0) {
      list[i] = SavedServer(name: list[i].name, link: link);
    } else {
      final kind = SavedServer.kindName(link);
      var name = kind;
      for (var n = 2; list.any((s) => s.name == name); n++) {
        name = '$kind $n';
      }
      list.add(SavedServer(name: name, link: link));
    }
    await _writeSaved(list);
    return list;
  }

  /// Убрать сервер из списка; если он нынешний — отключиться от него.
  Future<List<SavedServer>> remove(SavedServer server) async {
    final list = await _readSaved()
      ..removeWhere((s) => s.sameAs(server.link));
    await _writeSaved(list);
    final current = await load();
    if (current != null && server.sameAs(current)) await forget();
    return list;
  }

  Future<List<SavedServer>> _readSaved() async {
    final text = await store.read(savedName);
    if (text == null) return [];
    try {
      final json = jsonDecode(text);
      if (json is! List) return [];
      return json.map(SavedServer.fromJson).whereType<SavedServer>().toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> _writeSaved(List<SavedServer> list) async {
    if (list.isEmpty) {
      await store.delete(savedName);
    } else {
      await store.write(savedName, jsonEncode([for (final s in list) s.toJson()]));
    }
  }
}
