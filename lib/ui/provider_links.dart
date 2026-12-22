import 'package:tokenbar_core/tokenbar_core.dart';

/// Whether the card links to an official project for a self-hosted service.
bool providerLinkIsProject(String providerId) => _projectUrls.containsKey(providerId);

/// Returns the provider's account overview, console, or official project.
Uri? providerOfficialUrl(UsageSnapshot snapshot, {AccountConfig? account}) {
  final id = snapshot.providerId;
  final url = _providerUrls[id] ?? _projectUrls[id];
  if (url == null) return null;

  final regionalUrls = _regionalUrls[id];
  if (regionalUrls == null) return Uri.parse(url);

  final provider = ProviderRegistry.instance.byId(id);
  String? region;
  if (account != null &&
      provider != null &&
      account.id == snapshot.accountId &&
      account.providerId == id) {
    region = FieldValues.of(provider, account)['region'];
  } else {
    // A synced balance can identify the region even without account settings.
    final currency = snapshot.credits.firstOrNull?.currency?.toUpperCase();
    region = switch ((id, currency)) {
      ('moonshot', 'USD') => 'international',
      _ => null,
    };
  }
  return Uri.parse(regionalUrls[region] ?? url);
}

// Keep the browser URLs independent of the provider's API host and credentials.
// This official-API-first fork only exposes these three providers.
const _providerUrls = {
  'aliyun-token-plan': 'https://bailian.console.aliyun.com/',
  'deepseek': 'https://platform.deepseek.com/usage',
  'longcat': 'https://longcat.chat/platform/usage',
  'minimax-plan': 'https://platform.minimax.cn/console/usage',
  'moonshot': 'https://platform.kimi.com/console/account',
  'openrouter': 'https://openrouter.ai/activity',
  'volc-ark-plan': 'https://console.volcengine.com/',
};

const _regionalUrls = {
  'moonshot': {'international': 'https://platform.kimi.ai/console/account'},
};

const _projectUrls = <String, String>{};
