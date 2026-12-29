import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  test('ISBN: любая запись одного номера — одни и те же 13 цифр', () {
    for (final text in [
      '9785171183660',
      '978-5-17-118366-0',
      ' 978–5–17–118366–0 ',
      'ISBN 978-5-17-118366-0',
      'ISBN-13: 978-5-17-118366-0',
      'ISBN-10: 5-17-118366-X',
      '5-17-118366-X',
      '517118366х',
    ]) {
      expect(Isbn.tryParse(text)?.digits, '9785171183660', reason: text);
    }
  });

  test('ISBN: опечатка, чужой штрихкод и пустое поле не проходят', () {
    for (final text in [
      '',
      '978-5-…',
      '9785171183661',
      '5-17-118366-1',
      '4600051000057',
      '12345',
      '97851711836600',
    ]) {
      expect(Isbn.tryParse(text), isNull, reason: text);
    }
  });

  test('ISBN: старая запись есть только у номеров на 978', () {
    expect(Isbn.tryParse('9785171183660')!.short, '517118366X');
    expect(Isbn.tryParse('9785170878888')!.short, '5170878885');
    expect(Isbn.tryParse('9791032305690')!.short, isNull);
    expect(Isbn.tryParse('9785170878888')!.russian, isTrue);
    expect(Isbn.tryParse('9780547928227')!.russian, isFalse);
  });
}
