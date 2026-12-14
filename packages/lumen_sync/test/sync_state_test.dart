import 'package:lumen_sync/lumen_sync.dart';
import 'package:test/test.dart';

void main() {
  test('изменённое получает новое время, прежнее сохраняет старое, пропавшее — надгробие', () {
    final base = SyncState({
      'a': const SyncRecord(1, 10),
      'b': const SyncRecord('x', 10),
      'c': const SyncRecord(true, 10),
    });
    final local = SyncState.local({'a': 1.0, 'b': 'y', 'd': 5}, base, 50);
    expect(local.records['a']!.changedAt, 10);
    expect(local.records['b']!.changedAt, 50);
    expect(local.records['c']!.deleted, isTrue);
    expect(local.records['d']!.value, 5);
  });

  test('слияние: позднее побеждает, при равенстве — облако, старые надгробия забываются', () {
    final a = SyncState({
      'x': const SyncRecord(1, 20),
      'y': const SyncRecord(1, 5),
      'z': const SyncRecord.deleted(1),
    });
    final b = SyncState({'x': const SyncRecord(2, 10), 'y': const SyncRecord(2, 5)});
    final m = SyncState.merge(a, b, forgetDeletedBefore: 3);
    expect(m.records['x']!.value, 1);
    expect(m.records['y']!.value, 2);
    expect(m.records.containsKey('z'), isFalse);
  });

  test('файл переживает сжатие, испорченный файл — пустое состояние', () {
    final s = SyncState({
      'a': const SyncRecord({'f': .5, 'i': 3}, 7),
      'b': const SyncRecord.deleted(8),
    });
    final back = SyncState.decode(s.encode());
    expect(back.sameAs(s), isTrue);
    expect(SyncState.decode([1, 2, 3]).records, isEmpty);
  });
}
