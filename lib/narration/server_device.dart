import 'dart:io';
import 'dart:math';

import 'package:lumen_voice/lumen_voice.dart';

import 'prefs.dart';

/// Как это устройство называет себя серверу голоса: сервер показывает в окне и в панели
/// («Люди»), что нейросеть делает для какого устройства. Номер свой у каждой установки
/// и не синхронизируется (ключ `server.device`), имя — вид устройства и имя компьютера.
void nameThisDevice(Prefs prefs) {
  var id = prefs.getString(_key) ?? '';
  if (id.isEmpty) {
    final random = Random.secure();
    id = List.generate(12, (_) => random.nextInt(36).toRadixString(36)).join();
    prefs.setString(_key, id);
  }
  VoiceServer.device = (id: id, name: deviceName());
}

const _key = 'server.device';

/// «Mac · MacBook-Pro», «Windows · DESKTOP-1», «iPhone/iPad», если система не даёт имени.
String deviceName() {
  final kind = Platform.isIOS
      ? 'iPhone/iPad'
      : Platform.isAndroid
      ? 'Android'
      : Platform.isMacOS
      ? 'Mac'
      : Platform.isWindows
      ? 'Windows'
      : Platform.operatingSystem;
  var host = '';
  try {
    host = Platform.localHostname.split('.').first.trim();
  } catch (_) {}
  if (host.isEmpty || host.toLowerCase() == 'localhost') return kind;
  return '$kind · $host';
}
