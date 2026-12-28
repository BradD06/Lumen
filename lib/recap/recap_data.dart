import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart';
import '../library/book_stats.dart';
import '../library/cover_tint.dart';

const monthNames = [
  'январь',
  'февраль',
  'март',
  'апрель',
  'май',
  'июнь',
  'июль',
  'август',
  'сентябрь',
  'октябрь',
  'ноябрь',
  'декабрь',
];

String capital(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// Всё для «Итогов»: дни, книги и цвета их обложек.
class RecapData {
  const RecapData({
    required this.source,
    required this.books,
    required this.colors,
    required this.done,
    required this.undated,
  });

  final RecapSource source;
  final Map<String, Book> books;

  /// Главный цвет обложки книги.
  final Map<String, Color> colors;

  /// Сколько прочитано, 0…1.
  final Map<String, double> done;

  /// Дочитаны, но без даты: в итоги они попадут, когда её укажут.
  final List<Book> undated;

  static Future<RecapData> load(BookStore store, BookLooks? looks) async {
    final (days, times, infos, list, finished, shares) = await (
      store.readingDays(),
      store.allBookDays(),
      store.watchInfos().first,
      store.watchBooks().first,
      store.finishedBooks(),
      store.readShares(),
    ).wait;
    final books = {for (final b in list) b.id: b};
    bool isDone(Book b) => switch (infos[b.id]?.status) {
      ReadStatus.finished => true,
      null => finished.contains(b.id),
      _ => false,
    };
    final dates = {for (final b in list) b.id: ?infos[b.id]?.finished};
    final colors = await Future.wait([
      for (final b in list)
        if (times.containsKey(b.id) || dates.containsKey(b.id))
          () async {
            final look = looks?.of(b.id) ?? BookLook.none;
            final color = await CoverTint.of(b, look, picture: looks?.picture(look.coverPicture));
            return (b.id, color ?? coverPalette(b.id).$1);
          }(),
    ]);
    return RecapData(
      source: RecapSource(
        days: days,
        books: {
          for (final MapEntry(:key, :value) in times.entries)
            if (books.containsKey(key)) key: value,
        },
        finished: dates,
      ),
      books: books,
      colors: {for (final (id, color) in colors) id: color},
      done: {for (final b in list) b.id: isDone(b) ? 1 : (shares[b.id]?.done ?? 0)},
      undated: [
        for (final b in list)
          if (isDone(b) && !dates.containsKey(b.id)) b,
      ],
    );
  }

  static String time(int seconds) => durationLabel(Duration(seconds: seconds));

  /// «24 дня из 31».
  static String daysOf(Recap r) =>
      '${plural(r.activeDays, 'день', 'дня', 'дней')} из ${r.days.length}';

  static String title(Recap r) =>
      r.month == null ? '${r.year}' : '${capital(monthNames[r.month! - 1])} ${r.year}';

  /// Под заголовком: сколько времени и дней (в году — сколько книг).
  static String summary(Recap r) {
    if (r.isEmpty) return 'Дней с книгой пока нет';
    final hours = r.totalSeconds ~/ 3600;
    final time = r.month == null && hours >= 10
        ? plural(hours, 'час', 'часа', 'часов')
        : RecapData.time(r.totalSeconds);
    final books = 'дочитано ${plural(r.finished.length, 'книга', 'книги', 'книг')}';
    if (r.activeDays == 0) return capital(books);
    if (r.month != null) return '$time, ${daysOf(r)}';
    return r.finished.isEmpty ? time : '$time, $books';
  }
}
