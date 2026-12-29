import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';

import 'book_package.dart';
import 'sync_remote.dart';
import 'sync_state.dart';

/// Настройки, которые ходят между устройствами (скорость, голос, музыка, вид текста…).
/// Какие именно — решает приложение.
abstract interface class SyncSettings {
  /// Имя → значение (строка, число или да/нет).
  Map<String, Object> read();

  /// Записать пришедшие с другого устройства значения.
  void write(Map<String, Object> changes);
}

/// Что сделала синхронизация.
final class SyncReport {
  const SyncReport({
    this.booksDownloaded = 0,
    this.booksUploaded = 0,
    this.changesApplied = 0,
    this.uploaded = false,
    this.deletedBooks = const {},
  });

  final int booksDownloaded;
  final int booksUploaded;

  /// Сколько изменений с других устройств пришло сюда.
  final int changesApplied;

  /// Отправили ли свои изменения в облако.
  final bool uploaded;

  /// Книги, которые удалили на каком-нибудь устройстве.
  final Set<String> deletedBooks;

  @override
  String toString() =>
      'SyncReport(down $booksDownloaded, up $booksUploaded, applied $changesApplied, '
      'uploaded $uploaded)';
}

/// Синхронизация библиотеки с облаком: книги (сами файлы тоже), место чтения
/// и прослушивания, полки с украшениями, минуты чтения по дням и настройки.
///
/// Как сливается: у каждой записи время изменения, побеждает более позднее
/// (`SyncState.merge`). Что изменилось на этом устройстве, видно по сравнению
/// с состоянием после прошлой синхронизации ([baseFile]). Минуты чтения у каждого
/// устройства свои, на экране — сумма, поэтому два устройства в один день не теряют минут.
final class LibrarySync {
  LibrarySync({
    required this.store,
    required this.remote,
    required this.settings,
    required this.deviceId,
    required this.baseFile,
    this.pictureSettings = const {},
    int Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch);

  final BookStore store;
  final SyncRemote remote;
  final SyncSettings settings;

  /// Своё имя этого устройства в облаке (для минут чтения).
  final String deviceId;

  /// Состояние после прошлой синхронизации; у каждого аккаунта свой файл.
  final File baseFile;

  /// Настройки, в которых лежит имя картинки (аватарка): картинка ходит вместе с ними.
  final Set<String> pictureSettings;
  final int Function() _clock;

  static const stateFile = 'state.gz';

  /// Удалённое забывается через полгода: устройство, которое молчало дольше,
  /// может вернуть удалённую книгу.
  static const forgetDeleted = Duration(days: 180);

  Future<SyncReport> run() async {
    final base = SyncState.decode(await baseFile.exists() ? await baseFile.readAsBytes() : null);
    final firstTime = base.records.isEmpty;
    final current = await _collect(base);
    // Первый раз облако главнее: новое устройство не перебивает настройки и места
    // своими значениями по умолчанию, а только добавляет то, чего в облаке нет.
    final local = SyncState.local(current, base, firstTime ? 1 : _clock());

    final files = await remote.list();
    final cloud = SyncState.decode(await remote.read(stateFile));

    // Сначала файлы книг, потом состояние: книга появляется у других,
    // только когда её уже можно скачать.
    var uploadedBooks = 0;
    for (final MapEntry(:key, :value) in local.alive) {
      if (!key.startsWith('book/')) continue;
      final name = BookPackage.fileName(key.substring(5));
      if (files.contains(name)) continue;
      if (cloud.records[key]?.deleted ?? false) {
        if (cloud.records[key]!.changedAt >= value.changedAt) continue;
      }
      final bytes = await BookPackage.pack(store, key.substring(5));
      if (bytes == null) continue;
      await remote.write(name, bytes);
      files.add(name);
      uploadedBooks++;
    }

    // Свои картинки обложек, корешков и фигурок на полках: тоже до состояния.
    for (final MapEntry(:key, :value) in local.alive) {
      final pictures = key.startsWith('look/')
          ? BookLook.fromJson(value.value! as Map).pictures
          : key.startsWith('info/')
          ? BookInfo.fromJson(value.value! as Map).pictures
          : key.startsWith('shelf/')
          ? shelfFromJson(key.substring(6), value.value! as Map).pictures
          : _settingPictures(key, value.value);
      for (final pic in pictures) {
        final name = pictureFile(pic);
        if (files.contains(name)) continue;
        final bytes = await store.readPicture(pic);
        if (bytes == null) continue;
        await remote.write(name, bytes);
        files.add(name);
      }
    }

    final merged = SyncState.merge(
      local,
      cloud,
      forgetDeletedBefore: _clock() - forgetDeleted.inMilliseconds,
    );
    final applied = await _apply(merged, current, files);

    var uploaded = false;
    if (!merged.sameAs(cloud)) {
      await remote.write(stateFile, merged.encode());
      uploaded = true;
    }
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (key.startsWith('book/') && value.deleted) {
        final name = BookPackage.fileName(key.substring(5));
        if (files.contains(name)) await remote.delete(name);
      }
    }
    await baseFile.parent.create(recursive: true);
    await baseFile.writeAsBytes(merged.encode(), flush: true);
    return SyncReport(
      booksDownloaded: applied.books,
      booksUploaded: uploadedBooks,
      changesApplied: applied.changes,
      uploaded: uploaded,
      deletedBooks: {
        for (final MapEntry(:key, :value) in merged.records.entries)
          if (key.startsWith('book/') && value.deleted) key.substring(5),
      },
    );
  }

  /// Что сейчас на этом устройстве, в виде ключ → значение.
  Future<Map<String, Object?>> _collect(SyncState base) async {
    final out = <String, Object?>{};
    final books = await store.watchBooks().first;
    for (final b in books) {
      out['book/${b.id}'] = BookPackage.meta(b);
      final p = await store.progress(b.id);
      for (final MapEntry(key: ch, value: f) in p.chapters.entries) {
        final place = p.places[ch];
        out['read/${b.id}/$ch'] = {'f': f, if (place != null) 'i': place.item, 'w': ?place?.within};
      }
      if (p.current case final c?) out['at/${b.id}'] = c;
    }
    for (final s in await store.watchShelves().first) {
      out['shelf/${s.id}'] = shelfToJson(s);
    }
    for (final MapEntry(key: id, value: look) in (await store.watchLooks().first).entries) {
      out['look/$id'] = look.toJson();
    }
    for (final MapEntry(key: id, value: info) in (await store.watchInfos().first).entries) {
      out['info/$id'] = info.toJson();
    }
    for (final world in await store.watchWorlds().first) {
      out['world/${world.id}'] = world.toJson();
    }
    final days = await store.readingDays();
    final others = _otherDays(base);
    for (final MapEntry(key: day, value: seconds) in days.seconds.entries) {
      final own = seconds - (others[day] ?? 0);
      if (own > 0) out['day/$deviceId/$day'] = own;
    }
    final othersBooks = _otherBookDays(base);
    for (final MapEntry(key: book, value: bookDays) in (await store.allBookDays()).entries) {
      for (final MapEntry(key: day, value: local) in bookDays.entries) {
        final own = local.minus(othersBooks[book]?[day] ?? BookDay.empty);
        if (!own.isEmpty) out['bday/$deviceId/$book/$day'] = own.toJson();
      }
    }
    // Минуты других устройств — не наши, их не удаляем: переносим как были.
    for (final MapEntry(:key, :value) in base.alive) {
      if (!key.startsWith('day/') && !key.startsWith('bday/')) continue;
      if (key.split('/')[1] == deviceId) continue;
      out.putIfAbsent(key, () => value.value);
    }
    for (final MapEntry(:key, :value) in settings.read().entries) {
      out['pref/$key'] = value;
    }
    return out;
  }

  /// Время с книгами других устройств: книга → день → сумма.
  Map<String, Map<String, BookDay>> _otherBookDays(SyncState state) {
    final out = <String, Map<String, BookDay>>{};
    for (final MapEntry(:key, :value) in state.alive) {
      if (!key.startsWith('bday/')) continue;
      final parts = key.split('/');
      if (parts.length != 4 || parts[1] == deviceId || value.value is! Map) continue;
      final days = out.putIfAbsent(parts[2], () => {});
      final day = BookDay.fromJson(value.value! as Map);
      days[parts[3]] = (days[parts[3]] ?? BookDay.empty).plus(day);
    }
    return out;
  }

  /// Секунды чтения других устройств по дням.
  Map<String, int> _otherDays(SyncState state) {
    final out = <String, int>{};
    for (final MapEntry(:key, :value) in state.alive) {
      if (!key.startsWith('day/')) continue;
      final parts = key.split('/');
      if (parts.length != 3 || parts[1] == deviceId) continue;
      out.update(
        parts[2],
        (s) => s + (value.value as num).toInt(),
        ifAbsent: () => (value.value as num).toInt(),
      );
    }
    return out;
  }

  Future<({int books, int changes})> _apply(
    SyncState merged,
    Map<String, Object?> current,
    Set<String> files,
  ) async {
    var books = 0;
    var changes = 0;
    bool changed(String key) {
      final r = merged.records[key];
      if (r == null || r.deleted) return false;
      return !current.containsKey(key) || !jsonEqual(current[key], r.value);
    }

    bool gone(String key) => current.containsKey(key) && (merged.records[key]?.deleted ?? false);

    // Книги: новые скачать, удалённые убрать.
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (!key.startsWith('book/')) continue;
      final id = key.substring(5);
      if (value.deleted) {
        if (current.containsKey(key)) {
          await store.delete(id);
          changes++;
        }
      } else if (!current.containsKey(key)) {
        final bytes = files.contains(BookPackage.fileName(id))
            ? await remote.read(BookPackage.fileName(id))
            : null;
        if (bytes == null) {
          throw SyncRemoteException('Книга «${(value.value as Map)['title']}» ещё не загружена');
        }
        await BookPackage.unpack(store, bytes);
        books++;
      } else if (changed(key)) {
        final old = await store.book(id);
        await store.save(
          BookPackage.bookOf(
            id,
            (value.value as Map).cast<String, Object?>(),
          ).copyWith(coverPath: old?.coverPath),
        );
        changes++;
      }
    }

    // Свой вид книг: сначала картинки, потом сам вид.
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (!key.startsWith('look/')) continue;
      final id = key.substring(5);
      if (gone(key)) {
        await store.saveLook(id, BookLook.none);
        changes++;
      } else if (changed(key)) {
        final look = BookLook.fromJson(value.value! as Map);
        for (final pic in look.pictures) {
          if (!isPictureName(pic) || store.picturePath(pic) != null) continue;
          if (!files.contains(pictureFile(pic))) continue;
          final bytes = await remote.read(pictureFile(pic));
          if (bytes != null) await store.savePicture(bytes, extension: pic.split('.').last);
        }
        await store.saveLook(id, look);
        changes++;
      }
    }

    // Что пользователь написал о книгах: сначала картинки (арты, персонажи), потом сами сведения.
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (!key.startsWith('info/')) continue;
      final id = key.substring(5);
      if (gone(key)) {
        await store.saveInfo(id, BookInfo.none);
        changes++;
      } else if (changed(key)) {
        final info = BookInfo.fromJson(value.value! as Map);
        for (final pic in info.pictures) {
          if (!isPictureName(pic) || store.picturePath(pic) != null) continue;
          if (!files.contains(pictureFile(pic))) continue;
          final bytes = await remote.read(pictureFile(pic));
          if (bytes != null) await store.savePicture(bytes, extension: pic.split('.').last);
        }
        await store.saveInfo(id, info);
        changes++;
      }
    }

    // «Одни миры».
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (!key.startsWith('world/')) continue;
      final id = key.substring(6);
      if (gone(key)) {
        await store.deleteWorld(id);
        changes++;
      } else if (changed(key)) {
        await store.saveWorld(BookWorld.fromJson(id, value.value! as Map));
        changes++;
      }
    }

    // Полки.
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (!key.startsWith('shelf/')) continue;
      if (gone(key)) {
        await store.deleteShelf(key.substring(6));
        changes++;
      } else if (changed(key)) {
        final shelf = shelfFromJson(key.substring(6), value.value! as Map);
        for (final pic in shelf.pictures) {
          if (!isPictureName(pic) || store.picturePath(pic) != null) continue;
          if (!files.contains(pictureFile(pic))) continue;
          final bytes = await remote.read(pictureFile(pic));
          if (bytes != null) await store.savePicture(bytes, extension: pic.split('.').last);
        }
        await store.saveShelf(shelf);
        changes++;
      }
    }

    // Место чтения: изменённые главы, потом текущая — последней, чтобы она осталась текущей.
    final touched = <String>{};
    for (final key in merged.records.keys) {
      if ((key.startsWith('read/') || key.startsWith('at/')) && changed(key)) {
        touched.add(key.split('/')[1]);
      }
    }
    for (final bookId in touched) {
      final at = merged.records['at/$bookId'];
      final currentChapter = at != null && at.alive ? (at.value as num).toInt() : null;
      Future<void> put(int ch) async {
        final r = merged.records['read/$bookId/$ch'];
        if (r == null || r.deleted) return;
        final v = (r.value as Map).cast<String, Object?>();
        final item = v['i'] as int?;
        await store.saveProgress(
          bookId,
          ch,
          (v['f'] as num).toDouble(),
          place: item == null
              ? null
              : ChapterPlace(item: item, within: (v['w'] as num? ?? 0).toDouble()),
        );
      }

      for (final key in merged.records.keys) {
        if (!key.startsWith('read/$bookId/') || !changed(key)) continue;
        final ch = int.parse(key.split('/')[2]);
        if (ch != currentChapter) await put(ch);
      }
      if (currentChapter != null) await put(currentChapter);
      changes++;
    }

    // Минуты чтения: свои + других устройств.
    final others = _otherDays(merged);
    final local = await store.readingDays();
    final days = {...local.seconds.keys, ...others.keys};
    for (final day in days) {
      final own = (current['day/$deviceId/$day'] as num?)?.toInt() ?? 0;
      final total = own + (others[day] ?? 0);
      if (total != (local.seconds[day] ?? 0)) {
        await store.setReadingSeconds(day, total);
        changes++;
      }
    }

    // Время с каждой книгой: своё + других устройств.
    final othersBooks = _otherBookDays(merged);
    final localBooks = await store.allBookDays();
    final here = {for (final b in await store.watchBooks().first) b.id};
    for (final book in {...localBooks.keys, ...othersBooks.keys}) {
      if (!here.contains(book)) continue;
      final mine = localBooks[book] ?? const <String, BookDay>{};
      final theirs = othersBooks[book] ?? const <String, BookDay>{};
      for (final day in {...mine.keys, ...theirs.keys}) {
        final own = switch (current['bday/$deviceId/$book/$day']) {
          final Map m => BookDay.fromJson(m),
          _ => BookDay.empty,
        };
        final total = own.plus(theirs[day] ?? BookDay.empty);
        if (!total.sameTotals(mine[day] ?? BookDay.empty)) {
          await store.setBookDay(book, day, total);
          changes++;
        }
      }
    }

    // Настройки.
    final prefs = <String, Object>{};
    for (final MapEntry(:key, :value) in merged.records.entries) {
      if (key.startsWith('pref/') && changed(key) && value.value != null) {
        for (final pic in _settingPictures(key, value.value)) {
          if (store.picturePath(pic) != null || !files.contains(pictureFile(pic))) continue;
          final bytes = await remote.read(pictureFile(pic));
          if (bytes != null) await store.savePicture(bytes, extension: pic.split('.').last);
        }
        prefs[key.substring(5)] = value.value!;
      }
    }
    if (prefs.isNotEmpty) {
      settings.write(prefs);
      changes += prefs.length;
    }
    return (books: books, changes: changes);
  }

  Set<String> _settingPictures(String key, Object? value) =>
      key.startsWith('pref/') &&
          pictureSettings.contains(key.substring(5)) &&
          value is String &&
          isPictureName(value)
      ? {value}
      : const {};

  /// Файл картинки вида книги в облаке.
  static String pictureFile(String name) => 'pic-$name';

  static Map<String, Object?> shelfToJson(Shelf s) => {
    'name': s.name,
    'wood': s.wood.name,
    'wall': s.wall.name,
    'lit': s.lit,
    'home': s.onHome,
    'rule': ?s.rule?.name,
    'pos': s.position,
    'created': ?s.createdAt?.millisecondsSinceEpoch,
    'items': [
      for (final i in s.items)
        if (i.isBook)
          {
            'book': i.bookId,
            if (i.front) 'front': true,
            if (i.lying) 'lying': true,
            'group': ?i.group,
            'cell': ?i.cell,
          }
        else if (i.figure != null)
          {'figure': i.figure!.toJson(), 'group': ?i.group, 'cell': ?i.cell}
        else if (i.gap != null)
          {'gap': i.gap, 'group': ?i.group, 'cell': ?i.cell}
        else
          {'decor': i.decor!.name, 'group': ?i.group, 'cell': ?i.cell},
    ],
    if (s.groups.isNotEmpty) 'groups': [for (final g in s.groups) g.toJson()],
    if (s.hangs.isNotEmpty) 'hangs': [for (final h in s.hangs) h.toJson()],
    if (!s.crown) 'crown': false,
    'plan': ?s.plan?.toJson(),
  };

  static Shelf shelfFromJson(String id, Map<dynamic, dynamic> json) {
    final created = json['created'] as int?;
    return Shelf(
      id: id,
      name: json['name'] as String? ?? 'Полка',
      wood: ShelfWood.byName(json['wood'] as String?),
      wall: ShelfWall.byName(json['wall'] as String?),
      lit: json['lit'] as bool? ?? true,
      onHome: json['home'] as bool? ?? false,
      rule: ShelfRule.byName(json['rule'] as String?),
      position: (json['pos'] as num?)?.toInt() ?? 0,
      createdAt: created == null ? null : DateTime.fromMillisecondsSinceEpoch(created),
      items: [
        for (final i in (json['items'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
          if (i['book'] case final String book)
            ShelfItem.book(
              book,
              front: i['front'] == true,
              lying: i['lying'] == true && i['front'] != true,
              group: i['group'] as String?,
              cell: (i['cell'] as num?)?.toInt(),
            )
          else if (Figure.fromJson(i['figure']) case final figure?)
            ShelfItem.figure(
              figure,
              group: i['group'] as String?,
              cell: (i['cell'] as num?)?.toInt(),
            )
          else if (i['gap'] case final num gap)
            ShelfItem.gap(
              gap.toDouble(),
              group: i['group'] as String?,
              cell: (i['cell'] as num?)?.toInt(),
            )
          else if (Decor.byName(i['decor'] as String?) case final decor?)
            ShelfItem.decor(
              decor,
              group: i['group'] as String?,
              cell: (i['cell'] as num?)?.toInt(),
            ),
      ],
      groups: [
        for (final g in (json['groups'] as List? ?? const []).cast<Map<dynamic, dynamic>>())
          ShelfGroup.fromJson(g),
      ],
      hangs: [for (final h in json['hangs'] as List? ?? const []) ?ShelfHang.fromJson(h)],
      crown: json['crown'] as bool? ?? true,
      plan: BookcasePlan.fromJson(json['plan']),
    ).hungGarlands();
  }
}
