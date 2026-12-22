/// Local encrypted backups (`<app support>/backups/*.qbackup`).
///
/// `dart:io` is pulled in only on native platforms through the conditional
/// export, so the web build keeps working (it gets the stub, which reports
/// [localBackupSupported] = false). Same pattern as `background_store.dart`.
library;

export 'backup_store_types.dart';
export 'backup_store_stub.dart' if (dart.library.io) 'backup_store_io.dart';
