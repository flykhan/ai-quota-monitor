import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

import '../state/settings.dart';

/// Where secrets are kept (the system secure storage in production).
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// [SecretStore] backed by `flutter_secure_storage`.
class SecureSecretStore implements SecretStore {
  const SecureSecretStore();

  // The macOS release build is only ad-hoc signed (no Apple developer account),
  // so it has no `keychain-access-groups` entitlement and the Data Protection
  // keychain (the plugin's default) rejects every write with -34018 while reads
  // return "not found". The classic login keychain works without entitlements.
  static const _secure = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read(String key) => _secure.read(key: key);

  @override
  Future<void> write(String key, String value) => _secure.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _secure.delete(key: key);
}

/// Settings + accounts in shared_preferences, secrets in secure storage.
class Persistence {
  Persistence._(this._prefs, {this.useSecureStorage = true, SecretStore? store})
    : _store = store ?? const SecureSecretStore();

  /// Test hook: open with a custom secret store (e.g. one that fails like an
  /// ad-hoc signed macOS build does).
  @visibleForTesting
  Persistence.withStore(SharedPreferences prefs, SecretStore store) : this._(prefs, store: store);

  static Future<Persistence> open() async {
    final p = Persistence._(await SharedPreferences.getInstance());
    await p._removeLegacyFallbacks();
    return p;
  }

  /// Deletes any plain-text secret copies left by older upstream builds.
  Future<void> _removeLegacyFallbacks() async {
    final legacy = _prefs.getKeys().where((k) => k.startsWith('fallback.')).toList();
    for (final key in legacy) {
      await _prefs.remove(key);
    }
  }

  /// In-memory storage for demo mode: nothing is read from or written to the
  /// real preferences or the system secure storage.
  static Future<Persistence> openDemo() async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    return Persistence._(await SharedPreferences.getInstance(), useSecureStorage: false);
  }

  final SharedPreferences _prefs;
  final bool useSecureStorage;
  final SecretStore _store;

  static const _settingsKey = 'tokenbar.settings';
  static const _accountsKey = 'tokenbar.accounts';
  static const _snapshotsKey = 'tokenbar.snapshots';
  static const _notifyStateKey = 'tokenbar.notifyState';
  static const _trayAccountOrderKey = 'tokenbar.trayAccountOrder';
  static const _serverTokenKey = 'tokenbar.serverToken';
  static const _webdavPasswordKey = 'tokenbar.webdavPassword';
  static const _envKey = 'tokenbar.env';
  static String _secretKey(String accountId) => 'tokenbar.secret.$accountId';

  /// Reads a secret from the system secure store only. Legacy plain-text
  /// `fallback.<key>` entries are deleted, never read or written.
  Future<String?> _readSecret(String key) async {
    final legacyKey = 'fallback.$key';
    if (_prefs.containsKey(legacyKey)) {
      await _prefs.remove(legacyKey);
    }
    if (!useSecureStorage) return null;
    try {
      return await _store.read(key);
    } catch (e) {
      // Secure storage can be unavailable (e.g. Linux without libsecret);
      // the account will show as needing its key again.
      debugPrint('secure storage read failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> _writeSecret(String key, String? value) async {
    final legacyKey = 'fallback.$key';
    // Clean up any plain-text copy left by older builds.
    if (_prefs.containsKey(legacyKey)) {
      await _prefs.remove(legacyKey);
    }
    final empty = value == null || value.isEmpty;
    if (!useSecureStorage) return;
    if (empty) {
      try {
        await _store.delete(key);
      } catch (e) {
        debugPrint('secure storage delete failed: ${e.runtimeType}');
      }
      return;
    }
    try {
      await _store.write(key, value);
      // A write can "succeed" without persisting (or throw on some platforms);
      // only trust it when it reads back identically.
      if (await _store.read(key) != value) {
        throw StateError('secure storage did not persist the value');
      }
    } catch (e) {
      // Never fall back to plain text. The secret stays in memory for this
      // session only and has to be re-entered after the app restarts.
      debugPrint('secure storage write failed; secret not persisted: ${e.runtimeType}');
    }
  }

  Future<AppSettings> loadSettings() async {
    final raw = _prefs.getString(_settingsKey);
    final token = await _readSecret(_serverTokenKey) ?? '';
    if (raw == null) return AppSettings.defaults().copyWith(serverToken: token);
    return AppSettings.fromJson(jsonDecode(raw) as Map<String, Object?>, token: token);
  }

  Future<void> saveSettings(AppSettings s) async {
    await _prefs.setString(_settingsKey, jsonEncode(s.toJson()));
    await _writeSecret(_serverTokenKey, s.serverToken);
  }

  /// WebDAV password from the system secure store (never in shared_preferences
  /// and never inside a backup file).
  Future<String?> loadWebdavPassword() => _readSecret(_webdavPasswordKey);

  /// Stores the WebDAV password; an empty or null value removes it.
  Future<void> saveWebdavPassword(String? password) =>
      _writeSecret(_webdavPasswordKey, (password == null || password.isEmpty) ? null : password);

  Future<List<AccountConfig>> loadAccounts() async {
    final raw = _prefs.getString(_accountsKey);
    if (raw == null) return [];
    final list = (jsonDecode(raw) as List).cast<Map<String, Object?>>();
    final accounts = <AccountConfig>[];
    for (final json in list) {
      // Never trust a secret embedded in legacy JSON; only the secure store is valid.
      final account = AccountConfig.fromJson(json).copyWith(clearSecret: true);
      final supported = ProviderRegistry.instance.byId(account.providerId) != null;
      final secret = account.sourceType == SourceType.apiKey && supported
          ? await _readSecret(_secretKey(account.id))
          : null;
      accounts.add(secret == null ? account : account.copyWith(secret: secret));
    }
    return accounts;
  }

  Future<void> saveAccounts(List<AccountConfig> accounts) async {
    await _prefs.setString(_accountsKey, jsonEncode(accounts.map((a) => a.toJson()).toList()));
    for (final a in accounts) {
      if (a.sourceType == SourceType.apiKey) {
        await _writeSecret(_secretKey(a.id), a.secret);
      }
    }
  }

  Future<void> deleteAccountSecret(String accountId) => _writeSecret(_secretKey(accountId), null);

  /// User-configured environment variables for CLI providers. Stored in the
  /// secure store as JSON; never written to shared_preferences or logs.
  Future<Map<String, String>> loadEnvVars() async {
    final raw = await _readSecret(_envKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveEnvVars(Map<String, String> vars) async {
    final cleaned = <String, String>{
      for (final e in vars.entries)
        if (e.key.trim().isNotEmpty) e.key.trim(): e.value,
    };
    if (cleaned.isEmpty) {
      try {
        await _store.delete(_envKey);
      } catch (_) {}
      return;
    }
    await _writeSecret(_envKey, jsonEncode(cleaned));
  }

  List<String> loadTrayAccountOrder() => _prefs.getStringList(_trayAccountOrderKey) ?? const [];

  Future<void> saveTrayAccountOrder(List<String> order) =>
      _prefs.setStringList(_trayAccountOrderKey, order);

  /// Last snapshots, so the UI shows data instantly on launch.
  List<UsageSnapshot> loadCachedSnapshots() {
    final raw = _prefs.getString(_snapshotsKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => UsageSnapshot.fromJson((e as Map).cast<String, Object?>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCachedSnapshots(List<UsageSnapshot> snapshots) =>
      _prefs.setString(_snapshotsKey, jsonEncode(snapshots.map((s) => s.toJson()).toList()));

  Map<String, Object?> loadNotifyState() {
    final raw = _prefs.getString(_notifyStateKey);
    return raw == null ? {} : (jsonDecode(raw) as Map).cast<String, Object?>();
  }

  Future<void> saveNotifyState(Map<String, Object?> state) =>
      _prefs.setString(_notifyStateKey, jsonEncode(state));
}
