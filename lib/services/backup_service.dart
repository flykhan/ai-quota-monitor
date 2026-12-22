import 'dart:convert';
import 'dart:typed_data';

import 'package:tokenbar_core/tokenbar_core.dart';

import '../state/app_controller.dart';
import '../state/settings.dart';
import 'backup_crypto.dart';

/// Version of the decrypted bundle layout (independent of the envelope version).
const int kBackupBundleVersion = 1;

/// Version string written into backups for diagnostics. Kept in sync with
/// `version:` in `pubspec.yaml`; a constant so backups work without a plugin.
const String kBackupAppVersion = '0.3.0';

/// Settings restored from a backup. Everything else (server / WebDAV config,
/// device name, data-source switches, ...) keeps the current device's value.
const List<String> kRestorableSettingKeys = <String>[
  'themeMode',
  'language',
  'refreshMinutes',
  'notificationsEnabled',
  'thresholds',
  'notifyOnReset',
  'background',
  'backgroundDim',
  'alpineMirror',
  'trayAccountId',
];

/// The decrypted content of a backup: accounts + settings (no history).
class BackupBundle {
  BackupBundle({
    required this.version,
    required this.createdAt,
    required this.appVersion,
    required this.accounts,
    required this.settings,
  });

  factory BackupBundle.fromJson(Map<String, Object?> json) => BackupBundle(
    version: (json['version'] as num?)?.toInt() ?? 0,
    createdAt: json['createdAt'] as String? ?? '',
    appVersion: json['appVersion'] as String? ?? '',
    accounts: ((json['accounts'] as List?) ?? const <Object?>[])
        .whereType<Map>()
        .map((e) => e.cast<String, Object?>())
        .toList(),
    settings: ((json['settings'] as Map?) ?? const <String, Object?>{}).cast<String, Object?>(),
  );

  final int version;
  final String createdAt;
  final String appVersion;
  final List<Map<String, Object?>> accounts;
  final Map<String, Object?> settings;

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'createdAt': createdAt,
    'appVersion': appVersion,
    'accounts': accounts,
    'settings': settings,
  };
}

/// What a restore did, for the report dialog.
class RestoreReport {
  final List<String> restored = <String>[];
  final List<String> skipped = <String>[];
  bool settingsRestored = false;
  String? error;

  bool get hasChanges => restored.isNotEmpty || settingsRestored;
}

/// File name used for a new backup, e.g. `quotalens-backup-20261222-2230.json`.
String backupFileName(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'quotalens-backup-${time.year}${two(time.month)}${two(time.day)}'
      '-${two(time.hour)}${two(time.minute)}.json';
}

/// Builds the plain JSON bundle: every account (with its secret) + settings.
Future<String> buildPlainBundle(AppController controller, {DateTime? now}) async {
  final accounts = <Map<String, Object?>>[];
  for (final account in controller.accounts) {
    final json = account.toJson();
    // AccountConfig.toJson() deliberately omits the secret; the backup needs it.
    json['secret'] = account.secret;
    accounts.add(json);
  }
  final bundle = BackupBundle(
    version: kBackupBundleVersion,
    createdAt: (now ?? DateTime.now()).toUtc().toIso8601String(),
    appVersion: kBackupAppVersion,
    accounts: accounts,
    settings: controller.settings.toJson(),
  );
  return jsonEncode(bundle.toJson());
}

/// Builds the encrypted backup bytes (UTF-8 envelope JSON) for WebDAV.
Future<Uint8List> buildEncryptedBundle(
  AppController controller,
  String password, {
  DateTime? now,
  Uint8List? salt,
  int iterations = kBackupKdfIterations,
}) async {
  final plain = await buildPlainBundle(controller, now: now);
  return encodeEnvelopeBytes(plain, password, salt: salt, iterations: iterations);
}

/// Decrypts [bytes] into a [BackupBundle].
///
/// Throws [BackupCryptoException] for a wrong password / corrupted file.
BackupBundle decodeBundle(Uint8List bytes, String password) {
  final plain = decryptEnvelopeJson(utf8.decode(bytes), password);
  final decoded = jsonDecode(plain);
  if (decoded is! Map) {
    throw const BackupCryptoException('备份内容格式无效');
  }
  final bundle = BackupBundle.fromJson(decoded.cast<String, Object?>());
  if (bundle.version < 1 || bundle.version > kBackupBundleVersion) {
    throw BackupCryptoException('不支持的备份版本：${bundle.version}');
  }
  return bundle;
}

/// Restores [bytes] into [controller].
///
/// Accounts are merged by `id` (existing ones keep their `enabled` switch),
/// `localCli` accounts are skipped on phones/tablets, and only the whitelisted
/// settings are applied. Never throws: failures land in [RestoreReport.error].
Future<RestoreReport> restoreFromBytes({
  required AppController controller,
  required Uint8List bytes,
  required String password,
  required bool isDesktop,
}) async {
  final report = RestoreReport();
  try {
    final bundle = decodeBundle(bytes, password);
    await applyBundle(controller, bundle, isDesktop: isDesktop, report: report);
  } on BackupCryptoException catch (e) {
    report.error = e.message;
  } catch (_) {
    report.error = '备份文件无法解析';
  }
  return report;
}

/// Applies an already decoded [bundle] to [controller].
Future<void> applyBundle(
  AppController controller,
  BackupBundle bundle, {
  required bool isDesktop,
  required RestoreReport report,
}) async {
  final merged = <AccountConfig>[...controller.accounts];
  var accountsChanged = false;

  for (final json in bundle.accounts) {
    final providerId = json['providerId'];
    if (providerId is! String || providerId.isEmpty) {
      report.skipped.add('未知账户（缺少服务标识）');
      continue;
    }
    final provider = ProviderRegistry.instance.byId(providerId);
    if (provider == null) {
      report.skipped.add('${json['label'] ?? providerId}（不支持的服务）');
      continue;
    }
    final AccountConfig account;
    try {
      account = AccountConfig.fromJson(json);
    } catch (_) {
      report.skipped.add('${provider.displayName}（账户数据损坏）');
      continue;
    }
    // Local CLI logins (arkcli / bl) only exist on desktop.
    if (account.sourceType == SourceType.localCli && !isDesktop) {
      report.skipped.add('${account.label}（桌面专用）');
      continue;
    }
    final index = merged.indexWhere((a) => a.id == account.id);
    if (index < 0) {
      merged.add(account);
    } else if (merged[index].providerId == account.providerId) {
      // Same account on this device: keep the switch state it already has.
      merged[index] = account.copyWith(enabled: merged[index].enabled);
    } else {
      // Id collision across providers (e.g. a hand-edited backup): never let
      // it overwrite another provider's credentials, give it a fresh id.
      merged.add(
        AccountConfig(
          id: '${account.id}-r${DateTime.now().microsecondsSinceEpoch}',
          providerId: account.providerId,
          label: account.label,
          sourceType: account.sourceType,
          homeDir: account.homeDir,
          secret: account.secret,
          enabled: account.enabled,
          options: account.options,
        ),
      );
    }
    accountsChanged = true;
    report.restored.add(account.label);
  }

  if (accountsChanged) await controller.replaceAccounts(merged);

  final current = controller.settings;
  final mergedSettings = current.toJson();
  var settingsChanged = false;
  for (final key in kRestorableSettingKeys) {
    if (!bundle.settings.containsKey(key)) continue;
    mergedSettings[key] = bundle.settings[key];
    settingsChanged = true;
  }
  if (settingsChanged) {
    await controller.updateSettings(
      AppSettings.fromJson(mergedSettings, token: current.serverToken),
    );
    report.settingsRestored = true;
  }
}
