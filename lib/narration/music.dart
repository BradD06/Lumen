import 'package:lumen_voice/lumen_voice.dart' show Mood;

/// Музыка под голосом диктора и при чтении глазами. Первые две дорожки рисует
/// `tool/make_music.py`, остальные — записи CC0, их готовит `tool/prepare_music.py`;
/// авторы и лицензии — `assets/music/LICENSES.txt`.
enum MusicTrack {
  // Эти восемь выбирают рукой; они же играют в спокойных сценах, кроме дождя и лоу-фая.
  evening('evening', 'Тихий вечер', Mood.calm),
  rain('rain', 'Дождь за окном'),
  aria('aria', 'Ария Баха', Mood.calm),
  harp('harp', 'Арфа', Mood.calm),
  guitar('guitar', 'Две гитары', Mood.calm),
  kalimba('kalimba', 'Калимба', Mood.calm),
  sun('sun', 'Тёплое солнце', Mood.calm),
  lofi('lofi', 'Лоу-фай'),
  // Эти звучат только в «По сценам».
  greenhouse('greenhouse', 'Ночь в оранжерее', Mood.tense),
  tactics('tactics', 'Крадучись', Mood.tense),
  desert('desert', 'Пустынный ветер', Mood.tense),
  bleu('bleu', 'Синева', Mood.tense),
  lights('lights', 'Огни во тьме', Mood.scary),
  rustle('rustle', 'Шорохи', Mood.scary),
  eyes('eyes', 'Большие глаза', Mood.scary),
  patience('patience', 'Терпение', Mood.sad),
  piano('piano', 'Старое пианино', Mood.sad),
  vigil('vigil', 'Ночная стража', Mood.sad),
  ukulele('ukulele', 'Укулеле', Mood.joy),
  breeze('breeze', 'Лёгкий день', Mood.joy),
  flight('flight', 'Первый полёт', Mood.joy),
  confession('confession', 'Признание', Mood.tender),
  pond('pond', 'Пруд', Mood.tender),
  together('together', 'Вдвоём', Mood.tender),
  evil('evil', 'Зло идёт', Mood.battle),
  honor('honor', 'Честь', Mood.battle),
  lines('lines', 'В тылу врага', Mood.battle),
  sunken('sunken', 'Затонувший город', Mood.mystery),
  forest('forest', 'Ночной лес', Mood.mystery),
  snow('snow', 'Лёд и снег', Mood.mystery),
  wonder('wonder', 'Бесконечное чудо', Mood.mystery);

  const MusicTrack(this.id, this.title, [this.mood]);

  final String id;
  final String title;

  /// В сценах с каким настроением звучит; `null` — ни в каких.
  final Mood? mood;

  String get asset => 'assets/music/$id.mp3';

  /// Что можно выбрать рукой.
  static final picks = values.sublist(0, lofi.index + 1);

  static MusicTrack byId(String? id) => picks.firstWhere((t) => t.id == id, orElse: () => evening);

  /// Мелодия для сцены. [turn] — которая это сцена с таким настроением: мелодии чередуются,
  /// а у разных книг начинаются с разных. В той же книге на том же месте всегда та же мелодия.
  static MusicTrack forScene(Mood mood, {required String book, int turn = 0}) {
    final fit = [
      for (final t in values)
        if (t.mood == mood) t,
    ];
    final start = book.codeUnits.fold(0, (sum, unit) => (sum * 31 + unit) % 9973);
    return fit[(start + turn) % fit.length];
  }
}
