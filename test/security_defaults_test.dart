import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/state/settings.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

void main() {
  test('security-sensitive settings default to off', () {
    final s = AppSettings.defaults();
    expect(s.allowBrowserCookies, isFalse);
    expect(s.allowCliFallback, isFalse);
    expect(s.allowClaudeRefresh, isFalse);
    expect(s.autoCheckUpdates, isFalse);
  });

  test('only the three official-API providers are exposed', () {
    expect(ProviderRegistry.instance.all.map((p) => p.id).toSet(), {
      'deepseek',
      'moonshot',
      'openrouter',
    });
    for (final p in ProviderRegistry.instance.all) {
      expect(p.supportedSources, [SourceType.apiKey], reason: p.id);
    }
  });

  test('DeepSeek does not expose the platform session token field', () {
    final deepseek = ProviderRegistry.instance.byId('deepseek')!;
    expect(deepseek.fields.any((f) => f.key == 'platformToken'), isFalse);
    expect(deepseek.fields.map((f) => f.key).toList(), [ProviderField.secretKey]);
  });
}
