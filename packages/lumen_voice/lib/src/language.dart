/// Языки, которые читает голос сервера. Остальные книги читает системный голос.
abstract final class VoiceLanguages {
  /// Их читает Qwen3-TTS, то есть любой сервер. Что он умеет сверх того (украинский,
  /// польский), сервер говорит сам: `VoiceServer.languages`.
  static const supported = {'ru', 'en', 'de', 'fr', 'es', 'it', 'pt', 'zh', 'ja', 'ko'};

  /// Их сервер читает, если на нём стоит отдельный голос. Пока сервер сам не ответил, что
  /// умеет, книгу на таком языке ждёт он, а не системный голос.
  static const possible = {'uk', 'pl'};

  /// Язык книги по силам голосу сервера; неизвестный язык считается русским.
  static bool supports(String? language, [Set<String> known = supported]) {
    if (language == null || language.length < 2) return true;
    return known.contains(language.substring(0, 2).toLowerCase());
  }

  /// Код для запроса к серверу: две буквы или `null`.
  static String? code(String? language) {
    if (language == null || language.length < 2) return null;
    final code = language.substring(0, 2).toLowerCase();
    return RegExp(r'^[a-z]{2}$').hasMatch(code) ? code : null;
  }
}
