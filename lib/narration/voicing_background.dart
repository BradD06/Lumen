import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:workmanager/workmanager.dart';

import 'book_voicing.dart';
import 'narration_scope.dart' show supportFolder, voicingFileName;
import 'ready_notice.dart';
import 'secure_secret_store.dart';

/// Главы, озвученные заранее, скачиваются и тогда, когда Lumen закрыт (Брэд, 28.12.2026).
/// iPhone и Android время от времени сами будят приложение на короткое время: оно забирает
/// у сервера готовое и, если это всё, присылает уведомление. Когда именно будить, решает
/// система; iPhone не будит приложение, которое смахнули из списка открытых.
///
/// Главы с других устройств (`CloudVoice`) в фоне докачивает только живое, свёрнутое приложение:
/// без него вход в Google недоступен.
///
/// Заказ живёт на своём сервере. На общем сервере Lumen заказов нет, фразы там просит только
/// открытое приложение.
abstract final class VoicingBackground {
  /// Те же имена — в `ios/Runner/Info.plist` и `AppDelegate.swift`.
  static const _often = 'io.github.bradd06.lumen.books';
  static const _long = 'io.github.bradd06.lumen.books.long';

  /// По этому имени фоновая работа находит живое приложение.
  static const _port = 'lumen.voicing';

  static bool get _supported => Platform.isIOS || Platform.isAndroid;

  static ReceivePort? _receive;
  static var _on = false;

  /// Приложение открыто: фоновая работа не качает рядом то же самое, а просит его.
  static void attach(Future<void> Function() check) {
    if (!_supported || _receive != null) return;
    final receive = _receive = ReceivePort();
    IsolateNameServer.removePortNameMapping(_port);
    IsolateNameServer.registerPortWithName(receive.sendPort, _port);
    receive.listen((message) async {
      if (message is! SendPort) return;
      message.send(true);
      await check();
      message.send(false);
    });
  }

  static void detach() {
    if (_receive == null) return;
    IsolateNameServer.removePortNameMapping(_port);
    _receive?.close();
    _receive = null;
  }

  /// Есть что докачивать — попросить систему будить приложение; больше нечего — не будить.
  static void schedule(bool active) {
    if (!_supported || active == _on) return;
    _on = active;
    unawaited(_schedule(active));
  }

  static Future<void> _schedule(bool active) async {
    try {
      final work = Workmanager();
      await work.initialize(voicingInBackground);
      if (!active) {
        await work.cancelByUniqueName(_often);
        if (Platform.isIOS) await work.cancelByUniqueName(_long);
        return;
      }
      final network = Constraints(networkType: NetworkType.connected);
      await work.registerPeriodicTask(
        _often,
        _often,
        frequency: const Duration(minutes: 15),
        initialDelay: const Duration(minutes: 15),
        constraints: network,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
      // У iPhone короткая побудка — полминуты; длинную он даёт обычно ночью, на зарядке.
      if (Platform.isIOS) await _askLong(work);
    } catch (error) {
      debugPrint('Загрузка в фоне: $error');
    }
  }

  static Future<void> _askLong(Workmanager work) => work.registerProcessingTask(
    _long,
    _long,
    initialDelay: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
  );

  /// Одна побудка.
  static Future<void> run(String task) async {
    final time = task == _long || Platform.isAndroid
        ? const Duration(minutes: 5)
        : const Duration(seconds: 24);
    final until = DateTime.now().add(time);
    if (await _askApp(time)) return;
    final file = File('${(await supportFolder()).path}/$voicingFileName');
    final phrases = Directory('${(await supportFolder()).path}/phrases');
    final going = await collectOrders(
      file: VoicingFile(file),
      cache: PhraseCache(phrases),
      saved: VoiceServerSettings(SecureSecretStore()).saved,
      go: () => DateTime.now().isBefore(until),
    );
    // Больше нечего забирать — не будить; новую просьбу запишет приложение.
    if (!going) return Workmanager().cancelByUniqueName(_often);
    if (Platform.isIOS && task == _long) await _askLong(Workmanager());
  }

  /// `true` — приложение живо и сделало всё само.
  static Future<bool> _askApp(Duration time) async {
    final app = IsolateNameServer.lookupPortByName(_port);
    if (app == null) return false;
    final answers = ReceivePort();
    final alive = Completer<bool>();
    final done = Completer<void>();
    answers.listen((message) {
      if (message == true && !alive.isCompleted) alive.complete(true);
      if (message == false && !done.isCompleted) done.complete();
    });
    try {
      app.send(answers.sendPort);
      final heard = await alive.future.timeout(const Duration(seconds: 3), onTimeout: () => false);
      if (heard) await done.future.timeout(time, onTimeout: () {});
      return heard;
    } finally {
      answers.close();
    }
  }
}

/// Забрать готовое по всем заказам без открытого приложения: ни текста книг, ни экранов здесь
/// нет. Возвращает, осталось ли что забирать.
Future<bool> collectOrders({
  required VoicingFile file,
  required PhraseCache cache,
  required Future<List<SavedServer>> Function() saved,
  required bool Function() go,
  VoiceServer Function(ServerLink link) makeServer = VoiceServer.new,
  Future<void> Function(VoicingJob job) onReady = ReadyNotice.bookVoiced,
}) async {
  final jobs = await file.read();
  cache.pinned = {for (final j in jobs) j.bookId};
  final waiting = jobs.where((j) => j.going && j.order != null).toList();
  if (waiting.isEmpty) return false;
  final servers = await saved();
  for (final job in waiting) {
    if (!go()) break;
    final link = servers.map((s) => s.link).where((l) => hostOf(l) == job.host).firstOrNull;
    if (link == null) continue;
    final server = makeServer(link);
    try {
      final order = await OrderCollector(
        server: server,
        cache: cache,
      ).collect(job.order!, book: job.bookId, go: go);
      if (order == null || order.state != OrderState.delivered) continue;
      job
        ..bad.addAll(order.bad)
        ..order = null
        ..voiced = job.total
        ..state = VoicingState.done;
      await file.write(jobs);
      await onReady(job);
    } on VoiceError {
      continue; // нет сети или сервер молчит: в следующий раз
    } on FileSystemException {
      break; // кончилось место: приложение скажет об этом, когда его откроют
    } finally {
      server.close();
    }
  }
  return jobs.any((j) => j.going && j.order != null);
}

/// Сюда система приходит в фоне.
@pragma('vm:entry-point')
void voicingInBackground() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      await VoicingBackground.run(task);
    } catch (error) {
      debugPrint('Загрузка в фоне: $error');
    }
    return true;
  });
}
