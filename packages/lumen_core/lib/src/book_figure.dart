/// Фигурки за прочитанные книги (Брэд, 02.01.2027): рисует и раздаёт их Брэд, и только за книги,
/// которые выбрал сам. Сервер присылает весь список, а свою книгу в нём узнаёт приложение.
library;

import 'dart:convert';

/// Фигурка, которую дают за книгу.
final class BookFigure {
  const BookFigure({
    required this.id,
    required this.name,
    required this.titles,
    required this.hash,
    this.author = '',
    this.aspect = 1,
  });

  final String id;
  final String name;

  /// Названия книги: одна и та же выходит под разными и на разных языках.
  final List<String> titles;

  /// Автор; пусто — любой.
  final String author;

  /// Меняется вместе с картинкой.
  final String hash;

  /// Ширина картинки к высоте.
  final double aspect;

  /// Список с сервера; непонятные записи пропускаются.
  static List<BookFigure> parseList(String? text) {
    final Object? json;
    try {
      json = jsonDecode(text ?? '');
    } on FormatException {
      return const [];
    }
    final list = json is Map ? json['figures'] : null;
    return [
      if (list is List)
        for (final item in list) ?_parse(item),
    ];
  }

  static final _safe = RegExp(r'^[\w-]{1,64}$');

  static BookFigure? _parse(Object? json) {
    if (json
        case {
          'id': final String id,
          'name': final String name,
          'titles': final List<Object?> titles,
          'hash': final String hash,
        }
        when _safe.hasMatch(id) && _safe.hasMatch(hash)) {
      final (width, height) = (json['width'], json['height']);
      return BookFigure(
        id: id,
        name: name,
        titles: titles.whereType<String>().toList(),
        author: json['author'] is String ? json['author']! as String : '',
        hash: hash,
        aspect: width is num && height is num && width > 0 && height > 0 ? width / height : 1,
      );
    }
    return null;
  }

  /// Фигурка полагается за книгу [title] автора [author] (`null` — в файле его нет).
  bool isFor(String title, String? author) {
    final written = _written(title);
    return titles.any((t) {
          final wanted = _words(t).join(' ');
          return wanted.isNotEmpty && written.contains(wanted);
        }) &&
        _sameAuthor(author ?? '');
  }

  /// Как название могло быть записано в файле: целиком, без пометок в скобках («Дюна (сборник)»)
  /// и без автора впереди («Фрэнк Герберт — Дюна»).
  Set<String> _written(String title) {
    final bare = title.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
    final names = _words(author).toSet();
    final parts = bare.split(RegExp(r'\s[-–—]\s|_-_'));
    return {
      _words(title).join(' '),
      _words(bare).join(' '),
      if (parts.length > 1 && _words(parts.first).any((w) => w.length > 2 && names.contains(w)))
        _words(parts.skip(1).join(' ')).join(' '),
    };
  }

  /// Автора пишут по-разному: «Лев Толстой», «Толстой Л. Н.». Общим должно быть целое слово
  /// (фамилия), а остальное — не спорить: «Алексей Толстой» — другой человек.
  bool _sameAuthor(String other) {
    final mine = _words(author);
    final theirs = _words(other);
    if (mine.isEmpty || theirs.isEmpty) return true;
    // Книга на другом языке: имена буквами не сравнить, хватит названия.
    if (_cyrillic.hasMatch(mine.join()) != _cyrillic.hasMatch(theirs.join())) return true;
    final shared = mine.where((w) => w.length > 2 && theirs.contains(w)).toSet();
    if (shared.isEmpty) return false;
    final restMine = mine.where((w) => !shared.contains(w));
    final restTheirs = theirs.where((w) => !shared.contains(w));
    if (restMine.isEmpty || restTheirs.isEmpty) return true;
    bool agree(String a, String b) => a == b || a[0] == b[0] && (a.length == 1 || b.length == 1);
    // Полные имена совпали бы словом целиком, поэтому здесь сходятся только инициалы.
    return shared.length > 1 || restMine.any((a) => restTheirs.any((b) => agree(a, b)));
  }

  static final _cyrillic = RegExp('[а-я]');
  static final _notWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  static List<String> _words(String text) => [
    for (final w in text.toLowerCase().replaceAll('ё', 'е').split(_notWord))
      if (w.isNotEmpty) w,
  ];
}
