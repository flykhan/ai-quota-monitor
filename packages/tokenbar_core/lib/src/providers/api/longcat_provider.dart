import '../../models/account.dart';
import '../../models/credits.dart';
import '../../models/rate_window.dart';
import '../../models/usage_snapshot.dart';
import '../../util/json_utils.dart';
import '../common.dart';
import '../fields.dart';
import '../http_support.dart';
import '../provider.dart';

/// LongCat quota, read from an authenticated `longcat.chat` web session.
///
/// LongCat has no official API-key balance endpoint: the API key only works for
/// inference. Quota lives in the console, so the user pastes the Cookie header
/// of a signed-in browser session (read-only, never stored outside the secure
/// store). This is a non-official interface and may change without notice.
class LongCatProvider extends UsageProvider {
  @override
  String get id => 'longcat';

  @override
  String get displayName => 'LongCat';

  @override
  int get brandColor => 0xFF00A854;

  @override
  List<SourceType> get supportedSources => const [SourceType.apiKey];

  @override
  String get setupHint =>
      '在 longcat.chat 登录后，从 DevTools → Network → 任一 /api/ 请求的 Request Headers 复制 Cookie，'
      '整条粘贴到这里。API Key 不能查询配额（非官方接口）。';

  @override
  List<ProviderField> get fields => const [
    ProviderField.cookie(
      label: 'longcat.chat Cookie',
      envVars: ['LONGCAT_COOKIE', 'LONGCAT_MANUAL_COOKIE'],
      help: '登录 longcat.chat 后，DevTools → Network → 任一 /api/ 请求 → Request Headers → Cookie，整条复制',
    ),
  ];

  static const _host = 'https://longcat.chat';

  static const _baseHeaders = {
    'Accept': 'application/json, text/plain, */*',
    'Origin': _host,
    'Referer': '$_host/platform/usage',
    'x-requested-with': 'XMLHttpRequest',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    'User-Agent':
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36',
  };

  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final raw = FieldValues.of(this, account)[ProviderField.secretKey];
    if (raw == null) {
      throw ProviderException('未填写 LongCat Cookie', hint: '在 longcat.chat 登录后复制 Cookie');
    }
    final cookie = normalizeCookieHeader(raw);
    if (cookie.isEmpty) {
      throw ProviderException('LongCat Cookie 为空', hint: '重新复制整条 Cookie 请求头');
    }
    final headers = {..._baseHeaders, 'Cookie': cookie};

    // 1) Validate the session. The response contains token/phone: never log it.
    final me = await _envelope(ctx, 'GET', '/api/v1/user-current', headers: headers);
    final accountName = asString(me['name']) ?? asString(me['nickName']);

    // 2) Primary path: token-pack summary (best-effort; some cookies are not
    //    scoped to /api/pay/*).
    Map<String, Object?>? summary;
    try {
      summary = await _envelope(
        ctx,
        'POST',
        '/api/pay/quota/metering/token-packs/summary',
        headers: headers,
        body: const <String, Object?>{},
      );
    } on ProviderException {
      summary = null;
    }

    // 3) Active lot, else fall back to tokenUsage.
    double? total;
    double? used;
    final lot = asMap(summary?['currentLot']);
    final lotStatus = (asString(lot?['status']) ?? '').toUpperCase();
    final lotTotal = asDouble(lot?['totalToken']);
    if (lot != null && lotStatus == 'ACTIVE' && lotTotal != null && lotTotal > 0) {
      total = lotTotal;
      used = asDouble(lot['consumedToken']) ?? 0;
    } else {
      final usageResp = await _envelope(ctx, 'GET', '/api/lc-platform/v1/tokenUsage', headers: headers);
      final usage = asMap(usageResp['usage']) ?? usageResp;
      total = asDouble(usage['totalToken']);
      if (total == null) {
        throw ProviderException('LongCat 用量数据缺少 totalToken', hint: '会话可能已过期，重新复制 Cookie');
      }
      used = asDouble(usage['usedToken']) ?? total - (asDouble(usage['availableToken']) ?? total);
    }

    // 4) Fuel packages (best-effort).
    Map<String, Object?>? fuel;
    try {
      fuel = await _envelope(ctx, 'GET', '/api/lc-platform/v1/pending-fuel-packages', headers: headers);
    } on ProviderException {
      fuel = null;
    }
    final fuelTotal = asDouble(fuel?['totalQuota']);
    var fuelRemaining = 0.0;
    var sawRemaining = false;
    DateTime? nearestExpiry;
    for (final rawPack in (asList(fuel?['list']) ?? const [])) {
      final pack = asMap(rawPack);
      if (pack == null) continue;
      final available = asDouble(pack['availableToken']);
      if (available != null) {
        fuelRemaining += available;
        sawRemaining = true;
      }
      final expiry = parseFlexibleDate(pack['expireTime']);
      if (expiry != null && (nearestExpiry == null || expiry.isBefore(nearestExpiry))) {
        nearestExpiry = expiry;
      }
    }
    if (!sawRemaining) fuelRemaining = fuelTotal ?? 0;

    // 5) Map to the unified model.
    final windows = <RateWindow>[];
    if (total != null && total > 0) {
      final u = (used ?? 0).clamp(0, double.infinity).toDouble();
      windows.add(
        quotaWindow('longcat-token-pack', '资源包', usedPercent: pct(u, total)),
      );
    }
    if (fuelTotal != null && fuelTotal > 0) {
      final fu = (fuelTotal - fuelRemaining).clamp(0, double.infinity).toDouble();
      windows.add(
        quotaWindow(
          'longcat-fuel-pack',
          '加油包',
          usedPercent: pct(fu, fuelTotal),
          resetsAt: nearestExpiry,
        ),
      );
    }
    if (windows.isEmpty) {
      throw ProviderException('LongCat 没有可用的配额数据', hint: '确认账号有资源包或加油包');
    }

    final credits = <Credits>[
      if (fuelTotal != null && fuelTotal > 0)
        Credits(
          id: 'longcat-fuel-balance',
          label: '加油包剩余',
          balance: fuelRemaining,
          limit: fuelTotal,
        ),
    ];

    return snapshot(
      account,
      ctx,
      source: 'web',
      windows: windows,
      credits: credits,
      extras: {
        if (accountName != null) '账号': accountName,
        if (total != null) '资源包': '${_fmt(used ?? 0)}/${_fmt(total)}',
        if (fuelTotal != null) '加油包': '${_fmt(fuelRemaining)}/${_fmt(fuelTotal)}',
      },
    );
  }

  static String _fmt(double v) =>
      v >= 10000 ? '${(v / 10000).toStringAsFixed(1)}万' : v.toStringAsFixed(0);

  /// Unwraps the Meituan envelope `{code, message|msg, data}`.
  /// `code` 0/200 = success; 401/403 = expired session.
  Future<Map<String, Object?>> _envelope(
    FetchContext ctx,
    String method,
    String path, {
    required Map<String, String> headers,
    Object? body,
  }) async {
    final json = await fetchJsonObject(
      ctx,
      displayName,
      Uri.parse('$_host$path'),
      method: method,
      headers: headers,
      body: body,
      authHint: 'LongCat 会话已失效，请重新登录并复制 Cookie',
    );
    final code = asInt(json['code']);
    if (code != null) {
      if (code == 401 || code == 403) {
        throw ProviderException(
          'LongCat 会话已失效，请重新登录',
          hint: '在 longcat.chat 重新登录，DevTools 里复制新的 Cookie',
          statusCode: 401,
        );
      }
      if (code != 0 && code != 200) {
        throw ProviderException(
          'LongCat 接口错误 (code $code)',
          hint: asString(json['message']) ?? asString(json['msg']),
        );
      }
    }
    return asMap(json['data']) ?? json;
  }
}
