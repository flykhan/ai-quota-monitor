import '../../models/account.dart';
import '../../models/credits.dart';
import '../../models/rate_window.dart';
import '../../models/usage_snapshot.dart';
import '../../util/json_utils.dart';
import '../common.dart';
import '../fields.dart';
import '../http_support.dart';
import '../provider.dart';

/// MiniMax M Plan quota.
///
/// Primary path is the documented `GET /backend/account/token_plan/remains_percent`
/// (percentage strings + `*_total_percent`). The legacy `/v1/token_plan/remains`
/// endpoint is only used as a fallback for non-auth failures; auth errors are
/// never retried there because the result would be the same.
class MiniMaxPlanProvider extends UsageProvider {
  @override
  String get id => 'minimax-plan';

  @override
  String get displayName => 'MiniMax M Plan';

  @override
  int get brandColor => 0xFFFE603C;

  @override
  List<SourceType> get supportedSources => const [SourceType.apiKey];

  @override
  String get setupHint =>
      'M Plan 订阅 Key（platform.minimax.cn 控制台）。查询 5 小时 / 周额度；'
      '按量 API Key 不能查套餐额度，Admin Key 才能查账户余额。';

  @override
  List<ProviderField> get fields => const [
    ProviderField.apiKey(
      envVars: ['MINIMAX_API_KEY', 'MINIMAX_CODING_API_KEY'],
      hint: 'sk-cp-...',
      help: 'M Plan 订阅 Key；与按量 API Key 不通用',
    ),
    ProviderField(
      key: 'region',
      label: '区域',
      kind: FieldKind.choice,
      defaultValue: 'cn',
      choices: [
        FieldChoice('cn', '中国站 api.minimax.cn'),
        FieldChoice('global', '国际站 api.minimax.io'),
      ],
      envVars: ['MINIMAX_REGION'],
    ),
  ];

  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final values = FieldValues.of(this, account);
    final key = values[ProviderField.secretKey];
    if (key == null) {
      throw ProviderException('未填写 MiniMax 订阅 Key', hint: '在账户设置中填写 M Plan 订阅 Key');
    }
    final global = values['region'] == 'global';
    final host = global ? 'https://api.minimax.io' : 'https://api.minimax.cn';
    final headers = {'Authorization': 'Bearer ${bareToken(key)}'};

    Map<String, Object?>? mainJson;
    try {
      mainJson = await fetchJsonObject(
        ctx,
        displayName,
        Uri.parse('$host/backend/account/token_plan/remains_percent'),
        headers: headers,
        authHint: '检查 MiniMax 订阅 Key 与所选区域是否一致',
        timeout: const Duration(seconds: 20),
      );
    } on ProviderException catch (e) {
      // Only network failures and 5xx are worth retrying on the legacy
      // endpoint; 4xx (auth/permission/not-found) would fail the same way.
      final code = e.statusCode;
      if (code != null && code < 500) rethrow;
    }

    if (mainJson == null) {
      // Legacy fallback: only reached after a network/5xx failure.
      final legacy = await fetchJsonObject(
        ctx,
        displayName,
        Uri.parse('$host/v1/token_plan/remains'),
        headers: headers,
        authHint: '检查 MiniMax 订阅 Key 与所选区域是否一致',
        timeout: const Duration(seconds: 20),
      );
      return _snapshotFromLegacy(account, ctx, legacy);
    }
    return _snapshotFromMain(account, ctx, mainJson);
  }

  UsageSnapshot _snapshotFromMain(AccountConfig account, FetchContext ctx, Map<String, Object?> json) {
    final code = asInt(asMap(json['base_resp'])?['status_code']);
    if (code != null && code != 0) {
      throw _businessError(code, asString(asMap(json['base_resp'])?['status_msg']));
    }
    final items = _items(json);
    final windows = <RateWindow>[];
    final exhausted = <String>[];
    for (final item in items) {
      final name = asString(item['model_name']) ?? 'general';
      final suffix = name == 'general' ? '' : '-$name';
      final tag = name == 'general' ? '' : ' · $name';
      final interval = _lane(item, ctx.now(), prefix: 'interval', suffix: suffix, tag: tag, legacy: false);
      final weekly = _lane(item, ctx.now(), prefix: 'weekly', suffix: suffix, tag: tag, legacy: false);
      for (final entry in [('5 小时', interval), ('每周', weekly)]) {
        final w = entry.$2;
        if (w == null) continue;
        windows.add(w);
        if (_status(item, entry.$1 == '5 小时' ? 'interval' : 'weekly') == 2) {
          exhausted.add(entry.$1);
        }
      }
    }
    if (windows.isEmpty) {
      throw ProviderException('MiniMax 返回数据中没有套餐额度', hint: '确认使用的是 M Plan 订阅 Key');
    }
    return snapshot(
      account,
      ctx,
      source: 'api-key',
      windows: windows,
      extras: {
        '模型': items.map((i) => asString(i['model_name']) ?? 'general').join('、'),
        if (exhausted.isNotEmpty) '状态': '${exhausted.join('、')}额度已用尽，等待窗口重置',
      },
    );
  }

  UsageSnapshot _snapshotFromLegacy(
    AccountConfig account,
    FetchContext ctx,
    Map<String, Object?> json,
  ) {
    final code = asInt(asMap(json['base_resp'])?['status_code']);
    if (code != null && code != 0) {
      throw _businessError(code, asString(asMap(json['base_resp'])?['status_msg']));
    }
    final items = _items(json);
    final windows = <RateWindow>[];
    for (final item in items) {
      final name = asString(item['model_name']) ?? 'general';
      final suffix = name == 'general' ? '' : '-$name';
      final tag = name == 'general' ? '' : ' · $name';
      for (final prefix in ['interval', 'weekly']) {
        final w = _lane(item, ctx.now(), prefix: prefix, suffix: suffix, tag: tag, legacy: true);
        if (w != null) windows.add(w);
      }
    }
    if (windows.isEmpty) {
      throw ProviderException('MiniMax 返回数据中没有套餐额度', hint: '确认使用的是 M Plan 订阅 Key');
    }
    return snapshot(
      account,
      ctx,
      source: 'legacy',
      windows: windows,
      extras: {'口径': '兼容旧端点（百分比精度较低）'},
    );
  }

  List<Map<String, Object?>> _items(Map<String, Object?> json) {
    final raw = asList(json['model_remains']);
    if (raw == null || raw.isEmpty) {
      throw ProviderException('MiniMax 返回数据缺少 model_remains', hint: '稍后重试或检查 Key 类型');
    }
    return raw.map(asMap).whereType<Map<String, Object?>>().toList();
  }

  RateWindow? _lane(
    Map<String, Object?> item,
    DateTime now, {
    required String prefix,
    required String suffix,
    required String tag,
    required bool legacy,
  }) {
    final status = _status(item, prefix);
    if (status == 3) return null; // no such limit -> hide, never show 0%
    final used = _usedPercent(item, prefix, legacy: legacy);
    if (used == null) return null;

    final startKey = prefix == 'interval' ? 'start_time' : 'weekly_start_time';
    final endKey = prefix == 'interval' ? 'end_time' : 'weekly_end_time';
    final remainsKey = prefix == 'interval' ? 'remains_time' : 'weekly_remains_time';
    final start = _epochMs(item[startKey]);
    final end = _epochMs(item[endKey]);
    final remains = _epochMs(item[remainsKey]);

    DateTime? resetsAt;
    if (end != null) {
      final at = DateTime.fromMillisecondsSinceEpoch(end, isUtc: true);
      if (at.isAfter(now.toUtc())) resetsAt = at;
    }
    if (resetsAt == null && remains != null && remains > 0) {
      resetsAt = now.toUtc().add(Duration(milliseconds: remains));
    }
    final minutes = (start != null && end != null)
        ? (end - start) ~/ 60000
        : (prefix == 'interval' ? 300 : 10080);

    return quotaWindow(
      prefix == 'interval' ? 'session$suffix' : 'weekly$suffix',
      '${prefix == 'interval' ? '5 小时' : '每周'}$tag',
      usedPercent: used,
      resetsAt: resetsAt,
      windowMinutes: minutes > 0 ? minutes : null,
    );
  }

  int? _status(Map<String, Object?> item, String prefix) =>
      asInt(item['current_${prefix}_status']);

  double? _usedPercent(Map<String, Object?> item, String prefix, {required bool legacy}) {
    if (!legacy) {
      final used = _percent(item['current_${prefix}_used_percent']);
      if (used != null) {
        final total = _percent(item['current_${prefix}_total_percent']);
        final ratio = (total != null && total > 0) ? used / total * 100 : used;
        return ratio.clamp(0, 100).toDouble();
      }
    }
    final remaining = _percent(item['current_${prefix}_remaining_percent']);
    if (remaining != null) return (100 - remaining).clamp(0, 100).toDouble();
    return null;
  }

  double? _percent(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    final text = value.toString().replaceAll('%', '').trim();
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  int? _epochMs(Object? value) {
    final n = value is num ? value.toDouble() : double.tryParse('$value');
    if (n == null || n <= 0) return null;
    return (n > 1e12 ? n : n * 1000).round();
  }

  ProviderException _businessError(int code, String? message) {
    final msg = (message == null || message.isEmpty) ? '错误码 $code' : '$message（$code）';
    return switch (code) {
      1004 || 1016 || 2049 || 2057 => ProviderException(
        'MiniMax 拒绝了凭证：$msg',
        hint: '确认是 M Plan 订阅 Key，且与所选区域匹配',
        statusCode: 401,
      ),
      1002 || 2062 => ProviderException('MiniMax 请求过于频繁：$msg', hint: '稍后再试', statusCode: 429),
      1003 => ProviderException('MiniMax Key 无权限：$msg', hint: '检查 Key 的 GroupId / 权限'),
      2056 || 2067 || 2053 => ProviderException('MiniMax 套餐额度已用完：$msg', hint: '等待窗口重置或充值'),
      _ => ProviderException('MiniMax 接口错误：$msg'),
    };
  }
}
