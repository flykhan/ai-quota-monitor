import 'dart:convert';

import '../../models/account.dart';
import '../../models/rate_window.dart';
import '../../models/usage_snapshot.dart';
import '../../util/json_utils.dart';
import '../cli.dart';
import '../common.dart';
import '../fields.dart';
import '../provider.dart';

/// Alibaba Bailian personal Token Plan quota, read through the official
/// `bl` (bailian-cli) CLI. Personal plans have no public OpenAPI; the CLI uses
/// a console session (`bl auth login --oauth`).
class AliyunTokenPlanProvider extends UsageProvider {
  @override
  String get id => 'aliyun-token-plan';

  @override
  String get displayName => '阿里云百炼 Token Plan';

  @override
  int get brandColor => 0xFFFF6A00;

  @override
  List<SourceType> get supportedSources => const [SourceType.localCli, SourceType.apiKey];

  @override
  String get localSourceLabel => '本机 bl CLI';

  @override
  List<ProviderField> get fields => const [
    ProviderField(
      key: 'accessKeyId',
      label: 'Access Key ID（可选）',
      required: false,
      envVars: ['BAILIAN_ACCESS_KEY_ID', 'ALIBABA_CLOUD_ACCESS_KEY_ID'],
      help: '用于无人值守查询；不填则使用 bl 的控制台登录态',
    ),
    ProviderField(
      key: 'accessKeySecret',
      label: 'Access Key Secret（可选）',
      required: false,
      envVars: ['BAILIAN_ACCESS_KEY_SECRET', 'ALIBABA_CLOUD_ACCESS_KEY_SECRET'],
    ),
  ];

  @override
  String get setupHint =>
      '需要先安装 bailian-cli（`npm i -g bailian-cli`）。两种认证：'
      '① 填 Access Key ID / Secret（无人值守，推荐）；'
      '② 不填，先用 `bl auth login --oauth` 登录控制台。'
      '读取个人版 Token Plan 的 5 小时 / 7 天 / 月额度。';

  @override
  Future<bool> isCliAvailable(CliExecutor cli) async {
    final r = await cli.run('bl', ['--version'], timeout: const Duration(seconds: 10));
    return r.ok;
  }

  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final cli = ctx.cli;
    if (cli == null) {
      throw ProviderException('当前平台无法运行 bl', hint: '请在 Linux 桌面端使用，或通过服务器同步查看');
    }
    final values = FieldValues.of(this, account);
    final akId = values['accessKeyId'];
    final akSecret = values['accessKeySecret'];
    final env = <String, String>{
      ...?ctx.environment,
      if (akId != null && akSecret != null) 'BAILIAN_ACCESS_KEY_ID': akId,
      if (akId != null && akSecret != null) 'BAILIAN_ACCESS_KEY_SECRET': akSecret,
    };
    final result = await cli.run(
      'bl',
      ['usage', 'token-plan', '--output', 'json'],
      timeout: const Duration(seconds: 60),
      environment: env.isEmpty ? null : env,
    );
    if (!result.ok) {
      final detail = result.errorLine;
      throw ProviderException(
        'bl 执行失败（${result.exitCode}）${detail.isEmpty ? '' : '：$detail'}',
        hint: (akId == null || akSecret == null)
            ? '填 Access Key ID / Secret，或运行 `bl auth login --oauth` 登录'
            : '检查 Access Key 是否有 Token Plan 查询权限',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(result.stdout);
    } on FormatException {
      throw ProviderException('bl 返回了无法解析的数据', hint: '运行 `bl usage token-plan --output json` 检查输出');
    }
    final root = asMap(decoded);
    if (root == null) throw ProviderException('bl 返回了无法解析的数据');

    // `bl` exits 0 even when the console session is missing; the error is in
    // the JSON body, so check it explicitly.
    final error = asMap(root['error']);
    if (error != null) {
      final message = asString(error['message']) ?? '未知错误';
      final hint = asString(error['hint']);
      throw ProviderException('bl 查询失败：$message', hint: hint);
    }

    final windows = _windows(root);
    if (windows.isEmpty) {
      throw ProviderException('当前账号没有 Token Plan 额度数据', hint: '确认已订阅个人版 Token Plan');
    }

    return snapshot(
      account,
      ctx,
      source: 'cli',
      windows: windows,
      extras: {'来源': 'bl usage token-plan'},
    );
  }

  static final _perWindow = RegExp(r'^per(\d+)(Hour|Day|Week|Month)(Percentage|ResetTime)$');

  static const _unitMinutes = {'Hour': 60, 'Day': 1440, 'Week': 10080, 'Month': 43200};

  List<RateWindow> _windows(Map<String, Object?> json) {
    final grouped = <String, ({int count, String unit, double? pct, DateTime? reset})>{};
    for (final entry in json.entries) {
      final m = _perWindow.firstMatch(entry.key);
      if (m == null) continue;
      final count = int.tryParse(m.group(1)!);
      final unit = m.group(2)!;
      final kind = m.group(3)!;
      if (count == null) continue;
      final value = asDouble(entry.value);
      if (value == null) continue;
      final key = 'per$count$unit';
      final prev = grouped[key];
      grouped[key] = (
        count: count,
        unit: unit,
        pct: kind == 'Percentage' ? value : prev?.pct,
        reset: kind == 'ResetTime'
            ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
            : prev?.reset,
      );
    }

    final windows = <RateWindow>[];
    for (final g in grouped.values) {
      final pct = g.pct;
      if (pct == null) continue;
      final identity = _identity(g.count, g.unit);
      windows.add(
        quotaWindow(
          identity.id,
          identity.label,
          usedPercent: (pct.clamp(0, 1) * 100).toDouble(),
          resetsAt: g.reset,
          windowMinutes: (_unitMinutes[g.unit] ?? 0) * g.count,
        ),
      );
    }
    return windows;
  }

  ({String id, String label}) _identity(int count, String unit) {
    if (count == 5 && unit == 'Hour') return (id: RateWindow.sessionId, label: '5 小时');
    if (count == 7 && unit == 'Day') return (id: RateWindow.weeklyId, label: '每周');
    if (count == 1 && unit == 'Month') return (id: 'aliyun-monthly', label: '每月');
    final unitZh = switch (unit) {
      'Hour' => '小时',
      'Day' => '天',
      'Week' => '周',
      'Month' => '月',
      _ => unit,
    };
    return (id: 'aliyun-$count-$unit', label: '$count $unitZh');
  }
}
