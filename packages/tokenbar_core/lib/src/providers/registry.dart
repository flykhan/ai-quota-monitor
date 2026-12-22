import 'api/deepseek_provider.dart';
import 'api/moonshot_provider.dart';
import 'api/quota_api_providers.dart';
import 'provider.dart';

class ProviderRegistry {
  ProviderRegistry._(this.all);

  /// Official-API-first fork: only providers implemented against documented,
  /// public provider APIs are exposed by the app and CLI.
  static final ProviderRegistry instance = ProviderRegistry._([
    DeepSeekProvider(),
    MoonshotProvider(),
    OpenRouterProvider(),
  ]);

  final List<UsageProvider> all;

  UsageProvider? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }
}
