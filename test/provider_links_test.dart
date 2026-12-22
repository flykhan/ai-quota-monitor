import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/l10n/app_localizations.dart';
import 'package:token_bar/ui/provider_links.dart';
import 'package:token_bar/ui/widgets/account_card.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

void main() {
  final now = DateTime(2026, 11, 23);
  UsageSnapshot snapshot(String providerId, {List<Credits> credits = const []}) => UsageSnapshot(
    accountId: 'demo-$providerId',
    providerId: providerId,
    fetchedAt: now,
    credits: credits,
  );

  test('every registered service has a credential-free HTTPS destination', () {
    for (final provider in ProviderRegistry.instance.all) {
      final url = providerOfficialUrl(snapshot(provider.id));
      expect(url, isNotNull, reason: provider.id);
      expect(url!.scheme, 'https', reason: provider.id);
      expect(url.host, isNotEmpty, reason: provider.id);
      expect(url.userInfo, isEmpty, reason: provider.id);
    }
  });

  test('official account pages are mapped', () {
    expect(
      providerOfficialUrl(snapshot('deepseek')).toString(),
      'https://platform.deepseek.com/usage',
    );
    expect(
      providerOfficialUrl(snapshot('openrouter')).toString(),
      'https://openrouter.ai/activity',
    );
    expect(
      providerOfficialUrl(snapshot('moonshot')).toString(),
      'https://platform.kimi.com/console/account',
    );
  });

  for (final (region, url) in const [
    ('china', 'https://platform.kimi.com/console/account'),
    ('international', 'https://platform.kimi.ai/console/account'),
  ]) {
    test('moonshot opens the configured $region account site', () {
      final data = snapshot('moonshot');
      final account = AccountConfig(
        id: data.accountId,
        providerId: 'moonshot',
        label: 'Demo',
        sourceType: SourceType.apiKey,
        options: {'region': region},
      );
      expect(providerOfficialUrl(data, account: account).toString(), url);
    });
  }

  test('synced balances preserve their regional console', () {
    const usd = Credits(id: 'moonshot-balance', label: 'Balance', currency: 'USD');
    const cny = Credits(id: 'moonshot-balance', label: 'Balance', currency: 'CNY');
    expect(
      providerOfficialUrl(snapshot('moonshot', credits: [usd])).toString(),
      'https://platform.kimi.ai/console/account',
    );
    expect(
      providerOfficialUrl(snapshot('moonshot', credits: [cny])).toString(),
      'https://platform.kimi.com/console/account',
    );
  });

  test('unknown services have no official link', () {
    expect(providerOfficialUrl(snapshot('unknown-service')), isNull);
  });

  testWidgets('the labeled account button opens DeepSeek usage without opening details', (
    tester,
  ) async {
    final launchCalls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    var launchSucceeds = true;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      launchCalls.add(call);
      return launchSucceeds;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));

    var cardTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: AccountCard(
              snapshot: UsageSnapshot(
                accountId: 'demo-deepseek',
                providerId: 'deepseek',
                fetchedAt: now,
                source: 'api-key',
                accountLabel: '一个名字很长的 DeepSeek 测试账户',
                plan: 'Long Demo Organization Subscription',
                credits: const [Credits(id: 'balance', label: '余额', balance: 12, currency: 'CNY')],
              ),
              now: now,
              onTap: () => cardTaps++,
            ),
          ),
        ),
      ),
    );

    final link = find.byTooltip('打开 DeepSeek 账户总览');
    expect(link, findsOneWidget);
    expect(find.descendant(of: link, matching: find.text('账户')), findsOneWidget);
    expect(tester.getCenter(link).dx, greaterThan(220));
    await tester.tap(link);
    await tester.pump();
    expect(launchCalls.single.method, 'launch');
    expect(launchCalls.single.arguments['url'], 'https://platform.deepseek.com/usage');
    expect(launchCalls.single.arguments['useWebView'], isFalse);
    expect(cardTaps, 0);

    await tester.tap(find.text('一个名字很长的 DeepSeek 测试账户'));
    await tester.pump();
    expect(cardTaps, 1);
    expect(launchCalls, hasLength(1));

    launchSucceeds = false;
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('无法打开网页，请重试。'), findsOneWidget);
    expect(cardTaps, 1);
    expect(tester.takeException(), isNull);
  });
}
