import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:token_bar/app/theme.dart';
import 'package:token_bar/l10n/app_localizations.dart';
import 'package:token_bar/services/backup_store.dart';
import 'package:token_bar/services/desktop.dart';
import 'package:token_bar/services/history_store.dart';
import 'package:token_bar/services/home_widget_bridge.dart';
import 'package:token_bar/services/notifier.dart';
import 'package:token_bar/services/persistence.dart';
import 'package:token_bar/state/app_controller.dart';
import 'package:token_bar/state/settings.dart';
import 'package:token_bar/state/update_controller.dart';
import 'package:token_bar/ui/pages/backup_page.dart';
import 'package:token_bar/ui/pages/settings_page.dart';

const Locale _zh = Locale('zh', 'CN');

final AppLocalizations _l = lookupAppLocalizations(_zh);

Future<AppController> _controller() async => AppController(
  persistence: await Persistence.openDemo(),
  historyStore: HistoryStore.demo(const []),
  desktop: DesktopIntegration(),
  notifier: Notifier(),
  homeWidget: HomeWidgetBridge(),
);

/// In-memory store: the page only cares about the entries it is given, and a
/// fake keeps the widget test free of real file IO (the real store is covered
/// by `backup_store_test.dart`).
class _FakeStore extends BackupStore {
  _FakeStore([List<BackupEntry>? initial]) : _entries = <BackupEntry>[...?initial];

  final List<BackupEntry> _entries;

  @override
  Future<List<BackupEntry>> listLocal() async => <BackupEntry>[..._entries];

  @override
  Future<BackupEntry> saveLocal(Uint8List bytes, {String? name, DateTime? now}) async {
    final fileName = withBackupExtension(name ?? 'quotalens');
    final entry = BackupEntry(
      name: fileName,
      createdAt: now ?? DateTime(2026, 12, 22),
      size: bytes.length,
      source: BackupSource.local,
      path: '/fake/$fileName',
    );
    _entries.add(entry);
    return entry;
  }

  @override
  Future<Uint8List> readLocal(String name) async => Uint8List.fromList(<int>[1, 2, 3]);

  @override
  Future<void> deleteLocal(String name) async {
    _entries.removeWhere((entry) => entry.name == name);
  }
}

BackupEntry _entry(String name, {int size = 1}) => BackupEntry(
  name: name,
  createdAt: DateTime(2026, 12, 22, 23, 59),
  size: size,
  source: BackupSource.local,
  path: '/fake/$name',
);

Widget _app(AppController controller, BackupStore store) =>
    ChangeNotifierProvider<AppController>.value(
      value: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: _zh,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: BackupPage(store: store),
      ),
    );

void main() {
  testWidgets('renders the tree, the toolbar and the local empty state', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_app(controller, _FakeStore()));
    await tester.pumpAndSettle();

    expect(find.text(_l.backupTitle), findsOneWidget); // AppBar
    expect(find.text(_l.backupRoot), findsOneWidget); // root node
    expect(find.text(_l.backupLocalGroup(0)), findsOneWidget);
    expect(find.text(_l.backupEmptyLocal), findsOneWidget);
    expect(find.text(_l.backupNewLocal), findsOneWidget);
    expect(find.text(_l.backupImportFile), findsOneWidget);
    expect(find.text(_l.backupRefresh), findsOneWidget);
    // No WebDAV URL configured: the WebDAV node stays hidden.
    expect(find.textContaining('WebDAV 备份'), findsNothing);
  });

  testWidgets('lists local backups with name, time, size and a popup menu', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _app(
        controller,
        _FakeStore(<BackupEntry>[
          _entry('quotalens-20260101-000000.qbackup'),
          _entry('quotalens-20261222-235959.qbackup', size: 2048),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l.backupLocalGroup(2)), findsOneWidget);
    expect(find.text('quotalens-20260101-000000.qbackup'), findsOneWidget);
    expect(find.text('quotalens-20261222-235959.qbackup'), findsOneWidget);
    expect(find.text(_l.backupEmptyLocal), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNWidgets(2));
    // "time · size" subtitle on every row.
    expect(find.textContaining('·'), findsNWidgets(2));
    expect(find.textContaining('2.0 KB'), findsOneWidget);
  });

  testWidgets('the local node collapses and expands again', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_app(controller, _FakeStore()));
    await tester.pumpAndSettle();
    expect(find.text(_l.backupEmptyLocal), findsOneWidget);

    await tester.tap(find.text(_l.backupLocalGroup(0)));
    await tester.pumpAndSettle();
    expect(find.text(_l.backupEmptyLocal), findsNothing);

    await tester.tap(find.text(_l.backupLocalGroup(0)));
    await tester.pumpAndSettle();
    expect(find.text(_l.backupEmptyLocal), findsOneWidget);
  });

  testWidgets('shows the WebDAV node only when a WebDAV URL is configured', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await controller.updateSettings(
      controller.settings.copyWith(webdavUrl: 'https://dav.example.com/dav'),
    );

    await tester.pumpWidget(_app(controller, _FakeStore()));
    await tester.pumpAndSettle();

    expect(find.text(_l.backupWebdavGroup(0)), findsOneWidget);
    // Collapsed by default: nothing is fetched until the node is expanded.
    expect(find.text(_l.backupEmptyWebdav), findsNothing);
  });

  testWidgets('deleting a local backup asks first and removes the row', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _app(controller, _FakeStore(<BackupEntry>[_entry('quotalens-20260101-000000.qbackup')])),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l.backupDelete).last);
    await tester.pumpAndSettle();
    expect(find.text(_l.backupDeleteTitle), findsOneWidget);

    // Cancelling keeps the file.
    await tester.tap(find.text(_l.cancel));
    await tester.pumpAndSettle();
    expect(find.text('quotalens-20260101-000000.qbackup'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l.backupDelete).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l.confirm));
    await tester.pumpAndSettle();

    expect(find.text('quotalens-20260101-000000.qbackup'), findsNothing);
    expect(find.text(_l.backupLocalGroup(0)), findsOneWidget);
    // Let the snack bar's auto-dismiss timer fire before the test ends.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('the settings page opens the backup page', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    final updates = UpdateController(
      readSettings: AppSettings.defaults,
      saveSettings: (_) async {},
      versionLoader: () async => '1.0.0',
    );
    addTearDown(updates.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppController>.value(value: controller),
          ChangeNotifierProvider<UpdateController>.value(value: updates),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: _zh,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l.backupTitle), findsOneWidget);
    expect(find.text(_l.backupSubtitle), findsOneWidget);

    // The entry sits below the fold on the default test window.
    await tester.ensureVisible(find.text(_l.backupTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l.backupTitle));
    await tester.pumpAndSettle();
    expect(find.byType(BackupPage), findsOneWidget);
  });

  test('parseWebdavBaseUri only accepts https (or loopback http)', () {
    expect(parseWebdavBaseUri('https://dav.example.com/dav')?.host, 'dav.example.com');
    expect(parseWebdavBaseUri('  https://dav.example.com/dav  ')?.scheme, 'https');
    expect(parseWebdavBaseUri('http://dav.example.com/dav'), isNull);
    expect(parseWebdavBaseUri('http://127.0.0.1:5000/dav')?.scheme, 'http');
    expect(parseWebdavBaseUri('http://localhost/dav')?.scheme, 'http');
    expect(parseWebdavBaseUri(''), isNull);
    expect(parseWebdavBaseUri('not a url'), isNull);
  });
}
