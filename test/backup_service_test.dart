import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/services/backup_crypto.dart';
import 'package:token_bar/services/backup_service.dart';
import 'package:token_bar/services/desktop.dart';
import 'package:token_bar/services/history_store.dart';
import 'package:token_bar/services/home_widget_bridge.dart';
import 'package:token_bar/services/notifier.dart';
import 'package:token_bar/services/persistence.dart';
import 'package:token_bar/state/app_controller.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

const String _password = 'test-password';
const int _iterations = 1000;

Future<AppController> _controller() async => AppController(
  persistence: await Persistence.openDemo(),
  historyStore: HistoryStore.demo(const []),
  desktop: DesktopIntegration(),
  notifier: Notifier(),
  homeWidget: HomeWidgetBridge(),
);

Map<String, Object?> _accountJson(AccountConfig account) => <String, Object?>{
  ...account.toJson(),
  'secret': account.secret,
};

Uint8List _bundleBytes({
  List<Map<String, Object?>> accounts = const <Map<String, Object?>>[],
  Map<String, Object?> settings = const <String, Object?>{},
  String password = _password,
  int version = kBackupBundleVersion,
}) {
  final plain = jsonEncode(<String, Object?>{
    'version': version,
    'createdAt': '2026-12-22T00:00:00Z',
    'appVersion': '0.3.0',
    'accounts': accounts,
    'settings': settings,
  });
  return encodeEnvelopeBytes(plain, password, iterations: _iterations);
}

void main() {
  test('buildPlainBundle includes account secrets and settings', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await controller.replaceAccounts(<AccountConfig>[
      const AccountConfig(
        id: 'deepseek-1',
        providerId: 'deepseek',
        label: 'DeepSeek',
        sourceType: SourceType.apiKey,
        secret: 'sk-test',
      ),
    ]);
    controller.settings = controller.settings.copyWith(themeMode: ThemeMode.dark);

    final plain = await buildPlainBundle(controller, now: DateTime.utc(2026, 12, 22, 14, 30));
    final decoded = jsonDecode(plain) as Map<String, Object?>;

    expect(decoded['version'], kBackupBundleVersion);
    expect(decoded['createdAt'], '2026-12-22T14:30:00.000Z');
    expect(decoded['appVersion'], kBackupAppVersion);
    final accounts = decoded['accounts']! as List;
    expect(accounts.single, containsPair('secret', 'sk-test'));
    expect((decoded['settings']! as Map)['themeMode'], 'dark');
    expect((decoded['settings']! as Map)['webdavUrl'], '');
  });

  test('build → restore round-trips accounts and whitelisted settings', () async {
    final source = await _controller();
    addTearDown(source.dispose);
    await source.replaceAccounts(<AccountConfig>[
      const AccountConfig(
        id: 'deepseek-1',
        providerId: 'deepseek',
        label: 'DeepSeek',
        sourceType: SourceType.apiKey,
        secret: 'sk-test',
      ),
    ]);
    source.settings = source.settings.copyWith(
      themeMode: ThemeMode.dark,
      refreshMinutes: 15,
      thresholds: const <int>[30, 10],
    );

    final bytes = await buildEncryptedBundle(
      source,
      _password,
      now: DateTime.utc(2026, 12, 22),
      iterations: _iterations,
    );

    final target = await _controller();
    addTearDown(target.dispose);
    final report = await restoreFromBytes(
      controller: target,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );

    expect(report.error, isNull);
    expect(report.restored, <String>['DeepSeek']);
    expect(report.settingsRestored, isTrue);
    expect(target.accounts.single.id, 'deepseek-1');
    expect(target.accounts.single.secret, 'sk-test');
    expect(target.settings.themeMode, ThemeMode.dark);
    expect(target.settings.refreshMinutes, 15);
    expect(target.settings.thresholds, <int>[30, 10]);
  });

  test('localCli accounts are skipped on mobile and restored on desktop', () async {
    final bytes = _bundleBytes(
      accounts: <Map<String, Object?>>[
        _accountJson(
          const AccountConfig(
            id: 'volc-1',
            providerId: 'volc-ark-plan',
            label: '火山方舟',
            sourceType: SourceType.localCli,
          ),
        ),
        _accountJson(
          const AccountConfig(
            id: 'deepseek-1',
            providerId: 'deepseek',
            label: 'DeepSeek',
            sourceType: SourceType.apiKey,
            secret: 'sk',
          ),
        ),
      ],
    );

    final mobile = await _controller();
    addTearDown(mobile.dispose);
    final mobileReport = await restoreFromBytes(
      controller: mobile,
      bytes: bytes,
      password: _password,
      isDesktop: false,
    );
    expect(mobileReport.restored, <String>['DeepSeek']);
    expect(mobileReport.skipped, <String>['火山方舟（桌面专用）']);
    expect(mobile.accounts.map((a) => a.id), <String>['deepseek-1']);

    final desktop = await _controller();
    addTearDown(desktop.dispose);
    final desktopReport = await restoreFromBytes(
      controller: desktop,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );
    expect(desktopReport.restored, <String>['火山方舟', 'DeepSeek']);
    expect(desktopReport.skipped, isEmpty);
    expect(desktop.accounts.length, 2);
  });

  test('only whitelisted settings are restored', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.settings = controller.settings.copyWith(
      themeMode: ThemeMode.light,
      serverUrl: 'https://keep.example.com',
      webdavUrl: 'https://keep.example.com/dav',
      webdavUsername: 'keep',
      deviceName: 'keep',
      allowCliFallback: false,
    );

    final bytes = _bundleBytes(
      settings: <String, Object?>{
        'themeMode': 'dark',
        'refreshMinutes': 30,
        'serverUrl': 'https://evil.example.com',
        'webdavUrl': 'https://evil.example.com/dav',
        'webdavUsername': 'evil',
        'deviceName': 'evil',
        'serverToken': 'stolen',
        'allowCliFallback': true,
      },
    );

    final report = await restoreFromBytes(
      controller: controller,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );

    expect(report.error, isNull);
    expect(report.settingsRestored, isTrue);
    expect(controller.settings.themeMode, ThemeMode.dark);
    expect(controller.settings.refreshMinutes, 30);
    expect(controller.settings.serverUrl, 'https://keep.example.com');
    expect(controller.settings.webdavUrl, 'https://keep.example.com/dav');
    expect(controller.settings.webdavUsername, 'keep');
    expect(controller.settings.deviceName, 'keep');
    expect(controller.settings.serverToken, isNot('stolen'));
    expect(controller.settings.allowCliFallback, isFalse);
  });

  test('a wrong password reports an error and changes nothing', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    final bytes = _bundleBytes(
      accounts: <Map<String, Object?>>[
        _accountJson(
          const AccountConfig(
            id: 'deepseek-1',
            providerId: 'deepseek',
            label: 'DeepSeek',
            sourceType: SourceType.apiKey,
          ),
        ),
      ],
    );

    final report = await restoreFromBytes(
      controller: controller,
      bytes: bytes,
      password: 'wrong',
      isDesktop: true,
    );

    expect(report.error, '备份口令错误或文件已损坏');
    expect(report.restored, isEmpty);
    expect(report.settingsRestored, isFalse);
    expect(controller.accounts, isEmpty);
  });

  test('unknown providers and broken accounts are skipped', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    final bytes = _bundleBytes(
      accounts: <Map<String, Object?>>[
        <String, Object?>{
          'id': 'x-1',
          'providerId': 'not-a-provider',
          'label': '不存在',
          'sourceType': 'apiKey',
        },
        <String, Object?>{'providerId': 'deepseek', 'label': '坏数据', 'sourceType': 'apiKey'},
      ],
    );

    final report = await restoreFromBytes(
      controller: controller,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );

    expect(report.error, isNull);
    expect(report.restored, isEmpty);
    expect(report.skipped, <String>['不存在（不支持的服务）', 'DeepSeek（账户数据损坏）']);
    expect(controller.accounts, isEmpty);
  });

  test('an existing account keeps its enabled switch, new ids are appended', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await controller.replaceAccounts(<AccountConfig>[
      const AccountConfig(
        id: 'deepseek-1',
        providerId: 'deepseek',
        label: '旧名称',
        sourceType: SourceType.apiKey,
        enabled: false,
      ),
    ]);

    final bytes = _bundleBytes(
      accounts: <Map<String, Object?>>[
        _accountJson(
          const AccountConfig(
            id: 'deepseek-1',
            providerId: 'deepseek',
            label: '新名称',
            sourceType: SourceType.apiKey,
            secret: 'sk-new',
            enabled: true,
          ),
        ),
        _accountJson(
          const AccountConfig(
            id: 'deepseek-2',
            providerId: 'deepseek',
            label: '第二个',
            sourceType: SourceType.apiKey,
            secret: 'sk-2',
          ),
        ),
      ],
    );

    final report = await restoreFromBytes(
      controller: controller,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );

    expect(report.restored, <String>['新名称', '第二个']);
    expect(controller.accounts.length, 2);
    expect(controller.accounts.first.label, '新名称');
    expect(controller.accounts.first.enabled, isFalse);
    expect(controller.accounts.first.secret, 'sk-new');
    expect(controller.accounts.last.id, 'deepseek-2');
  });

  test('an unsupported bundle version is rejected', () async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    final bytes = _bundleBytes(version: 99);
    final report = await restoreFromBytes(
      controller: controller,
      bytes: bytes,
      password: _password,
      isDesktop: true,
    );
    expect(report.error, contains('不支持的备份版本'));
    expect(report.restored, isEmpty);
  });

  test('backupFileName is stable and sortable', () {
    expect(backupFileName(DateTime(2026, 12, 22, 9, 5)), 'quotalens-backup-20261222-0905.json');
    expect(backupFileName(DateTime(2026, 1, 2, 23, 59)), 'quotalens-backup-20260102-2359.json');
  });
}
