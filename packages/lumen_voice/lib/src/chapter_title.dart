import 'package:lumen_core/lumen_core.dart';

import 'speech_text.dart';

/// Название главы для голоса (Брэд, 31.12.2026): диктор читает его перед текстом.
abstract final class ChapterTitle {
  /// Как сказать название: «18» → «Глава 18.», «18. Возвращение» → «Глава 18. Возвращение.»,
  /// «ГЛАВА ПЕРВАЯ» → «Глава первая.». Числа словами («восемнадцатая») делает сервер.
  /// `null` — читать нечего.
  static String? spoken(String title, {String? language}) {
    var text = SpeechText.clean(title).replaceFirst(RegExp(r'[\s.,:;—–-]+$'), '');
    if (!SpeechText.hasWords(text) || text.length > SpeechText.maxPartLength) return null;
    final code = language ?? (_cyrillic.hasMatch(text) ? 'ru' : '');
    if (!_cyrillicLanguages.contains(code) && code.isNotEmpty) {
      // Приложение само назвало безымянную главу по-русски, а книга на другом языке.
      text = text.replaceFirst(RegExp(r'^Глава (?=\d+$)'), '');
      if (_cyrillic.hasMatch(text)) return null;
    }
    text = _calm(text);
    if (_numbered(text) case (final number, final rest)?) {
      final name = switch (code) {
        'zh' || 'ja' => '第$number章',
        'ko' => '제$number장',
        _ => _words[code] == null ? '$number' : '${_words[code]} $number',
      };
      text = rest.isEmpty ? name : '$name. $rest';
    } else {
      // «Глава XVIII» → «Глава 18»: не каждый голос знает римские числа.
      text = text.replaceFirstMapped(
        RegExp(r'^(\p{L}+) ([IVXLC]+)(?![\p{L}\p{N}])', unicode: true),
        (m) {
          final number = _words.values.contains(_capital(m[1]!)) ? _roman(m[2]!) : null;
          return number == null ? m[0]! : '${m[1]} $number';
        },
      );
    }
    return RegExp(r'[.!?…。！？]$').hasMatch(text) ? text : '$text.';
  }

  /// Абзацы главы вместе с названием. Название уже стоит в начале текста — второй раз его не
  /// читаем: абзац остаётся как есть, только голое число («18») становится «Глава 18.».
  /// Нет в тексте — первым идёт кусок без места в главе (`SpeechPart.isTitle`).
  static List<SpeechBlock> withTitle(List<SpeechBlock> blocks, String title, {String? language}) {
    final said = spoken(title, language: language);
    if (said == null || blocks.isEmpty) return blocks;
    final wanted = plainTitle(title);
    var joined = '';
    for (var k = 0; k < blocks.length && k < 3; k++) {
      final text = blocks[k].text;
      if (text.length > 200) break;
      joined = plainTitle('$joined $text');
      if (joined.isEmpty) continue;
      final startsWithNumber = _isNumber(blocks.first.text);
      final same = joined == wanted;
      final tail = wanted.endsWith(' $joined');
      if (!same &&
          !tail &&
          !(startsWithNumber && joined.endsWith(' $wanted')) &&
          !(_chapterNumber.hasMatch(wanted) && joined.startsWith('$wanted '))) {
        continue;
      }
      final before = tail && !startsWithNumber ? _before(title, blocks.first.text) : null;
      final missing = before == null ? null : spoken(before, language: language);
      return [
        if (missing != null) _title(missing),
        for (final (i, b) in blocks.indexed)
          if (i > k)
            b
          else
            SpeechBlock(
              kind: SpeechBlockKind.heading,
              text: b.text,
              raw: b.raw,
              start: b.start,
              spoken: _isNumber(b.text) ? spoken(b.text, language: language) : null,
            ),
      ];
    }
    return [_title(said), ...blocks];
  }

  static SpeechBlock _title(String said) =>
      SpeechBlock(kind: SpeechBlockKind.heading, text: '', start: 0, spoken: said);

  /// Начало названия, которого нет в тексте: «Глава 18. Возвращение» над «Возвращение».
  static String? _before(String title, String first) {
    final at = title.toLowerCase().lastIndexOf(first.trim().toLowerCase());
    return at <= 0 ? null : title.substring(0, at);
  }

  /// Как называется глава на языке книги.
  static const _words = {
    'ru': 'Глава',
    'uk': 'Розділ',
    'en': 'Chapter',
    'de': 'Kapitel',
    'fr': 'Chapitre',
    'es': 'Capítulo',
    'it': 'Capitolo',
    'pt': 'Capítulo',
    'pl': 'Rozdział',
  };
  static const _cyrillicLanguages = {'ru', 'uk', 'be', 'bg', 'sr', 'mk', 'kk'};
  static final _cyrillic = RegExp('[А-Яа-яЁёІіЇїЄє]');
  static final _chapterNumber = RegExp(r'^\p{L}+ [\divxlc]+$', unicode: true);

  /// «18», «18. Возвращение», «XVIII» → номер и остальное. «12 стульев» и «1984» — не номер.
  static (int, String)? _numbered(String text) {
    final m = RegExp(r'^(?:№\s*)?(\d{1,3}|[IVXLC]+)(?:\s*[.:)]\s*(\D.*)|\s+[—–-]\s+(\D.*))?$')
        .firstMatch(text);
    if (m == null) return null;
    final number = int.tryParse(m[1]!) ?? _roman(m[1]!);
    return number == null || number == 0 ? null : (number, m[2] ?? m[3] ?? '');
  }

  static bool _isNumber(String text) {
    final value = SpeechText.clean(text).replaceAll(RegExp(r'^[\s.—–-]+|[\s.—–-]+$'), '');
    return _numbered(value)?.$2 == '';
  }

  static int? _roman(String text) {
    if (!RegExp(r'^(?=.)C{0,3}(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$').hasMatch(text)) return null;
    const values = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100};
    var total = 0;
    for (var i = 0; i < text.length; i++) {
      final value = values[text[i]]!;
      total += i + 1 < text.length && values[text[i + 1]]! > value ? -value : value;
    }
    return total;
  }

  /// Название из одних заглавных голос мог бы прочесть по буквам. Римские числа и
  /// сокращения без гласных («СССР») остаются.
  static String _calm(String text) {
    if (text != text.toUpperCase() || text == text.toLowerCase()) return text;
    var first = true;
    return text.replaceAllMapped(RegExp(r'\p{L}+', unicode: true), (m) {
      final word = m[0]!;
      final start = first;
      first = false;
      if (_roman(word) != null || !_vowel.hasMatch(word)) return word;
      return start ? _capital(word) : word.toLowerCase();
    });
  }

  static final _vowel = RegExp('[АЕЁИОУЫЭЮЯІЇЄAEIOUYÀ-ÖØ-Ý]');
  static String _capital(String word) => word[0].toUpperCase() + word.substring(1).toLowerCase();
}
