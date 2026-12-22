import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'backup_store_types.dart';

/// Local backups exist on every native platform.
const bool localBackupSupported = true;

/// Folder name (inside the app support directory) holding the local backups.
const String kBackupFolderName = 'backups';

/// Local encrypted-backup folder: `<app support>/backups/*.qbackup`.
///
/// The folder can be overridden (tests use a temporary directory) so no test
/// ever touches the real app support directory.
class BackupStore {
  BackupStore({this.overrideDir});

  /// Root folder the `backups` directory is created in; defaults to the app
  /// support directory. Tests point it at a temporary directory.
  final Directory? overrideDir;

  Directory? _dir;

  /// Creates (once) and returns the backup folder.
  Future<Directory> ensureDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final base = overrideDir ?? await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}$kBackupFolderName');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dir = dir;
    return dir;
  }

  /// Resolves [name] inside [dir]; throws [ArgumentError] for anything that is
  /// not a plain file name.
  File fileFor(Directory dir, String name) {
    if (!isValidBackupName(name)) {
      throw ArgumentError.value(name, 'name', '备份文件名不合法');
    }
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  /// Lists the local `*.qbackup` files, newest first.
  Future<List<BackupEntry>> listLocal() async {
    final dir = await ensureDir();
    final entries = <BackupEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = _baseName(entity.path);
      if (!name.toLowerCase().endsWith('.$kBackupExtension')) continue;
      final stat = await entity.stat();
      entries.add(
        BackupEntry(
          name: name,
          createdAt: stat.modified,
          size: stat.size,
          source: BackupSource.local,
          path: entity.path,
        ),
      );
    }
    entries.sort((a, b) {
      final byTime = b.createdAt.compareTo(a.createdAt);
      return byTime != 0 ? byTime : b.name.compareTo(a.name);
    });
    return entries;
  }

  /// Writes [bytes] as a new local backup and returns its entry.
  ///
  /// [name] defaults to [localBackupName]; an existing name gets a `-1`, `-2`
  /// suffix instead of overwriting.
  Future<BackupEntry> saveLocal(Uint8List bytes, {String? name, DateTime? now}) async {
    final dir = await ensureDir();
    final wanted = withBackupExtension(
      (name == null || name.trim().isEmpty) ? localBackupName(now ?? DateTime.now()) : name,
    );
    var target = wanted;
    for (var suffix = 1; await fileFor(dir, target).exists(); suffix++) {
      if (suffix > 9999) throw const BackupStoreException('备份文件太多，请先清理旧备份');
      target = _suffixed(wanted, suffix);
    }
    final file = fileFor(dir, target);
    await file.writeAsBytes(bytes, flush: true);
    final stat = await file.stat();
    return BackupEntry(
      name: target,
      createdAt: stat.modified,
      size: bytes.length,
      source: BackupSource.local,
      path: file.path,
    );
  }

  /// Reads a local backup. Throws [BackupStoreException] when it is gone.
  Future<Uint8List> readLocal(String name) async {
    final file = fileFor(await ensureDir(), name);
    if (!await file.exists()) throw BackupStoreException('备份文件不存在：$name');
    return file.readAsBytes();
  }

  /// Deletes a local backup; deleting a missing file is not an error.
  Future<void> deleteLocal(String name) async {
    final file = fileFor(await ensureDir(), name);
    if (await file.exists()) await file.delete();
  }

  /// `quotalens-20261222-223045.qbackup` + 1 → `quotalens-20261222-223045-1.qbackup`.
  static String _suffixed(String name, int suffix) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '$name-$suffix';
    return '${name.substring(0, dot)}-$suffix${name.substring(dot)}';
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.substring(normalized.lastIndexOf('/') + 1);
  }
}
