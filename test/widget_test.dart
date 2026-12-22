import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/app/theme.dart';
import 'package:token_bar/l10n/app_localizations.dart';
import 'package:token_bar/services/quota_alerts.dart';
import 'package:token_bar/state/settings.dart';
import 'package:token_bar/ui/format.dart';
import 'package:token_bar/ui/pages/accounts_page.dart';
import 'package:token_bar/ui/widgets/account_card.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

const _zh = Locale('zh', 'CN');

/// Localized MaterialApp wrapper: the UI is Chinese by default in these tests.
MaterialApp _app({required Widget home, ThemeData? theme}) => MaterialApp(
  theme: theme,
  locale: _zh,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
  home: home,
);

void main() {
  final now = DateTime(2026, 10, 23, 12);
  final l = lookupAppLocalizations(_zh);

  UsageSnapshot snapshot({double session = 42, double weekly = 17, String? error}) => UsageSnapshot(
    accountId: 'a1',
    providerId: 'codex',
    accountLabel: '工作账户',
    fetchedAt: now.subtract(const Duration(minutes: 3)),
    plan: 'plus',
    email: 'dev@example.com',
    source: 'oauth',
    windows: [
      RateWindow(
        id: 'session',
        label: '5-hour',
        usedPercent: session,
        resetsAt: now.add(const Duration(hours: 2, minutes: 5)),
        windowMinutes: 300,
      ),
      RateWindow(
        id: 'weekly',
        label: 'Weekly',
        usedPercent: weekly,
        resetsAt: now.add(const Duration(days: 3)),
        windowMinutes: 10080,
      ),
    ],
    credits: const [Credits(id: 'codex-credits', label: 'Credits', balance: 12.5)],
    error: error,
  );

  testWidgets('account card shows remaining, countdown and plan', (tester) async {
    await tester.pumpWidget(
      _app(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountCard(snapshot: snapshot(), now: now),
          ),
        ),
      ),
    );
    expect(find.text('工作账户'), findsOneWidget);
    expect(find.text('Plus'), findsOneWidget);
    expect(find.text('58%'), findsOneWidget);
    expect(find.text('83%'), findsOneWidget);
    expect(find.textContaining('2小时5分后重置'), findsOneWidget);
    expect(find.text('Credits 余额'), findsOneWidget);
    expect(find.textContaining('3 分钟前'), findsOneWidget);
  });

  testWidgets('stale data is labelled when last fetch failed', (tester) async {
    await tester.pumpWidget(
      _app(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountCard(
              snapshot: snapshot(error: '网络错误'),
              now: now,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('显示的是上次数据'), findsOneWidget);
  });

  testWidgets('account card renders in English', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en', 'US'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountCard(snapshot: snapshot(), now: now),
          ),
        ),
      ),
    );
    expect(find.text('工作账户'), findsOneWidget);
    expect(find.text('Credits balance'), findsOneWidget);
    expect(find.textContaining('Resets in 2h 5m'), findsOneWidget);
    expect(find.textContaining('Updated 3 minutes ago'), findsOneWidget);
    expect(find.textContaining('Weekly'), findsWidgets);
    expect(find.textContaining('5-hour'), findsWidgets);
  });

  group('quota alerts', () {
    test('fires once per threshold per period', () {
      final engine = QuotaAlertEngine({});
      List<QuotaAlert> run(double used) => engine.evaluate(
        snapshot(session: used, weekly: 0),
        thresholds: const [20, 5],
        notifyOnReset: true,
        providerName: 'Codex',
        l10n: l,
      );
      expect(run(50), isEmpty);
      expect(run(85).single.title, contains('额度不足'));
      expect(run(86), isEmpty);
      expect(run(96).single.body, contains('剩余 4%'));
      expect(run(97), isEmpty);
    });

    test('a reset time that drifts by seconds does not re-arm thresholds', () {
      // Providers that report "seconds until reset" yield fetch time + seconds, so the
      // reset time moves slightly on every refresh while the period stays the same.
      final engine = QuotaAlertEngine({});
      final reset = now.add(const Duration(hours: 2));
      List<QuotaAlert> run(Duration drift, {double used = 85}) => engine.evaluate(
        UsageSnapshot(
          accountId: 'a1',
          providerId: 'factory',
          fetchedAt: now,
          windows: [
            RateWindow(
              id: 'session',
              label: '5 小时',
              usedPercent: used,
              resetsAt: reset.add(drift),
              windowMinutes: 300,
            ),
          ],
        ),
        thresholds: const [20],
        notifyOnReset: true,
        providerName: 'Factory',
        l10n: l,
      );
      expect(run(Duration.zero), hasLength(1));
      expect(run(const Duration(milliseconds: 420)), isEmpty);
      expect(run(const Duration(seconds: 1, milliseconds: 80)), isEmpty);
      expect(run(const Duration(seconds: 1, milliseconds: 950)), isEmpty);
      // A real new period moves the reset by hours and re-arms the threshold.
      expect(run(const Duration(hours: 5)), hasLength(1));
    });

    test('reset notification after a new period starts', () {
      final state = <String, Object?>{};
      final engine = QuotaAlertEngine(state);
      final low = snapshot(session: 90, weekly: 0);
      engine.evaluate(
        low,
        thresholds: const [20],
        notifyOnReset: true,
        providerName: 'Codex',
        l10n: l,
      );
      final fresh = UsageSnapshot(
        accountId: 'a1',
        providerId: 'codex',
        fetchedAt: now,
        windows: [
          RateWindow(
            id: 'session',
            label: '5-hour',
            usedPercent: 0,
            resetsAt: now.add(const Duration(hours: 7)),
            windowMinutes: 300,
          ),
        ],
      );
      final alerts = engine.evaluate(
        fresh,
        thresholds: const [20],
        notifyOnReset: true,
        providerName: 'Codex',
        l10n: l,
      );
      expect(alerts.single.title, contains('已重置'));
    });
  });

  test('settings json roundtrip keeps token out of json', () {
    final s = AppSettings.defaults().copyWith(
      themeMode: ThemeMode.dark,
      language: AppLanguage.en,
      refreshMinutes: 10,
      syncMode: SyncMode.localPush,
      serverUrl: 'https://tb.example.com',
      serverToken: 'secret',
      thresholds: [30, 10],
      trayAccountId: 'acc-1',
    );
    final json = s.toJson();
    expect(json.containsKey('serverToken'), isFalse);
    final back = AppSettings.fromJson(json, token: 'secret');
    expect(back.themeMode, ThemeMode.dark);
    expect(back.language, AppLanguage.en);
    expect(back.syncMode, SyncMode.localPush);
    expect(back.thresholds, [30, 10]);
    expect(back.trayAccountId, 'acc-1');
    expect(AppSettings.fromJson(const {}).trayAccountId, isEmpty); // older files: auto
    expect(back.serverConfigured, isTrue);
  });

  Future<void> openEditor(WidgetTester tester, {AccountConfig? existing}) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAccountEditor(context, existing: existing),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('editor only offers the supported providers', (tester) async {
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('provider-picker')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'DeepSeek'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Moonshot / Kimi 开放平台'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'OpenRouter'), findsOneWidget);
    expect(find.text('Cursor'), findsNothing);
    expect(find.text('Codex'), findsNothing);
    expect(find.text('Claude'), findsNothing);
    // Android runs CLI providers through proot, so both CLI providers show up.
    expect(availableProviders.map((p) => p.id).toSet(), {
      'deepseek',
      'moonshot',
      'openrouter',
      'minimax-plan',
      'longcat',
      // aliyun-token-plan also offers the apiKey source (AK/SK).
      'aliyun-token-plan',
      // volc-ark-plan is localCli but Android runs arkcli inside proot.
      'volc-ark-plan',
    });

    await tester.tap(find.widgetWithText(ListTile, 'DeepSeek'));
    await tester.pumpAndSettle();
    final keyField = tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.labelText == 'API Key',
      ),
    );
    expect(keyField.obscureText, isTrue);
    expect(find.textContaining(l.storedInKeychain), findsOneWidget);
  });

  testWidgets('editing a saved API key never fills the secret into the field', (tester) async {
    const secret = 'sk-synthetic-deepseek-secret';
    await openEditor(
      tester,
      existing: const AccountConfig(
        id: 'deepseek-test',
        providerId: 'deepseek',
        label: 'DeepSeek test',
        sourceType: SourceType.apiKey,
        secret: secret,
      ),
    );

    final field = tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.labelText == 'API Key',
      ),
    );
    expect(field.controller!.text, isEmpty);
    expect(field.decoration!.hintText, l.savedKeepUnchanged);
    expect(find.textContaining('synthetic-deepseek-secret'), findsNothing);
  });

  test('official provider labels and formatting', () {
    expect(sourceTypeLabel(l, 'deepseek', SourceType.apiKey), 'API Key');
    expect(sourceTypeLabel(l, 'moonshot', SourceType.apiKey), 'API Key');
    expect(sourceTypeLabel(l, 'openrouter', SourceType.apiKey), 'API Key');
    expect(windowLabel(l, const RateWindow(id: 'session', label: '5 小时', usedPercent: 5)), '5 小时');
    expect(creditsLabel(l, const Credits(id: 'deepseek-balance', label: '总余额')), '总余额');
  });

  test('chinese formatting', () {
    expect(countdownLabel(l, const Duration(days: 2, hours: 3)), '2天3小时');
    expect(countdownLabel(l, const Duration(minutes: 45)), '45分钟');
    expect(resetTimeLabel(l, DateTime(2026, 10, 23, 18, 5), now), '18:05');
    expect(resetTimeLabel(l, DateTime(2026, 10, 24, 9, 0), now), '明天 09:00');
  });
}
