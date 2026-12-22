import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:token_bar/services/persistence.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

/// In-memory [SecretStore] whose behaviour can mimic the broken ones.
class _FakeStore implements SecretStore {
  _FakeStore({this.failWrites = false, this.dropWrites = false});

  /// Like macOS -34018: writing throws, reading finds nothing (null).
  bool failWrites;

  /// Writing "succeeds" but nothing is stored.
  bool dropWrites;
  final data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('errSecMissingEntitlement (-34018)');
    if (!dropWrites) data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }
}

AccountConfig _account(String? secret) => AccountConfig(
  id: 'deepseek-1',
  providerId: 'deepseek',
  label: 'DeepSeek',
  sourceType: SourceType.apiKey,
  secret: secret,
);

Future<List<AccountConfig>> _reload(SharedPreferences prefs, SecretStore store) =>
    Persistence.withStore(prefs, store).loadAccounts();

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('secret lives in the secure store and leaves no plain-text copy', () async {
    final store = _FakeStore();
    await Persistence.withStore(prefs, store).saveAccounts([_account('sk-1')]);
    expect(store.data['tokenbar.secret.deepseek-1'], 'sk-1');
    expect(prefs.getKeys().where((k) => k.startsWith('fallback.')), isEmpty);
    expect(prefs.getString('tokenbar.accounts'), isNot(contains('sk-1')));
    expect((await _reload(prefs, store)).single.secret, 'sk-1');
  });

  test('never falls back to plain text when the secure store rejects writes', () async {
    final store = _FakeStore(failWrites: true);
    await Persistence.withStore(prefs, store).saveAccounts([_account('sk-1')]);

    expect(prefs.getKeys().where((k) => k.startsWith('fallback.')), isEmpty);
    expect(prefs.getString('tokenbar.accounts'), isNot(contains('sk-1')));
    expect((await _reload(prefs, store)).single.secret, isNull);
  });

  test('never falls back to plain text when the secure store silently drops writes', () async {
    final store = _FakeStore(dropWrites: true);
    await Persistence.withStore(prefs, store).saveAccounts([_account('sk-1')]);

    expect(prefs.getKeys().where((k) => k.startsWith('fallback.')), isEmpty);
    expect((await _reload(prefs, store)).single.secret, isNull);
  });

  test('legacy plain-text fallback entries are deleted, never read', () async {
    final store = _FakeStore();
    // Persist the account metadata without a secret, then plant a legacy copy.
    await Persistence.withStore(prefs, store).saveAccounts([_account(null)]);
    await prefs.setString('fallback.tokenbar.secret.deepseek-1', 'legacy-sk');
    final accounts = await _reload(prefs, store);

    expect(accounts.single.secret, isNull);
    expect(prefs.getString('fallback.tokenbar.secret.deepseek-1'), isNull);
    expect(store.data, isEmpty);
  });

  test('saving a new secret removes a legacy plain-text copy', () async {
    await prefs.setString('fallback.tokenbar.secret.deepseek-1', 'legacy-sk');
    final store = _FakeStore();
    await Persistence.withStore(prefs, store).saveAccounts([_account('sk-new')]);

    expect(store.data['tokenbar.secret.deepseek-1'], 'sk-new');
    expect(prefs.getString('fallback.tokenbar.secret.deepseek-1'), isNull);
  });

  test('deleting an account secret clears the secure store and legacy copy', () async {
    await prefs.setString('fallback.tokenbar.secret.deepseek-1', 'legacy-sk');
    final store = _FakeStore();
    final p = Persistence.withStore(prefs, store);
    await p.saveAccounts([_account('sk-1')]);
    await p.deleteAccountSecret('deepseek-1');

    expect(store.data, isEmpty);
    expect(prefs.getString('fallback.tokenbar.secret.deepseek-1'), isNull);
  });
}
