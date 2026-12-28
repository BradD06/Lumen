/// Облако, где лежат общие файлы синхронизации: скрытая папка приложения
/// в Google Drive пользователя (`DriveRemote`), позже iCloud.
///
/// Файлы плоские, по имени: `state.gz` — общее состояние, `book-<id>.gz` — книги,
/// `voice-…` — озвученные главы (`VoiceCloud`).
abstract interface class SyncRemote {
  /// Имена всех файлов.
  Future<Set<String>> list();

  /// Содержимое файла; `null` — файла нет.
  Future<List<int>?> read(String name);

  /// Создать или переписать файл.
  Future<void> write(String name, List<int> bytes);

  /// Удалить файл (если его нет — ничего).
  Future<void> delete(String name);
}

/// Облако не ответило или отказало. [signedOut] — вход больше не действует,
/// нужно войти заново.
final class SyncRemoteException implements Exception {
  const SyncRemoteException(
    this.message, {
    this.signedOut = false,
    this.offline = false,
    this.full = false,
  });

  final String message;
  final bool signedOut;
  final bool offline;

  /// В облаке кончилось место.
  final bool full;

  @override
  String toString() => 'SyncRemoteException: $message';
}

/// Облако в памяти: тесты.
final class MemoryRemote implements SyncRemote {
  final files = <String, List<int>>{};

  /// Сколько раз писали каждый файл.
  final writes = <String, int>{};

  @override
  Future<Set<String>> list() async => files.keys.toSet();

  @override
  Future<List<int>?> read(String name) async => files[name];

  @override
  Future<void> write(String name, List<int> bytes) async {
    files[name] = List.of(bytes);
    writes.update(name, (n) => n + 1, ifAbsent: () => 1);
  }

  @override
  Future<void> delete(String name) async => files.remove(name);
}
