/// Platform-neutral part of the local backup store.
///
/// Kept in its own library so `backup_store_io.dart` (dart:io) and
/// `backup_store_stub.dart` (web) can share the model; `backup_store.dart`
/// re-exports it together with the right implementation.
library;

/// Where a backup file lives.
enum BackupSource {
  /// A `*.qbackup` file in `<app support>/backups/`.
  local,

  /// A file in the WebDAV collection configured in the settings.
  webdav,
}

/// File name extension of a local (encrypted) backup.
const String kBackupExtension = 'qbackup';

/// One backup as shown in the tree.
class BackupEntry {
  const BackupEntry({
    required this.name,
    required this.createdAt,
    required this.size,
    required this.source,
    this.path,
  });

  /// File name, e.g. `quotalens-20261222-223045.qbackup`.
  final String name;

  /// Local modification time. WebDAV listings carry no date, so entries there
  /// get the epoch and the UI shows no time for them.
  final DateTime createdAt;

  /// Size in bytes (0 when the source does not report one).
  final int size;

  final BackupSource source;

  /// Absolute path of a local file; null for WebDAV entries.
  final String? path;

  @override
  String toString() => 'BackupEntry(${source.name}: $name)';
}

/// User-facing failure of the local backup store (Chinese, never a type name).
class BackupStoreException implements Exception {
  const BackupStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Default file name for a new backup, e.g. `quotalens-20261222-223045.qbackup`.
String localBackupName(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'quotalens-${time.year}${two(time.month)}${two(time.day)}'
      '-${two(time.hour)}${two(time.minute)}${two(time.second)}.$kBackupExtension';
}

/// Makes sure [name] ends in `.qbackup`; a `.json` name (an older backup or a
/// WebDAV file) is renamed to the new extension instead of growing a second one.
String withBackupExtension(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return localBackupName(DateTime.now());
  final lower = trimmed.toLowerCase();
  if (lower.endsWith('.$kBackupExtension')) return trimmed;
  if (lower.endsWith('.json')) {
    return '${trimmed.substring(0, trimmed.length - '.json'.length)}.$kBackupExtension';
  }
  return '$trimmed.$kBackupExtension';
}

/// Whether [name] may be used inside the backup folder.
///
/// Only a plain file name is allowed: no directory traversal (`..`) and no
/// separators, so a hand-edited or malicious name can never escape the folder.
bool isValidBackupName(String name) =>
    name.isNotEmpty && !name.contains('..') && !name.contains('/') && !name.contains('\\');
