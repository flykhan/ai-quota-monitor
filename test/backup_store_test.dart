import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// The barrel resolves to the web stub for the analyzer, so the real (dart:io)
// implementation is imported directly; the shared types come from the barrel.
import 'package:token_bar/services/backup_store.dart'
    show
        BackupSource,
        BackupStoreException,
        isValidBackupName,
        localBackupName,
        withBackupExtension;
import 'package:token_bar/services/backup_store_io.dart';

void main() {
  late Directory root;
  late BackupStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('quotalens-backup-store');
    store = BackupStore(overrideDir: root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('ensureDir creates <override>/backups once and reuses it', () async {
    final dir = await store.ensureDir();
    expect(await dir.exists(), isTrue);
    expect(dir.path, '${root.path}${Platform.pathSeparator}backups');
    expect(identical(await store.ensureDir(), dir), isTrue);
  });

  test('saveLocal writes the default name and reports size / source / path', () async {
    final entry = await store.saveLocal(
      Uint8List.fromList(<int>[1, 2, 3, 4]),
      now: DateTime(2026, 12, 22, 9, 5, 4),
    );

    expect(entry.name, 'quotalens-20261222-090504.qbackup');
    expect(entry.source, BackupSource.local);
    expect(entry.size, 4);
    expect(entry.createdAt, isA<DateTime>());
    expect(entry.path, '${(await store.ensureDir()).path}${Platform.pathSeparator}${entry.name}');
    expect(await File(entry.path!).readAsBytes(), <int>[1, 2, 3, 4]);
  });

  test('saveLocal never overwrites: duplicates get -1, -2, ...', () async {
    final first = await store.saveLocal(Uint8List.fromList(<int>[1]), name: 'mine');
    final second = await store.saveLocal(Uint8List.fromList(<int>[2]), name: 'mine');
    final third = await store.saveLocal(Uint8List.fromList(<int>[3]), name: 'mine.qbackup');

    expect(first.name, 'mine.qbackup');
    expect(second.name, 'mine-1.qbackup');
    expect(third.name, 'mine-2.qbackup');
    expect(await store.readLocal('mine.qbackup'), <int>[1]);
    expect(await store.readLocal('mine-2.qbackup'), <int>[3]);
  });

  test('listLocal only returns *.qbackup files, newest first', () async {
    final older = await store.saveLocal(
      Uint8List.fromList(<int>[1]),
      name: 'quotalens-20260101-000000.qbackup',
    );
    final newer = await store.saveLocal(
      Uint8List.fromList(<int>[2]),
      name: 'quotalens-20261222-235959.qbackup',
    );
    // Noise: another extension and a sub-directory must be ignored.
    final dir = await store.ensureDir();
    await File('${dir.path}${Platform.pathSeparator}notes.txt').writeAsString('x');
    await Directory('${dir.path}${Platform.pathSeparator}nested.qbackup').create();

    final entries = await store.listLocal();
    expect(entries.map((e) => e.name), <String>[newer.name, older.name]);
    expect(entries.every((e) => e.source == BackupSource.local), isTrue);
    expect(entries.every((e) => e.size > 0), isTrue);
  });

  test('readLocal round-trips bytes and reports a missing file', () async {
    final entry = await store.saveLocal(Uint8List.fromList(<int>[9, 8, 7]));
    expect(await store.readLocal(entry.name), <int>[9, 8, 7]);

    await expectLater(store.readLocal('gone.qbackup'), throwsA(isA<BackupStoreException>()));
  });

  test('deleteLocal removes the file and tolerates a missing one', () async {
    final entry = await store.saveLocal(Uint8List.fromList(<int>[1]));
    await store.deleteLocal(entry.name);
    expect(await store.listLocal(), isEmpty);
    await store.deleteLocal(entry.name); // no throw
  });

  test('a name that could escape the folder is rejected', () async {
    final bytes = Uint8List.fromList(<int>[1]);
    for (final name in <String>['..', '../evil', 'a/b', r'a\b', 'sub/../x']) {
      expect(() => store.fileFor(Directory('/tmp'), name), throwsArgumentError, reason: name);
      await expectLater(store.readLocal(name), throwsArgumentError, reason: name);
      await expectLater(store.deleteLocal(name), throwsArgumentError, reason: name);
      await expectLater(store.saveLocal(bytes, name: name), throwsArgumentError, reason: name);
    }
    // Nothing was written next to the backup folder.
    expect(await root.list().length, 1); // only the `backups` directory
  });

  test('name helpers normalise the extension', () {
    expect(localBackupName(DateTime(2026, 1, 2, 3, 4, 5)), 'quotalens-20260102-030405.qbackup');
    expect(withBackupExtension('mine'), 'mine.qbackup');
    expect(withBackupExtension('mine.qbackup'), 'mine.qbackup');
    expect(withBackupExtension('mine.QBACKUP'), 'mine.QBACKUP');
    expect(
      withBackupExtension('quotalens-backup-20260102-0304.json'),
      'quotalens-backup-20260102-0304.qbackup',
    );
    expect(isValidBackupName('a.qbackup'), isTrue);
    expect(isValidBackupName(''), isFalse);
    expect(isValidBackupName('..'), isFalse);
  });
}
