import '../../models/account.dart';
import '../../models/credits.dart';
import '../../models/usage_snapshot.dart';
import '../../util/json_utils.dart';
import '../common.dart';
import '../fields.dart';
import '../http_support.dart';
import '../provider.dart';

class DeepSeekBalance {
  DeepSeekBalance({
    required this.available,
    required this.currency,
    required this.total,
    this.granted,
    this.toppedUp,
  });

  /// `null` when the API omitted `is_available`; only `false` means the API
  /// explicitly reported that the balance cannot be used.
  final bool? available;
  final String currency;
  final double total;
  final double? granted;
  final double? toppedUp;
}

/// Currency preference used by CodexBar: USD with a positive total, any
/// positive total, USD, then the first entry.
T? _preferCurrency<T>(List<T> items, String Function(T) currency, double Function(T) total) {
  if (items.isEmpty) return null;
  return items.where((i) => currency(i) == 'USD' && total(i) > 0).firstOrNull ??
      items.where((i) => total(i) > 0).firstOrNull ??
      items.where((i) => currency(i) == 'USD').firstOrNull ??
      items.first;
}

double _amount(Object? value, String field) {
  final parsed = value is num
      ? value.toDouble()
      : (value is String ? double.tryParse(value.trim()) : null);
  if (parsed == null || !parsed.isFinite) {
    throw ProviderException('DeepSeek 余额字段 $field 无效', hint: '稍后重试或检查 API 返回格式');
  }
  return parsed;
}

double? _optionalAmount(Object? value, String field) {
  if (value == null) return null;
  return _amount(value, field);
}

/// Parses the documented `GET /user/balance` response.
///
/// The endpoint returns one entry per currency. Missing, malformed or duplicate
/// entries are an error rather than a silently dropped currency or zero balance.
List<DeepSeekBalance> parseDeepSeekBalances(Map<String, Object?> json) {
  final raw = asList(json['balance_infos']);
  if (raw == null) {
    throw ProviderException('DeepSeek 返回数据缺少 balance_infos', hint: '稍后重试或检查 API 返回格式');
  }
  if (raw.isEmpty) {
    throw ProviderException('DeepSeek 返回的 balance_infos 为空', hint: '稍后重试或检查 API 返回格式');
  }
  final available = asBool(json['is_available']);
  final seenCurrencies = <String>{};
  final result = <DeepSeekBalance>[];
  for (final item in raw) {
    final m = asMap(item);
    if (m == null) {
      throw ProviderException('DeepSeek balance_infos 条目格式无效', hint: '稍后重试或检查 API 返回格式');
    }
    final currency = asString(m['currency'])?.trim().toUpperCase();
    if (currency == null || currency.isEmpty) {
      throw ProviderException('DeepSeek 余额条目缺少 currency', hint: '稍后重试或检查 API 返回格式');
    }
    if (!seenCurrencies.add(currency)) {
      throw ProviderException('DeepSeek 余额返回了重复币种 $currency', hint: '稍后重试或检查 API 返回格式');
    }
    result.add(
      DeepSeekBalance(
        available: available,
        currency: currency,
        total: _amount(m['total_balance'], 'total_balance'),
        granted: _optionalAmount(m['granted_balance'], 'granted_balance'),
        toppedUp: _optionalAmount(m['topped_up_balance'], 'topped_up_balance'),
      ),
    );
  }
  return result;
}

class DeepSeekProvider extends UsageProvider {
  @override
  String get id => 'deepseek';

  @override
  String get displayName => 'DeepSeek';

  @override
  int get brandColor => 0xFF4D6BFE;

  @override
  List<SourceType> get supportedSources => const [SourceType.apiKey];

  @override
  String get setupHint => '在 platform.deepseek.com 创建 API Key，查询账户余额（官方 /user/balance 接口）。';

  @override
  List<ProviderField> get fields => const [
    ProviderField.apiKey(envVars: ['DEEPSEEK_API_KEY', 'DEEPSEEK_KEY'], hint: 'sk-...'),
  ];

  @override
  String get manualSourceLabel => 'API Key';

  @override
  Future<UsageSnapshot> fetch(AccountConfig account, FetchContext ctx) async {
    final key = FieldValues.of(this, account)[ProviderField.secretKey];
    if (key == null) {
      throw ProviderException('未填写 DeepSeek API Key', hint: '在账户设置中填写，或设置环境变量 DEEPSEEK_API_KEY');
    }
    final balances = parseDeepSeekBalances(
      await fetchJsonObject(
        ctx,
        displayName,
        Uri.parse('https://api.deepseek.com/user/balance'),
        headers: {'Authorization': 'Bearer ${bareToken(key)}'},
        authHint: '检查 DeepSeek API Key',
        timeout: const Duration(seconds: 15),
      ),
    );
    final primary = _preferCurrency(balances, (b) => b.currency, (b) => b.total)!;
    final multi = balances.length > 1;
    final credits = <Credits>[];
    for (final b in balances) {
      final suffix = multi ? '-${b.currency}' : '';
      final labelSuffix = multi ? ' (${b.currency})' : '';
      credits.add(
        balanceRow(
          'deepseek-balance$suffix',
          b.total,
          label: '总余额$labelSuffix',
          currency: b.currency,
        ),
      );
      if (b.toppedUp != null) {
        credits.add(
          balanceRow(
            'deepseek-paid$suffix',
            b.toppedUp!,
            label: '充值余额$labelSuffix',
            currency: b.currency,
          ),
        );
      }
      if (b.granted != null) {
        credits.add(
          balanceRow(
            'deepseek-granted$suffix',
            b.granted!,
            label: '赠送余额$labelSuffix',
            currency: b.currency,
          ),
        );
      }
    }
    return snapshot(
      account,
      ctx,
      source: 'api-key',
      credits: credits,
      extras: {
        if (primary.total <= 0)
          '状态': '余额为 0，请到 platform.deepseek.com 充值'
        else if (primary.available == false)
          '状态': '余额暂不可用于 API 调用',
      },
    );
  }
}
