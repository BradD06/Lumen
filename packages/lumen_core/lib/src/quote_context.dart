import 'book.dart';

/// Текст вокруг цитаты: на картинке «Страница» она выделена посреди своего места в книге.
final class QuoteContext {
  const QuoteContext({this.before = '', this.after = const []});

  static const none = QuoteContext();

  /// Начало того же абзаца до цитаты; длинное — с начала ближайшего предложения.
  final String before;

  /// Что идёт дальше: первым — конец того же абзаца (может быть пустым), потом следующие абзацы.
  final List<String> after;

  /// Сколько знаков брать до цитаты и после неё.
  static const _maxBefore = 190;
  static const _maxAfter = 900;

  /// Место цитаты [quote] в главе; цитату переписали или она своя — [none].
  factory QuoteContext.find(Chapter? chapter, String quote) {
    final text = quote.trim();
    if (chapter == null || text.isEmpty) return none;
    for (final (i, range) in chapter.paragraphs.indexed) {
      final paragraph = chapter.text.substring(range.start, range.end);
      final at = paragraph.indexOf(text);
      if (at < 0) continue;
      final after = [paragraph.substring(at + text.length).trimRight()];
      var length = after.first.length;
      for (final next in chapter.paragraphs.skip(i + 1)) {
        if (length >= _maxAfter) break;
        after.add(chapter.text.substring(next.start, next.end));
        length += next.length;
      }
      return QuoteContext(before: _tail(paragraph.substring(0, at)), after: after);
    }
    return none;
  }

  static final _sentence = RegExp(r'[.!?…]["»”)]*\s+');

  static String _tail(String before) {
    if (before.length <= _maxBefore) return before;
    final from = before.length - _maxBefore;
    // Последнее предложение целиком, если влезает; иначе с целого слова.
    for (final end in _sentence.allMatches(before)) {
      if (end.end >= from && end.end < before.length) return before.substring(end.end);
    }
    final space = before.indexOf(' ', from);
    return space < 0 ? '' : '…${before.substring(space + 1)}';
  }
}
