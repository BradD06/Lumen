import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:test/test.dart';

void main() {
  test('сохранить, найти, удалить', () async {
    final store = MemoryBookStore();
    final seen = <int>[];
    final sub = store.watchBooks().listen((b) => seen.add(b.length));
    await pumpEventQueue();
    await store.save(const Book(id: '1', title: 'Мёртвые души'));
    expect((await store.book('1'))?.title, 'Мёртвые души');
    await pumpEventQueue();
    await store.delete('1');
    expect(await store.book('1'), isNull);
    await pumpEventQueue();
    expect(seen, [0, 1, 0]);
    await sub.cancel();
  });

  test('сколько прочитано: часть книги считается по знакам глав', () async {
    final store = MemoryBookStore();
    await store.save(
      Book(
        id: 'b',
        title: 'Книга',
        chapters: [
          Chapter.fromParagraphs(id: 'b/0', title: 'I', paragraphs: ['а' * 100]),
          Chapter.fromParagraphs(id: 'b/1', index: 1, title: 'II', paragraphs: ['б' * 300]),
        ],
      ),
    );
    await store.saveProgress('b', 1, .5);
    final share = (await store.readShares())['b']!;
    expect(share.total, 400);
    expect(share.done, closeTo(250 / 400, .01));
  });
}
