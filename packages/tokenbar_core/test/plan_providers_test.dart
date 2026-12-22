import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Runs [providerId] against canned responses keyed by URL substring.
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
    FetchContext(
      client: client,
      clock: () => now ?? DateTime.utc(2026, 12, 22, 12),
    ),
  );
  return (s, requests);
}

RateWindow _window(UsageSnapshot s, String id) => s.windows.firstWhere((w) => w.id == id);

void main() {
  group('MiniMax M Plan', () {
    test('parses the documented remains_percent response', () async {
      final (s, req) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent':
            _fixture('minimax_plan_remains_percent.json'),
      });
      expect(s.error, isNull);
      expect(req.single.url.toString(), 'https://api.minimax.cn/backend/account/token_plan/remains_percent');
      expect(req.single.headers['Authorization'], 'Bearer test-key');
      expect(s.source, 'api-key');
      expect(s.windows.map((w) => w.id), ['session', 'weekly']);

      final session = _window(s, 'session');
      expect(session.usedPercent, 0);
      expect(session.windowMinutes, 300);
      expect(session.resetsAt, DateTime.fromMillisecondsSinceEpoch(1797957833640, isUtc: true));

      final weekly = _window(s, 'weekly');
      expect(weekly.usedPercent, 100);
      expect(weekly.windowMinutes, 10080);
      expect(weekly.resetsAt, DateTime.fromMillisecondsSinceEpoch(1798094314521, isUtc: true));
      expect(s.extras['状态'], contains('每周'));
      expect(s.extras['模型'], 'general');
    });

    test('hides windows with status 3 (no such limit) and keeps status 2', () async {
      final (s, _) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent':
            _fixture('minimax_plan_remains_percent_multi.json'),
      });
      expect(s.error, isNull);
      // video has status 3 for both windows -> only general remains.
      expect(s.windows.map((w) => w.id), ['session', 'weekly']);
      expect(_window(s, 'session').usedPercent, 8);
      expect(_window(s, 'weekly').usedPercent, 19);
    });

    test('normalises used/total when total_percent > 100', () async {
      final (s, _) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent':
            _fixture('minimax_plan_remains_percent_boost.json'),
      });
      expect(s.error, isNull);
      expect(_window(s, 'session').usedPercent, 100); // 150/150
      expect(_window(s, 'weekly').usedPercent, closeTo(33.333, 0.01)); // 50/150
    });

    test('falls back to the legacy endpoint on a server error', () async {
      final (s, req) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent': 500,
        '/v1/token_plan/remains': _fixture('minimax_plan_legacy.json'),
      });
      expect(s.error, isNull);
      expect(req, hasLength(2));
      expect(s.source, 'legacy');
      expect(_window(s, 'session').usedPercent, 0); // remaining 100
      expect(_window(s, 'weekly').usedPercent, 100); // remaining 0
    });

    test('does not retry auth failures on the legacy endpoint', () async {
      final (s, req) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent':
            _fixture('minimax_plan_error_1016.json'),
        '/v1/token_plan/remains': _fixture('minimax_plan_legacy.json'),
      });
      expect(s.error, contains('MiniMax 拒绝了凭证'));
      expect(req, hasLength(1));
      expect(s.windows, isEmpty);
    });

    test('missing model_remains is an error', () async {
      final (s, _) = await _run('minimax-plan', {
        '/backend/account/token_plan/remains_percent': '{"base_resp":{"status_code":0}}',
      });
      expect(s.error, contains('model_remains'));
    });

    test('international region uses api.minimax.io', () async {
      final (s, req) = await _run(
        'minimax-plan',
        {'/backend/account/token_plan/remains_percent': _fixture('minimax_plan_remains_percent.json')},
        options: {'region': 'global'},
      );
      expect(s.error, isNull);
      expect(req.single.url.host, 'api.minimax.io');
    });
  });

  _volcTests();
  _aliyunTests();
}

class _FakeCli implements CliExecutor {
  _FakeCli(this.result);

  final CliResult result;
  final calls = <(String, List<String>)>[];
  final environments = <Map<String, String>?>[];

  @override
  Future<CliResult> run(
    String program,
    List<String> args, {
    Duration timeout = const Duration(seconds: 30),
    Map<String, String>? environment,
  }) async {
    calls.add((program, args));
    environments.add(environment);
    return result;
  }

  @override
  Future<String> selfTest() async => '';

  @override
  Future<String> checkUpdates() async => '';

  @override
  Future<String> upgradeAll() async => '';

  @override
  Future<CliResult> runShell(String command, {Duration timeout = const Duration(seconds: 120)}) async =>
      const CliResult(exitCode: 127, stdout: '', stderr: '');
}

Future<UsageSnapshot> _runCli(String providerId, CliResult result, {CliExecutor? cli}) async {
  final provider = ProviderRegistry.instance.byId(providerId)!;
  final account = AccountConfig(
    id: 'a',
    providerId: providerId,
    label: providerId,
    sourceType: SourceType.localCli,
  );
  return provider.fetchSafely(
    account,
    FetchContext(cli: cli ?? _FakeCli(result), clock: () => DateTime.utc(2026, 12, 22, 12)),
  );
}

const _arkJson = r'''
{
  "viewer": {"auth_method": "sso", "user_id": "<user_id>", "profile": "agent-plan_cn-beijing_personal", "region": "cn-beijing", "is_root": true},
  "items": [
    {
      "product": "agent-plan",
      "edition": "personal",
      "tier": "medium",
      "subscribed": true,
      "periods": [
        {"label": "5h", "used": 4077.11, "total": 10000, "percent": 40.7711, "reset_at": "2026-12-22T21:02:56+08:00"},
        {"label": "weekly", "used": 34999.1444, "total": 35000, "percent": 99.9975, "reset_at": "2026-12-28T00:00:00+08:00"},
        {"label": "monthly", "used": 34999.1444, "total": 100000, "percent": 34.9991, "reset_at": "2027-01-21T23:59:59+08:00"}
      ]
    }
  ]
}
''';

void _volcTests() {
  group('Volcengine Ark Plan (arkcli)', () {
    test('parses periods from arkcli usage plan', () async {
      final s = await _runCli('volc-ark-plan', CliResult(exitCode: 0, stdout: _arkJson, stderr: ''));
      expect(s.error, isNull);
      expect(s.source, 'cli');
      expect(s.plan, 'agent-plan personal medium');
      expect(s.windows.map((w) => w.id), ['ark-agent-5h', 'ark-agent-weekly', 'ark-agent-monthly']);
      expect(_window(s, 'ark-agent-5h').usedPercent, closeTo(40.7711, 0.001));
      expect(_window(s, 'ark-agent-5h').windowMinutes, 300);
      expect(_window(s, 'ark-agent-weekly').usedPercent, closeTo(99.9975, 0.001));
      expect(_window(s, 'ark-agent-monthly').windowMinutes, 43200);
      expect(_window(s, 'ark-agent-5h').resetsAt, DateTime.parse('2026-12-22T21:02:56+08:00'));
      expect(s.extras['身份'], contains('主账号'));
    });

    test('maps CodingPlan session to the 5-hour window', () async {
      const json = r'''
      {"items":[{"product":"coding-plan","edition":"personal","tier":"pro","subscribed":true,
        "periods":[{"label":"session","percent":12.5,"reset_at":"2026-12-22T21:02:56+08:00"}]}]}
      ''';
      final s = await _runCli('volc-ark-plan', const CliResult(exitCode: 0, stdout: json, stderr: ''));
      expect(s.error, isNull);
      expect(s.windows.single.id, 'ark-coding-session');
      expect(s.windows.single.label, '5 小时');
      expect(s.windows.single.usedPercent, 12.5);
    });

    test('passes AK/SK to the CLI when configured', () async {
      final cli = _FakeCli(const CliResult(exitCode: 0, stdout: _aliyunJson, stderr: ''));
      final provider = ProviderRegistry.instance.byId('aliyun-token-plan')!;
      final s = await provider.fetchSafely(
        AccountConfig(
          id: 'a',
          providerId: 'aliyun-token-plan',
          label: 'aliyun',
          sourceType: SourceType.apiKey,
          secret: SecretBundle.encode({'accessKeyId': 'ak-id', 'accessKeySecret': 'ak-secret'}),
        ),
        FetchContext(cli: cli, clock: () => DateTime.utc(2026, 12, 22, 12)),
      );
      expect(s.error, isNull);
      expect(cli.calls.single.$2, ['usage', 'token-plan', '--output', 'json']);
      expect(cli.environments.single, {
        'BAILIAN_ACCESS_KEY_ID': 'ak-id',
        'BAILIAN_ACCESS_KEY_SECRET': 'ak-secret',
      });
    });

    test('reports a missing CLI', () async {
      final s = await _runCli(
        'volc-ark-plan',
        const CliResult(exitCode: 127, stdout: '', stderr: 'arkcli: command not found'),
      );
      expect(s.error, contains('arkcli 执行失败'));
    });

    test('reports a login failure', () async {
      final s = await _runCli(
        'volc-ark-plan',
        const CliResult(exitCode: 1, stdout: '', stderr: 'please login first: arkcli auth login'),
      );
      expect(s.error, contains('arkcli 执行失败'));
      expect(s.errorHint, contains('arkcli auth login'));
    });

    test('reports no subscription', () async {
      final s = await _runCli(
        'volc-ark-plan',
        const CliResult(
          exitCode: 0,
          stdout: '{"items":[{"product":"agent-plan","subscribed":false,"periods":[]}]}',
          stderr: '',
        ),
      );
      expect(s.error, contains('没有已订阅'));
    });

    test('a bucket with an error is skipped even when subscribed', () async {
      final s = await _runCli(
        'volc-ark-plan',
        const CliResult(
          exitCode: 0,
          stdout: '{"items":[{"product":"agent-plan","subscribed":true,"error":"seat not found","periods":[]}]}',
          stderr: '',
        ),
      );
      expect(s.error, contains('seat not found'));
    });

    test('requires a CLI executor', () async {
      final provider = ProviderRegistry.instance.byId('volc-ark-plan')!;
      final s = await provider.fetchSafely(
        AccountConfig(
          id: 'a',
          providerId: 'volc-ark-plan',
          label: 'volc-ark-plan',
          sourceType: SourceType.localCli,
        ),
        FetchContext(cli: null, clock: () => DateTime.utc(2026, 12, 22, 12)),
      );
      expect(s.error, contains('无法运行 arkcli'));
    });
  });
}

const _aliyunJson = r'''
{
  "per5HourPercentage": 0.4,
  "per5HourResetTime": 1797942000000,
  "per7DayPercentage": 0.19,
  "per7DayResetTime": 1798540800000,
  "per1MonthPercentage": 0.1125,
  "per1MonthResetTime": 1798761600000,
  "hasQuotaData": true
}
''';

void _aliyunTests() {
  group('Alibaba Bailian Token Plan (bl)', () {
    test('parses personal token-plan windows', () async {
      final s = await _runCli('aliyun-token-plan', CliResult(exitCode: 0, stdout: _aliyunJson, stderr: ''));
      expect(s.error, isNull);
      expect(s.source, 'cli');
      expect(s.windows.map((w) => w.id), ['session', 'weekly', 'aliyun-monthly']);
      expect(_window(s, 'session').usedPercent, 40);
      expect(_window(s, 'session').windowMinutes, 300);
      expect(_window(s, 'session').resetsAt, DateTime.fromMillisecondsSinceEpoch(1797942000000, isUtc: true));
      expect(_window(s, 'weekly').usedPercent, 19);
      expect(_window(s, 'weekly').windowMinutes, 10080);
      expect(_window(s, 'aliyun-monthly').usedPercent, closeTo(11.25, 0.001));
      expect(_window(s, 'aliyun-monthly').windowMinutes, 43200);
    });

    test('reports a missing console session (exit 0 + JSON error)', () async {
      const json = r'''
      {"error":{"code":3,"message":"No console access token found.","hint":"Run `bl auth login --oauth`."}}
      ''';
      final s = await _runCli('aliyun-token-plan', const CliResult(exitCode: 0, stdout: json, stderr: ''));
      expect(s.error, contains('No console access token'));
      expect(s.errorHint, contains('bl auth login'));
    });

    test('reports no quota data', () async {
      final s = await _runCli('aliyun-token-plan', const CliResult(exitCode: 0, stdout: '{}', stderr: ''));
      expect(s.error, contains('没有 Token Plan 额度数据'));
    });

    test('reports a missing CLI', () async {
      final s = await _runCli(
        'aliyun-token-plan',
        const CliResult(exitCode: 127, stdout: '', stderr: 'bl: command not found'),
      );
      expect(s.error, contains('bl 执行失败'));
    });
  });
}
