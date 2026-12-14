import 'dart:convert';
import 'dart:io' show gzip;

/// Одна запись общего состояния: значение (JSON) и когда его изменили.
///
/// Удалённая запись остаётся «надгробием» (`deleted`), чтобы другие устройства
/// тоже её убрали, а не вернули обратно.
final class SyncRecord {
  const SyncRecord(this.value, this.changedAt, {this.deleted = false});

  const SyncRecord.deleted(this.changedAt) : value = null, deleted = true;

  /// Значение в JSON (числа, строки, списки, словари); у надгробия `null`.
  final Object? value;

  /// Время изменения, мс с 1970 года (UTC).
  final int changedAt;
  final bool deleted;

  bool get alive => !deleted;

  Map<String, Object?> toJson() => {'t': changedAt, if (deleted) 'd': true else 'v': value};

  factory SyncRecord.fromJson(Map<String, Object?> json) => json['d'] == true
      ? SyncRecord.deleted(json['t'] as int)
      : SyncRecord(json['v'], json['t'] as int);

  /// То же значение: сравнение по JSON, без учёта времени.
  bool sameAs(SyncRecord other) =>
      deleted == other.deleted && (deleted || jsonEqual(value, other.value));

  @override
  String toString() => deleted ? 'deleted@$changedAt' : '$value@$changedAt';
}

/// Сравнить два значения JSON. Числа 1 и 1.0 считаются равными.
bool jsonEqual(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !jsonEqual(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}

/// Всё общее состояние: ключ (`book/<id>`, `shelf/<id>`, `pref/<имя>`…) → запись.
final class SyncState {
  SyncState([Map<String, SyncRecord>? records]) : records = records ?? {};

  /// Версия формата файла: новые поля добавляются так, чтобы старые версии их не теряли.
  static const format = 1;

  final Map<String, SyncRecord> records;

  /// Живые записи (без надгробий).
  Iterable<MapEntry<String, SyncRecord>> get alive => records.entries.where((e) => e.value.alive);

  Object? valueOf(String key) => records[key]?.value;

  /// Те же записи, что у [other], без учёта времени.
  bool sameAs(SyncState other) {
    if (records.length != other.records.length) return false;
    for (final MapEntry(:key, :value) in records.entries) {
      final theirs = other.records[key];
      if (theirs == null || theirs.changedAt != value.changedAt || !theirs.sameAs(value)) {
        return false;
      }
    }
    return true;
  }

  List<int> encode() => gzip.encode(
    utf8.encode(
      jsonEncode({
        'format': format,
        'records': {for (final e in records.entries) e.key: e.value.toJson()},
      }),
    ),
  );

  /// Пустые байты или испорченный файл — пустое состояние.
  factory SyncState.decode(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return SyncState();
    try {
      final json = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>;
      final records = json['records'] as Map<String, Object?>? ?? const {};
      return SyncState({
        for (final MapEntry(:key, :value) in records.entries)
          key: SyncRecord.fromJson(value as Map<String, Object?>),
      });
    } on Object {
      return SyncState();
    }
  }

  /// Состояние этого устройства: [current] — что сейчас на устройстве (ключ → значение),
  /// [base] — что было после прошлой синхронизации. Новое или изменённое получает время
  /// [now], пропавшее становится надгробием, остальное сохраняет прежнее время.
  static SyncState local(Map<String, Object?> current, SyncState base, int now) {
    final out = <String, SyncRecord>{};
    for (final MapEntry(:key, :value) in current.entries) {
      final old = base.records[key];
      out[key] = old != null && old.alive && jsonEqual(old.value, value)
          ? old
          : SyncRecord(value, now);
    }
    for (final MapEntry(:key, :value) in base.records.entries) {
      if (out.containsKey(key)) continue;
      out[key] = value.deleted ? value : SyncRecord.deleted(now);
    }
    return SyncState(out);
  }

  /// Слить два состояния: по каждому ключу побеждает более позднее изменение;
  /// при равном времени — [b] (состояние из облака), чтобы все устройства пришли к одному.
  /// Надгробия старше [forgetDeletedBefore] забываются.
  static SyncState merge(SyncState a, SyncState b, {int? forgetDeletedBefore}) {
    final out = <String, SyncRecord>{};
    for (final key in {...a.records.keys, ...b.records.keys}) {
      final x = a.records[key];
      final y = b.records[key];
      final win = x == null
          ? y!
          : y == null
          ? x
          : (x.changedAt > y.changedAt ? x : y);
      if (win.deleted && forgetDeletedBefore != null && win.changedAt < forgetDeletedBefore) {
        continue;
      }
      out[key] = win;
    }
    return SyncState(out);
  }
}
