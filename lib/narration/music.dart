/// Спокойная музыка под голосом диктора и при чтении глазами. Первые две дорожки рисует
/// `tool/make_music.py`, остальные — записи CC0, их готовит `tool/prepare_music.py`;
/// авторы и лицензии — `assets/music/LICENSES.txt`.
enum MusicTrack {
  evening('evening', 'Тихий вечер'),
  rain('rain', 'Дождь за окном'),
  aria('aria', 'Ария Баха'),
  harp('harp', 'Арфа'),
  guitar('guitar', 'Две гитары'),
  kalimba('kalimba', 'Калимба'),
  sun('sun', 'Тёплое солнце'),
  lofi('lofi', 'Лоу-фай');

  const MusicTrack(this.id, this.title);

  final String id;
  final String title;

  String get asset => 'assets/music/$id.mp3';

  static MusicTrack byId(String? id) => values.firstWhere((t) => t.id == id, orElse: () => evening);
}
