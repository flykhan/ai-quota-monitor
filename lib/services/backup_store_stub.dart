import 'dart:typed_data';

import 'backup_store_types.dart';

/// The web build has no local backup folder.
const bool localBackupSupported = false;

/// Web stand-in for the local backup store: listing is empty and every write
/// fails with a Chinese message. The UI hides the local actions there.
class BackupStore {
  BackupStore();

  /// Not available on the web; never called by shared UI code.
  Future<Never> ensureDir() => throw const BackupStoreException('当前平台不支持本地备份');

  Future<List<BackupEntry>> listLocal() async => const <BackupEntry>[];

  Future<BackupEntry> saveLocal(Uint8List bytes, {String? name, DateTime? now}) =>
      throw const BackupStoreException('当前平台不支持本地备份');

  Future<Uint8List> readLocal(String name) => throw const BackupStoreException('当前平台不支持本地备份');

  Future<void> deleteLocal(String name) => throw const BackupStoreException('当前平台不支持本地备份');
}
