/// Язык текста по буквам и частым словам: «ru», «en», «uk»… `null` — не понять.
///
/// Язык книги решает, какой голос её читает, поэтому он берётся из самого текста: в файлах он
/// часто указан неверно (у польской книги стоит «en»). [book] — язык всей книги: им считается
/// кусок, по которому самому не понять (глава из одной строки, список имён).
String? detectLanguage(String text, {String? book}) {
  final found = _detect(text, book);
  if (found == null) return book;
  if (found.sure || book == null || _script(book) != _script(found.language)) {
    return found.language;
  }
  return book;
}

/// Письмо языка: по нему видно, может ли текст быть на языке книги.
String _script(String language) => switch (language) {
  'ru' || 'uk' || 'be' || 'sr' || 'bg' || 'mk' || 'kk' => 'cyrillic',
  'zh' || 'ja' => 'cjk',
  'ko' || 'el' || 'ar' || 'he' => language,
  _ => 'latin',
};

({String language, bool sure})? _detect(String text, String? book) {
  var cyrillic = 0, latin = 0, han = 0, kana = 0, hangul = 0, greek = 0, arabic = 0, hebrew = 0;
  for (final rune in text.runes) {
    if (rune >= 0x0400 && rune <= 0x04FF) {
      cyrillic++;
    } else if ((rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0xC0 && rune <= 0x24F)) {
      latin++;
    } else if (rune >= 0x3040 && rune <= 0x30FF) {
      kana++;
    } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
      han++;
    } else if (rune >= 0xAC00 && rune <= 0xD7AF) {
      hangul++;
    } else if (rune >= 0x0370 && rune <= 0x03FF) {
      greek++;
    } else if (rune >= 0x0600 && rune <= 0x06FF) {
      arabic++;
    } else if (rune >= 0x0590 && rune <= 0x05FF) {
      hebrew++;
    }
  }
  final counts = {
    'cyrillic': cyrillic,
    'latin': latin,
    'cjk': han + kana,
    'ko': hangul,
    'el': greek,
    'ar': arabic,
    'he': hebrew,
  };
  final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
  if (top.value == 0) return null;
  switch (top.key) {
    case 'cyrillic':
      // Реплика «— Так.» бывает и русской, и украинской.
      return (language: _cyrillic(text.toLowerCase()), sure: cyrillic >= 60);
    case 'latin':
      return _latin(text.toLowerCase(), book);
    case 'cjk':
      // Японский заголовок бывает из одних иероглифов.
      return (language: kana > 0 ? 'ja' : 'zh', sure: kana > 0 || han >= 30);
    default:
      return (language: top.key, sure: true);
  }
}

/// Русский, украинский, белорусский или сербский — по своим буквам.
String _cyrillic(String text) {
  int count(String letters) => text.runes.where((r) => letters.runes.contains(r)).length;
  final total = text.runes.where((r) => r >= 0x0400 && r <= 0x04FF).length;
  final share = total == 0 ? 0.0 : 1.0 / total;
  if (count('ўі') * share > 0.01 && count('ў') > 0) return 'be';
  if (count('їєґі') * share > 0.01) return 'uk';
  if (count('ђћљњџј') * share > 0.005) return 'sr';
  return 'ru';
}

/// Латиница: частые короткие слова каждого языка и буквы, которые есть только у него.
({String language, bool sure}) _latin(String text, String? book) {
  final words = text.split(RegExp(r'[^\p{L}]+', unicode: true)).where((w) => w.isNotEmpty);
  final scores = {for (final language in _stopwords.keys) language: 0};
  for (final word in words) {
    for (final entry in _stopwords.entries) {
      if (entry.value.contains(word)) scores[entry.key] = scores[entry.key]! + 1;
    }
    for (final entry in _ownLetters.entries) {
      if (word.split('').any(entry.value.contains)) scores[entry.key] = scores[entry.key]! + 2;
    }
  }
  final order = scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final best = order.first;
  // Слов не нашлось — скорее всего английский (названия, имена).
  if (best.value == 0) return (language: 'en', sure: false);
  final clear = best.value >= 5 && best.value * 2 >= order[1].value * 3;
  // Родственные языки близко, но язык из файла к тексту точно не подходит.
  final notBook = best.value >= 5 && best.value >= (scores[book] ?? 0) * 3;
  return (language: best.key, sure: clear || notBook);
}

/// Буквы, которых нет в остальных языках списка: одна такая почти называет язык.
const _ownLetters = {
  'de': 'ß',
  'es': 'ñ',
  'pt': 'ãõ',
  'pl': 'ąęłńśźż',
  'cs': 'ěřů',
  'ro': 'șțăşţ',
  'sv': 'å',
  'tr': 'ğı',
  'hu': 'őű',
  'fr': 'œêèû',
};

const _stopwords = {
  'en': {
    'the',
    'and',
    'of',
    'to',
    'is',
    'was',
    'in',
    'that',
    'it',
    'he',
    'she',
    'with',
    'for',
    'you',
    'his',
    'her',
    'had',
    'but',
    'they',
    'not',
    'on',
    'at',
  },
  'de': {
    'der',
    'die',
    'und',
    'das',
    'ist',
    'nicht',
    'ich',
    'sie',
    'mit',
    'ein',
    'eine',
    'zu',
    'den',
    'er',
    'war',
    'auf',
    'dem',
    'sich',
    'es',
    'im',
    'von',
  },
  'fr': {
    'le',
    'la',
    'les',
    'et',
    'est',
    'un',
    'une',
    'des',
    'du',
    'que',
    'pas',
    'il',
    'elle',
    'je',
    'dans',
    'qui',
    'ne',
    'au',
    'sur',
    'se',
    'était',
    'avec',
    'ce',
  },
  'es': {
    'el',
    'los',
    'las',
    'y',
    'es',
    'que',
    'una',
    'por',
    'con',
    'del',
    'para',
    'pero',
    'no',
    'la',
    'en',
    'un',
    'se',
    'su',
    'lo',
    'había',
    'como',
    'más',
    'de',
  },
  'it': {
    'il',
    'gli',
    'che',
    'di',
    'una',
    'non',
    'per',
    'con',
    'sono',
    'della',
    'anche',
    'era',
    'si',
    'la',
    'un',
    'del',
    'al',
    'nel',
    'ma',
    'come',
    'più',
    'è',
    'e',
  },
  'pt': {
    'o',
    'os',
    'as',
    'e',
    'que',
    'uma',
    'não',
    'com',
    'para',
    'do',
    'da',
    'por',
    'mas',
    'um',
    'se',
    'em',
    'ao',
    'na',
    'no',
    'ele',
    'ela',
    'era',
    'seu',
    'de',
  },
  'pl': {
    'i',
    'w',
    'nie',
    'się',
    'na',
    'jest',
    'że',
    'to',
    'z',
    'jak',
    'ale',
    'jego',
    'był',
    'była',
    'do',
    'po',
    'o',
    'co',
    'tak',
    'już',
    'przez',
    'za',
    'tym',
  },
  'cs': {
    'a',
    'se',
    'na',
    'je',
    'že',
    'to',
    'v',
    'byl',
    'ale',
    'jako',
    'jeho',
    's',
    'by',
    'do',
    'když',
    'jsem',
    'už',
    'který',
    'po',
    'za',
    'tak',
    'co',
  },
  'nl': {
    'de',
    'het',
    'een',
    'en',
    'van',
    'niet',
    'ik',
    'dat',
    'is',
    'zijn',
    'met',
    'op',
    'hij',
    'was',
    'te',
    'haar',
    'voor',
    'aan',
    'maar',
    'ook',
  },
  'ro': {
    'și',
    'de',
    'la',
    'nu',
    'în',
    'un',
    'o',
    'să',
    'cu',
    'pe',
    'din',
    'este',
    'era',
    'ce',
    'mai',
    'că',
    'care',
    'lui',
    'se',
    'fost',
    'dar',
  },
  'sv': {
    'och',
    'att',
    'det',
    'som',
    'en',
    'på',
    'är',
    'inte',
    'han',
    'hon',
    'med',
    'för',
    'den',
    'ett',
    'av',
    'var',
    'till',
    'jag',
    'men',
    'om',
  },
  'tr': {
    'bir',
    've',
    'bu',
    'da',
    'de',
    'ne',
    'için',
    'ama',
    'çok',
    'gibi',
    'daha',
    'o',
    'ben',
    'sen',
    'mi',
    'var',
    'yok',
    'kadar',
    'sonra',
    'değil',
  },
  'hu': {
    'a',
    'az',
    'és',
    'hogy',
    'nem',
    'is',
    'egy',
    'volt',
    'de',
    'ez',
    'azt',
    'csak',
    'már',
    'meg',
    'mint',
    'ha',
    'el',
    'még',
    'ki',
    'van',
  },
};
