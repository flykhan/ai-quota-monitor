import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/demo/demo_data.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

void main() {
  final data = DemoData(DateTime(2026, 6, 15, 14, 30));

  test('demo accounts are the three official-API providers', () {
    expect(data.accounts.map((a) => a.providerId).toSet(), {'deepseek', 'moonshot', 'openrouter'});
    for (final a in data.accounts) {
      final s = data.snapshots[a.id]!;
      expect(ProviderRegistry.instance.byId(a.providerId), isNotNull);
      expect(s.hasData, isTrue);
      expect(s.hasError, isFalse);
      if (s.email != null) expect(s.email, matches(RegExp(r'@example\.(com|org)$')));
      expect(a.secret, isNull);
    }
  });

  test('OpenRouter history ends at the snapshot balance/spend values', () {
    final accountId = data.accounts.firstWhere((a) => a.providerId == 'openrouter').id;
    final points = data.history.where((p) => p.accountId == accountId).toList();
    expect(points, hasLength(DemoData.hours));
    expect(points.last.at, data.now);
    expect(points.last.spend['openrouter-credits'], closeTo(57.82, 0.01));

    final snapshot = data.snapshots[accountId]!;
    final credits = snapshot.credits.firstWhere((c) => c.id == 'openrouter-credits');
    expect(credits.used, closeTo(57.82, 0.01));
    expect(credits.balance, closeTo(42.18, 0.01));
  });

  test('demo data has no per-model usage', () {
    final now = DateTime(2026, 6, 15, 14, 30);
    expect(data.modelUsage('demo-deepseek', now.subtract(const Duration(days: 7)), now), isNull);
  });

  test('quota windows (if any) are valid and match the newest history sample', () {
    for (final s in data.snapshots.values) {
      final last = data.history
          .where((p) => p.accountId == s.accountId)
          .fold<UsagePoint?>(null, (a, b) => a == null || b.at.isAfter(a.at) ? b : a);
      for (final w in s.windows) {
        expect(w.usedPercent, inInclusiveRange(0, 100));
        expect(w.resetsAt!.isAfter(data.now), isTrue);
        expect(last!.used[w.id], closeTo(w.usedPercent, 0.06), reason: '${s.accountId}/${w.id}');
      }
    }
  });
}
