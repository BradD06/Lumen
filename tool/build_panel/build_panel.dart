// Сборщик Lumen: собирает приложение кнопкой, без команд в Терминале (Брэд, 17.12.2026).
//
// Работает на том компьютере, где запущен: страница http://127.0.0.1:8093 (её же открывают
// кнопки «Собрать» в панели сервера голоса). Берёт свежий main из GitHub, собирает и ставит:
// Mac, iPhone и iPad собирает только Mac (нужен Xcode), Windows только Windows, Android оба.
// Запускается сам при входе в систему: см. tool/build_panel/README.md.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const port = 8093;

/// Код выхода, когда сборщик уже запущен: циклы перезапуска на нём останавливаются.
const alreadyRunning = 3;

/// Код выхода после обновления самого сборщика: цикл перезапуска запускает новую версию.
const updated = 75;

class Target {
  const Target(this.id, this.title, this.can, this.why);
  final String id;
  final String title;
  final bool can;
  final String why;
}

final targets = [
  Target('macos', 'Mac', Platform.isMacOS, 'Собирается только на Mac'),
  Target('ios', 'iPhone', Platform.isMacOS, 'Собирается только на Mac с Xcode'),
  Target('ipad', 'iPad', Platform.isMacOS, 'Собирается только на Mac с Xcode'),
  Target('windows', 'Windows', Platform.isWindows, 'Собирается только на Windows'),
  Target('android', 'Android', Platform.isMacOS || Platform.isWindows, ''),
];

class BuildFailure implements Exception {
  BuildFailure(this.message);
  final String message;
}

late final Directory project;
late final Map<String, String> env;
late final String selfSource;
final log = <String>[];
final last = <String, Map<String, Object?>>{};
String? running;
Process? current;
var cancelled = false;
var restartAfterBuild = false;

Future<void> main() async {
  final script = File.fromUri(Platform.script);
  project = script.parent.parent.parent;
  selfSource = script.readAsStringSync();
  env = await _environment();
  final HttpServer server;
  try {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  } on SocketException {
    stdout.writeln('Сборщик уже работает: http://127.0.0.1:$port');
    exit(alreadyRunning);
  }
  stdout.writeln('Сборщик Lumen: http://127.0.0.1:$port (папка ${project.path})');
  await for (final request in server) {
    unawaited(_handle(request).catchError((Object e) => _send(request, 500, {'error': '$e'})));
  }
}

// --- адреса ---

Future<void> _handle(HttpRequest request) async {
  final host = request.headers.host ?? '';
  // Только 127.0.0.1 и localhost: чужой сайт не может подменить адрес (DNS rebinding).
  if (host != '127.0.0.1' && host != 'localhost') {
    return _send(request, 403, {'error': 'Только с этого компьютера'});
  }
  final path = request.uri.path;
  if (request.method == 'GET' && path == '/') {
    final page = File('${project.path}/tool/build_panel/page.html').readAsStringSync();
    request.response.headers.contentType = ContentType.html;
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(page);
    return request.response.close();
  }
  if (request.method == 'GET' && path == '/status') return _send(request, 200, _status());
  if (request.method != 'POST') return _send(request, 404, {'error': 'Нет такой страницы'});
  // Нажать «Собрать» может только сама страница сборщика, не чужой сайт.
  final origin = request.headers.value('origin') ?? '';
  if (origin != 'http://127.0.0.1:$port' && origin != 'http://localhost:$port') {
    return _send(request, 403, {'error': 'Только со страницы сборщика'});
  }
  if (path == '/cancel') {
    _cancel();
    return _send(request, 200, _status());
  }
  final id = path.startsWith('/build/') ? path.substring(7) : '';
  final target = targets.where((t) => t.id == id).firstOrNull;
  if (target == null) return _send(request, 404, {'error': 'Нет такой платформы'});
  if (!target.can) return _send(request, 409, {'error': target.why});
  if (running != null) return _send(request, 409, {'error': 'Уже идёт сборка, дождитесь'});
  unawaited(_build(target));
  return _send(request, 200, _status());
}

Future<void> _send(HttpRequest request, int code, Object data) {
  request.response
    ..statusCode = code
    ..headers.contentType = ContentType.json
    ..headers.set('Cache-Control', 'no-store')
    ..write(jsonEncode(data));
  return request.response.close();
}

Map<String, Object?> _status() => {
  'machine': Platform.isMacOS ? 'Mac' : (Platform.isWindows ? 'Windows' : Platform.operatingSystem),
  'folder': project.path,
  'running': running,
  'log': log.length > 600 ? log.sublist(log.length - 600) : log,
  'targets': [
    for (final t in targets)
      {'id': t.id, 'title': t.title, 'can': t.can, 'why': t.why, 'last': last[t.id]},
  ],
};

// --- сборка ---

Future<void> _build(Target target) async {
  running = target.id;
  cancelled = false;
  log.clear();
  final started = DateTime.now();
  final result = <String, Object?>{'state': 'running', 'started': started.millisecondsSinceEpoch};
  last[target.id] = result;
  try {
    result['commit'] = await _update();
    final defines = File('${project.path}/google_sync.json').existsSync()
        ? ['--dart-define-from-file=google_sync.json']
        : <String>[];
    if (defines.isEmpty) {
      _say('Нет google_sync.json: вход через Google на Mac и Windows не заработает.');
    }
    switch (target.id) {
      case 'macos':
        await _mac(defines);
      case 'ios':
        // Своя сборка, не для App Store: там поле подарочного ключа запрещено (правило 3.1.1).
        await _apple([...defines, '--dart-define=LUMEN_GIFT_KEYS=true'], ipad: false);
      case 'ipad':
        await _apple([...defines, '--dart-define=LUMEN_GIFT_KEYS=true'], ipad: true);
      case 'windows':
        await _windows(defines);
      case 'android':
        await _android(defines);
    }
    result['state'] = 'ok';
    _say('');
    _say('Готово.');
  } on BuildFailure catch (e) {
    result['state'] = cancelled ? 'cancelled' : 'failed';
    if (!cancelled) result['error'] = e.message;
    _say('');
    _say(cancelled ? 'Сборка остановлена.' : '!! ${e.message}');
  } catch (e) {
    result['state'] = 'failed';
    result['error'] = '$e';
    _say('!! $e');
  }
  result['seconds'] = DateTime.now().difference(started).inSeconds;
  running = null;
  current = null;
  if (restartAfterBuild) {
    // Страница успевает получить итог, потом цикл перезапуска поднимает новую версию.
    _say('Сборщик обновился и перезапустится через несколько секунд.');
    Timer(const Duration(seconds: 4), () => exit(updated));
  }
}

void _cancel() {
  if (running == null) return;
  cancelled = true;
  final process = current;
  if (process == null) return; // остановится перед следующим шагом
  if (Platform.isWindows) {
    // flutter.bat запускает дочерние процессы: гасим всё дерево.
    Process.runSync('taskkill', ['/PID', '${process.pid}', '/T', '/F']);
  } else {
    Process.runSync('pkill', ['-TERM', '-P', '${process.pid}']);
    process.kill();
  }
}

/// Свежий main из GitHub, как «Забрать свежую версию» в docs/RUNNING.md.
Future<String> _update() async {
  _step('Беру свежую версию из GitHub');
  final changes = (await _capture('git', ['status', '--porcelain', '--untracked-files=no'])).trim();
  if (changes.isNotEmpty) {
    // Обычно это .DS_Store от Finder или остатки чужой ветки. Не выбрасываем, а откладываем:
    // вернуть можно командой git stash pop.
    _say('В папке были изменения, откладываю их в сторону (git stash):');
    for (final line in LineSplitter.split(changes)) {
      _say('  $line');
    }
    await _run('git', [
      'stash',
      'push',
      '-m',
      'Сборщик Lumen',
    ], 'Не получилось отложить изменения.');
  }
  await _run('git', [
    'fetch',
    'origin',
    'main',
  ], 'Не удалось скачать обновления. Проверьте интернет.');
  await _run('git', ['checkout', 'main'], 'Не получилось перейти на main.');
  await _run('git', [
    'merge',
    '--ff-only',
    'origin/main',
  ], 'Не получилось обновить main: в нём есть свои коммиты.');
  final script = File('${project.path}/tool/build_panel/build_panel.dart');
  if (script.existsSync() && script.readAsStringSync() != selfSource) restartAfterBuild = true;
  final commit = (await _capture('git', ['log', '-1', '--format=%h %s'])).trim();
  _say('Версия: $commit');
  return commit;
}

Future<void> _mac(List<String> defines) async {
  await Process.run('osascript', ['-e', 'quit app "lumen"']);
  _step('Собираю для Mac');
  await _flutter(['build', 'macos', '--release', ...defines]);
  final built = '${project.path}/build/macos/Build/Products/Release/lumen.app';
  var apps = '/Applications';
  if (!_writable(apps)) apps = '${Platform.environment['HOME']}/Applications';
  Directory(apps).createSync(recursive: true);
  final dest = '$apps/Lumen.app';
  _step('Ставлю в $apps и открываю');
  if (Directory(dest).existsSync()) Directory(dest).deleteSync(recursive: true);
  await _run('ditto', [built, dest], 'Не получилось скопировать приложение в $apps.');
  await _run('open', [dest], 'Приложение собрано, но не открылось: $dest');
}

/// iPhone и iPad: сборка одна, отличается только устройство, на которое ставим.
Future<void> _apple(List<String> defines, {required bool ipad}) async {
  final title = ipad ? 'iPad' : 'iPhone';
  _step('Ищу $title');
  final device = pickApple(await _devices(), await _appleTypes(), ipad: ipad);
  if (device == null) {
    throw BuildFailure(
      '$title не найден. Подключите его кабелем к Mac, разблокируйте и нажмите «Собрать» снова. '
      'Если $title спросит «Доверять этому компьютеру?», ответьте «Доверять».',
    );
  }
  _say('Нашёл: ${device['name']}');
  _step('Собираю и ставлю на ${device['name']} (5-10 минут)');
  await _flutter(['run', '--release', '--no-resident', '-d', '${device['id']}', ...defines]);
  _say(
    'Приложение установлено на $title. Бесплатная подпись Apple работает 7 дней, потом нажмите снова.',
  );
}

Future<void> _windows(List<String> defines) async {
  // Запущенный Lumen держит lumen.exe, и сборка падает «файл занят».
  final killed = await Process.run('taskkill', ['/IM', 'lumen.exe', '/F']);
  if (killed.exitCode == 0) _say('Закрыл запущенный Lumen, иначе файл занят.');
  _step('Собираю для Windows');
  await _flutter(['build', 'windows', '--release', ...defines]);
  final exe = '${project.path}\\build\\windows\\x64\\runner\\Release\\lumen.exe';
  _step('Открываю');
  await Process.start(exe, [], mode: ProcessStartMode.detached);
}

Future<void> _android(List<String> defines) async {
  _step('Ищу телефон Android');
  final phone = (await _devices())
      .where((d) => '${d['targetPlatform']}'.startsWith('android'))
      .firstOrNull;
  if (phone != null) {
    _say('Нашёл: ${phone['name']}');
    _step('Собираю и ставлю на ${phone['name']}');
    await _flutter(['run', '--release', '--no-resident', '-d', '${phone['id']}', ...defines]);
    return;
  }
  _say('Телефон не подключён: соберу файл APK, его можно перекинуть на телефон и открыть.');
  _step('Собираю для Android');
  await _flutter(['build', 'apk', '--release', ...defines]);
  final folder = [
    project.path,
    'build',
    'app',
    'outputs',
    'flutter-apk',
  ].join(Platform.pathSeparator);
  _say('Файл: $folder${Platform.pathSeparator}app-release.apk');
  try {
    await Process.run(Platform.isWindows ? 'explorer' : 'open', [folder]);
  } on ProcessException {
    // Папку просто не открыли: путь к файлу уже в журнале.
  }
}

// --- помощники ---

/// Нужное устройство Apple из списка `flutter devices`. Flutter не различает iPhone и iPad
/// (у обоих targetPlatform «ios»): тип берём у Xcode ([types]: id → «iPhone» / «iPad»),
/// а если Xcode его не назвал, смотрим на имя устройства.
Map<String, Object?>? pickApple(
  List<Map<String, Object?>> devices,
  Map<String, String> types, {
  required bool ipad,
}) => devices.where((d) {
  if (d['targetPlatform'] != 'ios' || d['emulator'] == true) return false;
  final type = types['${d['id']}'] ?? '${d['name']}';
  return type.toLowerCase().contains('ipad') == ipad;
}).firstOrNull;

/// Типы устройств из ответа `xcrun devicectl list devices` (Xcode 15 и новее).
Map<String, String> appleTypes(String json) {
  final types = <String, String>{};
  try {
    if (jsonDecode(json) case {'result': {'devices': final List<Object?> devices}}) {
      for (final d in devices) {
        if (d case {
          'hardwareProperties': {'udid': final String id, 'deviceType': final String type},
        }) {
          types[id] = type;
        }
      }
    }
  } on FormatException {
    // Xcode не ответил: остаётся имя устройства.
  }
  return types;
}

Future<Map<String, String>> _appleTypes() async {
  final folder = Directory.systemTemp.createTempSync('lumen-devices');
  try {
    final file = File('${folder.path}/devices.json');
    await _capture('xcrun', ['devicectl', 'list', 'devices', '--json-output', file.path]);
    return file.existsSync() ? appleTypes(file.readAsStringSync()) : {};
  } finally {
    folder.deleteSync(recursive: true);
  }
}

Future<List<Map<String, Object?>>> _devices() async {
  final out = await _capture('flutter', ['devices', '--machine'], shell: true);
  final start = out.indexOf('[');
  if (start < 0) return [];
  try {
    return (jsonDecode(out.substring(start)) as List).cast<Map<String, Object?>>();
  } on FormatException {
    return [];
  }
}

Future<void> _flutter(List<String> args) => _run(
  'flutter',
  args,
  'Сборка не удалась, ошибка выше. Если непонятно, пришлите этот журнал.',
  shell: true,
);

Future<void> _run(String exe, List<String> args, String failure, {bool shell = false}) async {
  if (cancelled) throw BuildFailure('Остановлено');
  _say('> $exe ${args.join(' ')}');
  final Process process;
  try {
    process = await Process.start(
      _which(exe),
      args,
      workingDirectory: project.path,
      environment: env,
      runInShell: shell && Platform.isWindows,
    );
  } on ProcessException {
    throw BuildFailure('Не найдена программа «$exe». Проверьте установку по docs/RUNNING.md.');
  }
  current = process;
  await process.stdin.close();
  final lines = [process.stdout, process.stderr].map(
    (s) => s.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()),
  );
  await Future.wait([for (final l in lines) l.forEach(_say)]);
  final code = await process.exitCode;
  current = null;
  if (cancelled) throw BuildFailure('Остановлено');
  if (code != 0) throw BuildFailure(failure);
}

Future<String> _capture(String exe, List<String> args, {bool shell = false}) async {
  try {
    final r = await Process.run(
      _which(exe),
      args,
      workingDirectory: project.path,
      environment: env,
      runInShell: shell && Platform.isWindows,
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
    );
    return '${r.stdout}';
  } on ProcessException {
    return '';
  }
}

void _step(String title) {
  _say('');
  _say('== $title');
}

void _say(String line) {
  log.add(line);
  if (log.length > 3000) log.removeRange(0, 1000);
  stdout.writeln(line);
}

/// Полный путь программы по PATH сборщика: на Mac у самого процесса PATH пустой (launchd).
String _which(String exe) {
  if (!Platform.isMacOS || exe.contains('/')) return exe;
  for (final dir in (env['PATH'] ?? '').split(':')) {
    if (dir.isNotEmpty && File('$dir/$exe').existsSync()) return '$dir/$exe';
  }
  return exe;
}

bool _writable(String dir) {
  try {
    final probe = File('$dir/.lumen-probe')..writeAsStringSync('');
    probe.deleteSync();
    return true;
  } on FileSystemException {
    return false;
  }
}

/// На Mac сборщик запускает launchd с пустым PATH: берём PATH из оболочки пользователя,
/// где прописаны Flutter, CocoaPods и Homebrew. CocoaPods ещё требует UTF-8 в LANG.
Future<Map<String, String>> _environment() async {
  final result = Map<String, String>.of(Platform.environment);
  if (!Platform.isMacOS) return result;
  final home = result['HOME'] ?? '';
  var path = result['PATH'] ?? '/usr/bin:/bin:/usr/sbin:/sbin';
  try {
    final r = await Process.run('/bin/zsh', [
      '-lic',
      r'printf "@@%s@@" "$PATH"',
    ]).timeout(const Duration(seconds: 20));
    final m = RegExp(r'@@(.*?)@@').firstMatch('${r.stdout}');
    if (m != null && m.group(1)!.isNotEmpty) path = m.group(1)!;
  } catch (_) {
    // Оболочка не ответила: остаются запасные папки ниже.
  }
  final extra = [
    '/opt/homebrew/bin',
    '/usr/local/bin',
    '$home/development/flutter/bin',
    '$home/flutter/bin',
    '$home/src/flutter/bin',
    '/opt/homebrew/share/flutter/bin',
  ].where((p) => !path.split(':').contains(p));
  result['PATH'] = [path, ...extra].join(':');
  result['LANG'] = result['LANG'] ?? 'en_US.UTF-8';
  return result;
}
