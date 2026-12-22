import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

Future<(UsageSnapshot, List<http.Request>)> _run(
  Map<String, Object> routes, {
  String? secret = 'passport_token=test; uid=1',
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
  final provider = ProviderRegistry.instance.byId('longcat')!;
  final s = await provider.fetchSafely(
    AccountConfig(
      id: 'a',
      providerId: 'longcat',
      label: 'longcat',
      sourceType: SourceType.apiKey,
      secret: secret,
    ),
    FetchContext(client: client, clock: () => DateTime.utc(2026, 12, 22, 12)),
  );
  return (s, requests);
}

RateWindow _window(UsageSnapshot s, String id) => s.windows.firstWhere((w) => w.id == id);

void main() {
  const me = '{"code":0,"data":{"name":"test-user"}}';
  const summary =
      '{"code":0,"data":{"currentLot":{"status":"ACTIVE","totalToken":50000000,"consumedToken":1212576}}}';
  const fuel =
      '{"code":0,"data":{"totalQuota":10000000,"list":[{"availableToken":4000000,"expireTime":1798540800000}]}}';

  test('parses token pack and fuel pack from the console session', () async {
    final (s, req) = await _run({
      '/api/v1/user-current': me,
      '/api/pay/quota/metering/token-packs/summary': summary,
      '/api/lc-platform/v1/pending-fuel-packages': fuel,
    });
    expect(s.error, isNull);
    expect(s.source, 'web');
    expect(s.extras['账号'], 'test-user');
    expect(s.windows.map((w) => w.id), ['longcat-token-pack', 'longcat-fuel-pack']);
    expect(_window(s, 'longcat-token-pack').usedPercent, closeTo(2.425152, 0.0001));
    expect(_window(s, 'longcat-fuel-pack').usedPercent, 60);
    expect(_window(s, 'longcat-fuel-pack').resetsAt, DateTime.fromMillisecondsSinceEpoch(1798540800000, isUtc: true));
    expect(s.credits.single.id, 'longcat-fuel-balance');
    expect(s.credits.single.balance, 4000000);
    expect(s.credits.single.limit, 10000000);

    // Every request carries the cookie and the console headers.
    expect(req, hasLength(3));
    expect(req.every((r) => r.headers['Cookie'] == 'passport_token=test; uid=1'), isTrue);
    expect(req.every((r) => r.headers['x-requested-with'] == 'XMLHttpRequest'), isTrue);
    expect(req[1].method, 'POST');
  });

  test('falls back to tokenUsage when the summary is unavailable', () async {
    final (s, _) = await _run({
      '/api/v1/user-current': me,
      '/api/pay/quota/metering/token-packs/summary': 404,
      '/api/lc-platform/v1/tokenUsage':
          '{"code":0,"data":{"usage":{"totalToken":1000,"usedToken":250,"availableToken":750}}}',
    });
    expect(s.error, isNull);
    expect(_window(s, 'longcat-token-pack').usedPercent, 25);
  });

  test('an expired session is reported as such', () async {
    final (s, _) = await _run({
      '/api/v1/user-current': '{"code":401,"message":"用户未登录"}',
    });
    expect(s.error, contains('会话已失效'));
    expect(s.errorHint, contains('Cookie'));
  });

  test('a missing cookie is rejected before any request', () async {
    final (s, req) = await _run({'/api/v1/user-current': me}, secret: null);
    expect(s.error, contains('未填写 LongCat Cookie'));
    expect(req, isEmpty);
  });

  test('a non-active lot falls back to tokenUsage', () async {
    final (s, _) = await _run({
      '/api/v1/user-current': me,
      '/api/pay/quota/metering/token-packs/summary':
          '{"code":0,"data":{"currentLot":{"status":"EXPIRED","totalToken":0,"consumedToken":0}}}',
      '/api/lc-platform/v1/tokenUsage':
          '{"code":0,"data":{"usage":{"totalToken":2000,"usedToken":500,"availableToken":1500}}}',
    });
    expect(s.error, isNull);
    expect(_window(s, 'longcat-token-pack').usedPercent, 25);
  });
}
