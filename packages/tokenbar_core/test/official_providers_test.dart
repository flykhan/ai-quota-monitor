import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Runs [providerId] against canned responses keyed by URL path substring.
Future<(UsageSnapshot, List<http.Request>)> _run(
  String providerId,
  Map<String, Object> routes, {
  String? secret = 'test-key',
  Map<String, String> options = const {},
  DateTime? now,
}) async {
  final requests = <http.Request>[];
  final client = MockClient((r) async {
    requests.add(r);
    for (final e in routes.entries) {
      if (r.url.toString().contains(e.key)) {
        final v = e.value;
        return v is int
            ? http.Response('{}', v)
            : http.Response.bytes(utf8.encode(v as String), 200);
      }
    }
    return http.Response('not found', 404);
  });
  final provider = ProviderRegistry.instance.byId(providerId)!;
  final account = AccountConfig(
    id: 'a',
    providerId: providerId,
    label: providerId,
    sourceType: SourceType.apiKey,
    secret: secret,
    options: options,
  );
  final s = await provider.fetchSafely(
    account,
    FetchContext(client: client, clock: () => now ?? DateTime.utc(2026, 10, 20, 12)),
  );
  return (s, requests);
}

Credits _credit(UsageSnapshot s, String id) => s.credits.firstWhere((c) => c.id == id);

void main() {
  test('registry exposes only the supported providers', () {
    expect(ProviderRegistry.instance.all.map((p) => p.id).toSet(), {
      'deepseek',
      'moonshot',
      'openrouter',
      'minimax-plan',
      'volc-ark-plan',
      'aliyun-token-plan',
      'longcat',
    });
    for (final removed in ['claude', 'codex', 'cursor', 'zai', 'gemini', 'copilot']) {
      expect(ProviderRegistry.instance.byId(removed), isNull, reason: removed);
    }
  });

  group('DeepSeek', () {
    test('reads the official balance endpoint and keeps paid/granted split', () async {
      final (s, req) = await _run('deepseek', {
        '/user/balance': _fixture('deepseek_balance_usd.json'),
      });
      expect(s.error, isNull);
      expect(req.single.method, 'GET');
      expect(req.single.url.toString(), 'https://api.deepseek.com/user/balance');
      expect(req.single.headers['Authorization'], 'Bearer test-key');
      expect(_credit(s, 'deepseek-balance').balance, 50);
      expect(_credit(s, 'deepseek-balance').currency, 'USD');
      expect(_credit(s, 'deepseek-paid').balance, 40);
      expect(_credit(s, 'deepseek-granted').balance, 10);
      expect(s.extras, isEmpty);
    });

    test('keeps every currency and prefers a funded currency for status', () async {
      final (s, _) = await _run('deepseek', {
        '/user/balance': _fixture('deepseek_balance_cny_over_empty_usd.json'),
      });
      expect(s.error, isNull);
      expect(_credit(s, 'deepseek-balance-USD').balance, 0);
      expect(_credit(s, 'deepseek-balance-CNY').balance, 100);
      expect(_credit(s, 'deepseek-balance-CNY').currency, 'CNY');
      expect(s.extras['状态'], isNull);
    });

    test('missing balance_infos is an error, not a zero balance', () async {
      final (s, _) = await _run('deepseek', {'/user/balance': '{}'});
      expect(s.error, isNotNull);
      expect(s.credits, isEmpty);
    });

    test('401 from the API surfaces an error snapshot', () async {
      final (s, _) = await _run('deepseek', {'/user/balance': 401});
      expect(s.error, isNotNull);
      expect(s.credits, isEmpty);
    });

    test('empty balance_infos, malformed entries and duplicate currencies are errors', () async {
      final cases = <String, String>{
        'empty list': '{"is_available":true,"balance_infos":[]}',
        'non-list': '{"is_available":true,"balance_infos":{}}',
        'entry not an object': '{"is_available":true,"balance_infos":[1]}',
        'missing currency': '{"is_available":true,"balance_infos":[{"total_balance":"1.00"}]}',
        'missing total': '{"is_available":true,"balance_infos":[{"currency":"CNY"}]}',
        'bad total':
            '{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"abc"}]}',
        'bad optional amount': '{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"1","granted_balance":"x"}]}',
        'duplicate currency': '{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"1"},{"currency":"cny","total_balance":"2"}]}',
      };
      for (final entry in cases.entries) {
        final (s, _) = await _run('deepseek', {'/user/balance': entry.value});
        expect(s.error, isNotNull, reason: entry.key);
        expect(s.credits, isEmpty, reason: entry.key);
      }
    });

    test('is_available false is surfaced; a missing flag leaves status unknown', () async {
      final (unavailable, _) = await _run('deepseek', {
        '/user/balance':
            '{"is_available":false,"balance_infos":[{"currency":"CNY","total_balance":"10.00"}]}',
      });
      expect(unavailable.error, isNull);
      expect(unavailable.extras['状态'], '余额暂不可用于 API 调用');

      final (unknown, _) = await _run('deepseek', {
        '/user/balance': '{"balance_infos":[{"currency":"CNY","total_balance":"10.00"}]}',
      });
      expect(unknown.error, isNull);
      expect(unknown.extras['状态'], isNull);
    });

    test('negative balance is reported as zero/needs top-up', () async {
      final (s, _) = await _run('deepseek', {
        '/user/balance':
            '{"is_available":false,"balance_infos":[{"currency":"CNY","total_balance":"-1.25"}]}',
      });
      expect(s.error, isNull);
      expect(_credit(s, 'deepseek-balance').balance, -1.25);
      expect(s.extras['状态'], contains('充值'));
    });
  });

  group('core safety', () {
    test('FetchContext defaults all optional credential sources to off', () {
      final ctx = FetchContext();
      expect(ctx.allowCliFallback, isFalse);
      expect(ctx.allowClaudeTokenRefresh, isFalse);
      expect(ctx.browserCookies, isNull);
    });

    test('SecretBundle handles single and multiple fields', () {
      expect(SecretBundle.encode({'secret': 'abc'}), 'abc');
      final both = SecretBundle.encode({'secret': 'abc', 'other': 'xyz'})!;
      expect(SecretBundle.decode(both), {'secret': 'abc', 'other': 'xyz'});
      expect(SecretBundle.decode('{not json'), {'secret': '{not json'});
    });

    test('fetchSafely redacts raw and bundled secrets from error text', () async {
      final provider = _LeakyProvider();
      final raw = await provider.fetchSafely(
        AccountConfig(
          id: 'a',
          providerId: 'leaky',
          label: 'leaky',
          sourceType: SourceType.apiKey,
          secret: 'sk-raw-secret',
        ),
        FetchContext(clock: () => DateTime.utc(2026, 10, 20)),
      );
      expect(raw.error, contains('***'));
      expect(raw.error, isNot(contains('sk-raw-secret')));

      final bundled = await provider.fetchSafely(
        AccountConfig(
          id: 'b',
          providerId: 'leaky',
          label: 'leaky',
          sourceType: SourceType.apiKey,
          secret: SecretBundle.encode({'secret': 'sk-one', 'other': 'sk-two'}),
        ),
        FetchContext(clock: () => DateTime.utc(2026, 10, 20)),
      );
      expect(bundled.error, isNot(contains('sk-one')));
      expect(bundled.error, isNot(contains('sk-two')));
    });
  });

  group('Moonshot / Kimi', () {
    test('China site returns CNY balances and a deficit extra', () async {
      final (s, req) = await _run(
        'moonshot',
        {'/v1/users/me/balance': _fixture('moonshot_balance_deficit.json')},
        options: {'region': 'china'},
      );
      expect(s.error, isNull);
      expect(req.single.url.host, 'api.moonshot.cn');
      expect(_credit(s, 'moonshot-balance').currency, 'CNY');
      expect(_credit(s, 'moonshot-balance').balance, 50);
      expect(_credit(s, 'moonshot-cash').balance, -0.42);
      expect(_credit(s, 'moonshot-voucher').balance, 50);
      expect(s.extras['欠费'], '¥0.42');
    });

    test('international site uses USD and api.moonshot.ai', () async {
      final (s, req) = await _run(
        'moonshot',
        {'/v1/users/me/balance': _fixture('moonshot_balance.json')},
        options: {'region': 'international'},
      );
      expect(s.error, isNull);
      expect(req.single.url.host, 'api.moonshot.ai');
      expect(_credit(s, 'moonshot-balance').currency, 'USD');
    });

    test('business error code becomes an error snapshot', () async {
      final (s, _) = await _run('moonshot', {
        '/v1/users/me/balance': '{"code":1001,"status":false,"scode":"0x1"}',
      });
      expect(s.error, contains('Moonshot 接口错误'));
    });
  });

  group('OpenRouter', () {
    test('reads credits and key limit together', () async {
      final (s, req) = await _run('openrouter', {
        '/api/v1/credits': _fixture('openrouter_credits.json'),
        '/api/v1/key': '{"data":{"limit":10,"limit_remaining":4,"usage":6,"usage_monthly":6,"is_management_key":false}}',
      });
      expect(s.error, isNull);
      expect(req, hasLength(2));
      expect(req.every((r) => r.url.host == 'openrouter.ai'), isTrue);
      expect(req.every((r) => r.headers['Authorization'] == 'Bearer test-key'), isTrue);
      expect(_credit(s, 'openrouter-balance').balance, 60);
      expect(_credit(s, 'openrouter-balance').currency, 'USD');
      expect(s.windows.single.id, 'openrouter-key');
      expect(s.windows.single.usedPercent, 60);
    });

    test('falls back to key-only data when credits is forbidden', () async {
      final (s, _) = await _run('openrouter', {
        '/api/v1/credits': 403,
        '/api/v1/key': '{"data":{"limit":null,"limit_remaining":null,"usage":2.5,"usage_monthly":2.5,"is_management_key":false}}',
      });
      expect(s.error, isNull);
      expect(s.credits.any((c) => c.id == 'openrouter-balance'), isFalse);
      expect(_credit(s, 'openrouter-spend').used, 2.5);
    });

    test('both endpoints failing produces an error snapshot', () async {
      final (s, _) = await _run('openrouter', {'/api/v1/credits': 401, '/api/v1/key': 401});
      expect(s.error, isNotNull);
      expect(s.credits, isEmpty);
    });
  });
}

class _LeakyProvider extends UsageProvider {
  @override
  String get id => 'leaky';
  @override
  String get displayName => 'Leaky';
  @override
  int get brandColor => 0;
  @override
  List<SourceType> get supportedSources => const [SourceType.apiKey];
  @override
  String get setupHint => '';
  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final secret = account.secret ?? '';
    throw ProviderException('upstream echoed $secret');
  }
}
