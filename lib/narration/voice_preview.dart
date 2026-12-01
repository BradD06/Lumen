import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:path_provider/path_provider.dart';

import 'narration_controller.dart';

/// «Послушать» голос во вкладке «Голоса»: одна фраза этим голосом с сервера.
/// Сервер кладёт фразу в свой кеш, так что второй раз она приходит сразу.
final class VoicePreview extends ChangeNotifier {
  VoicePreview(this.narration);

  final NarrationController narration;

  static const sample =
      'Добрый вечер. Сегодня я прочитаю вам историю о маленьком городе у моря, '
      'где каждое утро начиналось с запаха свежего хлеба.';

  /// Какой голос звучит сейчас.
  String? playing;

  /// Какой голос ещё готовится на сервере.
  String? loading;

  /// Почему не прозвучал последний голос.
  VoiceError? error;

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _states;
  var _turn = 0;

  bool busyWith(String id) => playing == id || loading == id;

  Future<void> toggle(VoiceInfo voice) async {
    if (busyWith(voice.id)) return stop();
    final server = narration.voiceServer;
    if (server == null) return;
    await stop();
    final turn = ++_turn;
    // Книга не звучит поверх образца.
    if (narration.state.playing) narration.pause();
    loading = voice.id;
    error = null;
    notifyListeners();
    try {
      final sound = await server.speak(sample, voice: voice.id, language: 'ru');
      if (turn != _turn) return;
      final wav = sound.length > 4 && String.fromCharCodes(sound.sublist(0, 4)) == 'RIFF';
      final folder = await getTemporaryDirectory();
      final file = File(
        '${folder.path}${Platform.pathSeparator}voice_preview.${wav ? 'wav' : 'mp3'}',
      );
      await file.writeAsBytes(sound, flush: true);
      if (turn != _turn) return;
      final player = _player ??= AudioPlayer();
      await player.setFilePath(file.path);
      loading = null;
      playing = voice.id;
      notifyListeners();
      _states = player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && turn == _turn) {
          playing = null;
          notifyListeners();
        }
      });
      unawaited(player.play());
    } catch (e) {
      if (turn != _turn) return;
      loading = null;
      playing = null;
      error = e is VoiceError ? e : VoiceError(VoiceErrorKind.noSound, detail: '$e');
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _turn++;
    await _states?.cancel();
    _states = null;
    if (playing == null && loading == null) return;
    playing = null;
    loading = null;
    notifyListeners();
    await _player?.stop();
  }

  @override
  void dispose() {
    _turn++;
    _states?.cancel();
    _player?.dispose();
    super.dispose();
  }
}
