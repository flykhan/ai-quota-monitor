import 'dart:convert';

import '../../models/account.dart';
import '../../models/rate_window.dart';
import '../../models/usage_snapshot.dart';
import '../../util/json_utils.dart';
import '../cli.dart';
import '../common.dart';
import '../fields.dart';
import '../provider.dart';

/// Volcengine Ark Agent Plan / Coding Plan quota, read through the official
/// `arkcli` CLI (control plane). The CLI must be installed and logged in
/// (`arkcli auth login`); the app never stores Ark credentials itself.
class VolcArkPlanProvider extends UsageProvider {
  @override
  String get id => 'volc-ark-plan';

  @override
  String get displayName => '火山方舟 Agent Plan';

  @override
  int get brandColor => 0xFF1A66FF;

  @override
  List<SourceType> get supportedSources => const [SourceType.localCli];

  @override
  String get localSourceLabel => '本机 arkcli';

  @override
  List<ProviderField> get fields => const [];

  @override
  String get setupHint =>
      '需要先安装并登录 arkcli：`npm i -g @volcengine/ark-cli`，然后 `arkcli auth login`。'
      '读取 Agent Plan / Coding Plan 的 5 小时 / 周 / 月额度。';

  @override
  Future<bool> isCliAvailable(CliExecutor cli) async {
    final r = await cli.run('arkcli', ['--version'], timeout: const Duration(seconds: 10));
    return r.ok;
  }

  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final cli = ctx.cli;
    if (cli == null) {
      throw ProviderException('当前平台无法运行 arkcli', hint: '请在 Linux 桌面端使用，或通过服务器同步查看');
    }
    final result = await cli.run(
      'arkcli',
      ['usage', 'plan', '--format', 'json'],
      timeout: const Duration(seconds: 60),
      environment: ctx.environment,
    );
    if (!result.ok) {
      final detail = result.errorLine;
      final hint = detail.toLowerCase().contains('login') || detail.toLowerCase().contains('auth')
          ? '运行 `arkcli auth login` 登录火山引擎'
          : '确认已安装 arkcli：`npm i -g @volcengine/ark-cli`';
      throw ProviderException(
        'arkcli 执行失败（${result.exitCode}）${detail.isEmpty ? '' : '：$detail'}',
        hint: hint,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(result.stdout);
    } on FormatException {
      throw ProviderException('arkcli 返回了无法解析的数据', hint: '运行 `arkcli usage plan --format json` 检查输出');
    }
    final root = asMap(decoded);
    if (root == null) throw ProviderException('arkcli 返回了无法解析的数据');

    if (root['ok'] == false) {
      final err = asMap(root['error']);
      throw ProviderException(
        'arkcli 查询失败：${asString(err?['message']) ?? '未知错误'}',
        hint: asString(err?['type']) == 'auth' ? '运行 `arkcli auth login` 登录' : null,
      );
    }

    final rawItems = (asList(root['items']) ?? const [])
        .map(asMap)
        .whereType<Map<String, Object?>>()
        .toList();
    // Per-bucket error isolation: a bucket with `error` is unusable even when
    // `subscribed` is present, so check `error` first.
    final items = rawItems
        .where((i) => i['error'] == null && i['subscribed'] == true)
        .toList();
    if (items.isEmpty) {
      final firstError = rawItems
          .map((i) => asString(i['error']))
          .whereType<String>()
          .firstOrNull;
      throw ProviderException(
        firstError == null
            ? '当前账号没有已订阅的 Agent Plan / Coding Plan'
            : 'arkcli 查询失败：$firstError',
        hint: '运行 `arkcli usage plan` 查看详情',
      );
    }

    final windows = <RateWindow>[];
    final plans = <String>[];
    for (final item in items) {
      final product = asString(item['product']) ?? 'plan';
      final edition = asString(item['edition']);
      final tier = asString(item['tier']);
      plans.add([product, ?edition, ?tier].join(' '));
      for (final raw in (asList(item['periods']) ?? const [])) {
        final p = asMap(raw);
        if (p == null) continue;
        final window = _periodWindow(product, p);
        if (window != null) windows.add(window);
      }
    }
    if (windows.isEmpty) {
      throw ProviderException('arkcli 返回数据中没有套餐额度', hint: '运行 `arkcli usage plan` 查看详情');
    }

    final viewer = asMap(root['viewer']);
    final viewerBits = [
      asString(viewer?['profile']),
      asString(viewer?['region']),
      if (viewer?['is_root'] == true) '主账号',
    ].whereType<String>().where((s) => s.isNotEmpty).toList();

    return snapshot(
      account,
      ctx,
      source: 'cli',
      plan: plans.join(' / '),
      windows: windows,
      extras: {
        '套餐': plans.join(' / '),
        if (viewerBits.isNotEmpty) '身份': viewerBits.join(' · '),
      },
    );
  }

  static const _windowMeta = <String, ({int minutes, String label})>{
    '5h': (minutes: 300, label: '5 小时'),
    'session': (minutes: 300, label: '5 小时'),
    'daily': (minutes: 1440, label: '每日'),
    'weekly': (minutes: 10080, label: '每周'),
    'monthly': (minutes: 43200, label: '每月'),
  };

  static String _idPrefix(String product) => switch (product) {
    'agent-plan' => 'ark-agent',
    'coding-plan' => 'ark-coding',
    'agent-plan-team' => 'ark-agent-team',
    'coding-plan-team' => 'ark-coding-team',
    'agent-plan-team-shared-pool' => 'ark-shared',
    _ => 'ark-$product',
  };

  RateWindow? _periodWindow(String product, Map<String, Object?> p) {
    final label = asString(p['label']);
    if (label == null) return null;
    final meta = _windowMeta[label];
    if (meta == null) return null; // unknown label (e.g. a future bucket)
    final percent = _num(p['percent']);
    final used = _num(p['used']);
    final total = _num(p['total']);
    double? usedPercent = percent;
    if (usedPercent == null && used != null && total != null && total > 0) {
      usedPercent = pct(used, total);
    }
    if (usedPercent == null) return null;

    final reset = asString(p['reset_at']);
    final resetsAt = reset == null ? null : DateTime.tryParse(reset);
    return quotaWindow(
      '${_idPrefix(product)}-$label',
      meta.label,
      // Keep the raw percentage (>100 is possible with rewards); the UI clamps.
      usedPercent: usedPercent,
      resetsAt: resetsAt,
      windowMinutes: meta.minutes,
    );
  }

  double? _num(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }
}
