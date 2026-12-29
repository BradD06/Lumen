/// Номер издания книги (ISBN) с верной контрольной цифрой.
///
/// Принимает любую запись: с дефисами, пробелами, словом «ISBN», 10 или 13 цифр.
/// Внутри — 13 цифр: так же номер записан в штрихкоде.
final class Isbn {
  const Isbn._(this.digits);

  /// 13 цифр без дефисов.
  final String digits;

  /// `null` — это не ISBN или в нём опечатка.
  static Isbn? tryParse(String text) {
    // Дефис бывает обычный, неразрывный, короткое и длинное тире, минус.
    var s = text.toUpperCase().replaceAll(RegExp(r'[\s\-\u2010-\u2015\u2212]'), '');
    // Русская «Х» вместо латинской X в конце десятизначного номера.
    s = s.replaceAll('Х', 'X').replaceFirst(RegExp(r'^ISBN(?:1[03](?=:))?:?'), '');
    if (RegExp(r'^97[89]\d{10}$').hasMatch(s)) {
      return s[12] == _check13(s.substring(0, 12)) ? Isbn._(s) : null;
    }
    if (RegExp(r'^\d{9}[\dX]$').hasMatch(s)) {
      if (s[9] != _check10(s.substring(0, 9))) return null;
      final body = '978${s.substring(0, 9)}';
      return Isbn._('$body${_check13(body)}');
    }
    return null;
  }

  /// Старая запись из 10 знаков; у номеров на 979 её нет.
  String? get short {
    if (!digits.startsWith('978')) return null;
    final body = digits.substring(3, 12);
    return '$body${_check10(body)}';
  }

  /// Издано в странах, где книги в основном на русском (группа 5).
  bool get russian => digits.startsWith('9785');

  static String _check13(String body) {
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(body[i]) * (i.isEven ? 1 : 3);
    }
    return '${(10 - sum % 10) % 10}';
  }

  static String _check10(String body) {
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      sum += int.parse(body[i]) * (10 - i);
    }
    final check = (11 - sum % 11) % 11;
    return check == 10 ? 'X' : '$check';
  }

  @override
  bool operator ==(Object other) => other is Isbn && other.digits == digits;

  @override
  int get hashCode => digits.hashCode;

  @override
  String toString() => digits;
}
