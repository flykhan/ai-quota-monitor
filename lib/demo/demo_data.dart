import 'dart:math';

import 'package:tokenbar_core/tokenbar_core.dart';

import '../state/settings.dart';

/// Build with `--dart-define=TOKENBAR_DEMO=true` to run on the fictional data
/// below. Nothing is read from or written to the real settings, accounts,
/// secure storage or history, so it is safe for screenshots and demos.
const bool kDemoMode = bool.fromEnvironment('TOKENBAR_DEMO');

/// Optional `--dart-define=TOKENBAR_DEMO_LANG=en|zh` pins the UI language in demo
/// mode (for screenshots in both languages); anything else follows the system.
AppLanguage get demoLanguage => AppLanguage.values.firstWhere(
  (l) => l.name == const String.fromEnvironment('TOKENBAR_DEMO_LANG'),
  orElse: () => AppLanguage.system,
);

/// Fictional accounts, usage snapshots and a month of hourly history.
///
/// The history is simulated with a working-hours rhythm; each snapshot is the
/// latest history sample, so cards and charts agree. All names and e-mail
/// addresses are made up (`example.com` / `example.org`). Only the three
/// official-API providers shipped in this fork are demoed.
class DemoData {
  DemoData(DateTime now)
    : now = DateTime(now.year, now.month, now.day, now.hour),
      _fetchedAt = now.subtract(const Duration(minutes: 2)) {
    _build();
  }

  final DateTime now;
  final DateTime _fetchedAt;

  static const hours = 24 * 30;

  final List<AccountConfig> accounts = [];
  final Map<String, UsageSnapshot> snapshots = {};
  final List<UsagePoint> history = [];

  /// This fork only fetches balance data, so there is no per-model history in
  /// demo mode. Kept as a hook for the existing history page.
  ModelUsageSeries? modelUsage(String accountId, DateTime from, DateTime to) => null;

  // ---------------------------------------------------------------- building

  void _build() {
    _deepSeek();
    _moonshot();
    _openRouter();
  }

  DateTime _at(int i) => now.subtract(Duration(hours: hours - 1 - i));

  /// Relative hourly activity: busy on weekday daytime, quiet at night and on
  /// weekends.
  List<double> _activity(int seed, {double min = 0.4, double span = 1.2}) {
    final r = Random(seed);
    return List.generate(hours, (i) {
      final t = _at(i);
      var a = (t.hour >= 9 && t.hour < 23) ? 1.0 : 0.04;
      if (t.hour == 12 || t.hour == 18) a *= 0.4;
      if (t.weekday >= 6) a *= 0.35;
      return a * (min + r.nextDouble() * span);
    });
  }

  /// Cumulative values that restart every [cycleHours]. [phase] is how many
  /// hours of the current cycle have elapsed; the newest value is [target].
  /// Earlier cycles peak at a plausible, varying level.
  List<double> _cumulative({
    required List<double> activity,
    required int cycleHours,
    required int phase,
    required double target,
    required int seed,
    double ceiling = 100,
  }) {
    final r = Random(seed);
    final raw = List<double>.filled(hours, 0);
    final cycleOf = List<int>.filled(hours, 0);
    var cycle = 0;
    for (var i = 0; i < hours; i++) {
      final pos = ((phase - (hours - 1 - i)) % cycleHours + cycleHours) % cycleHours;
      if (pos == 0 && i > 0) cycle++;
      cycleOf[i] = cycle;
      raw[i] = (pos == 0 || i == 0 ? 0 : raw[i - 1]) + activity[i];
    }
    final lastCycle = cycleOf.last;
    final ends = <int, double>{};
    for (var i = 0; i < hours; i++) {
      ends[cycleOf[i]] = raw[i];
    }
    final scales = <int, double>{
      for (final e in ends.entries)
        e.key: e.value <= 0
            ? 0
            : (e.key == lastCycle
                      ? target
                      : min(ceiling * 0.95, ceiling * (0.45 + r.nextDouble() * 0.45))) /
                  e.value,
    };
    return [for (var i = 0; i < hours; i++) min(ceiling, raw[i] * scales[cycleOf[i]]!)];
  }

  void _addHistory(
    String accountId,
    Map<String, List<double>> used, [
    Map<String, List<double>> spend = const {},
  ]) {
    for (var i = 0; i < hours; i++) {
      history.add(
        UsagePoint(
          accountId: accountId,
          at: _at(i),
          used: {for (final e in used.entries) e.key: e.value[i]},
          spend: {for (final e in spend.entries) e.key: e.value[i]},
        ),
      );
    }
  }

  void _openRouter() {
    const id = 'demo-openrouter';
    final spent = _cumulative(
      activity: _activity(41, min: 0.1, span: 1.4),
      cycleHours: 1 << 20,
      phase: hours * 4,
      target: 57.82,
      seed: 10,
      ceiling: 100,
    );
    accounts.add(
      const AccountConfig(
        id: id,
        providerId: 'openrouter',
        label: 'OpenRouter',
        sourceType: SourceType.apiKey,
      ),
    );
    _addHistory(id, const {}, {'openrouter-credits': spent});
    snapshots[id] = UsageSnapshot(
      accountId: id,
      providerId: 'openrouter',
      fetchedAt: _fetchedAt,
      accountLabel: 'OpenRouter',
      source: 'api-key',
      credits: const [
        Credits(
          id: 'openrouter-credits',
          label: 'Credits',
          balance: 42.18,
          used: 57.82,
          limit: 100,
          currency: 'USD',
        ),
      ],
    );
  }

  void _deepSeek() {
    const id = 'demo-deepseek';
    accounts.add(
      const AccountConfig(
        id: id,
        providerId: 'deepseek',
        label: 'DeepSeek',
        sourceType: SourceType.apiKey,
      ),
    );
    snapshots[id] = UsageSnapshot(
      accountId: id,
      providerId: 'deepseek',
      fetchedAt: _fetchedAt,
      accountLabel: 'DeepSeek',
      source: 'api-key',
      credits: const [
        Credits(id: 'deepseek-balance', label: '总余额', balance: 86.4, currency: 'CNY'),
        Credits(id: 'deepseek-paid', label: '充值余额', balance: 80, currency: 'CNY'),
        Credits(id: 'deepseek-granted', label: '赠送余额', balance: 6.4, currency: 'CNY'),
      ],
    );
  }

  void _moonshot() {
    const id = 'demo-moonshot';
    accounts.add(
      const AccountConfig(
        id: id,
        providerId: 'moonshot',
        label: 'Kimi / Moonshot',
        sourceType: SourceType.apiKey,
      ),
    );
    snapshots[id] = UsageSnapshot(
      accountId: id,
      providerId: 'moonshot',
      fetchedAt: _fetchedAt,
      accountLabel: 'Kimi / Moonshot',
      source: 'api-key',
      credits: const [
        Credits(id: 'moonshot-balance', label: '可用余额', balance: 45.6, currency: 'CNY'),
        Credits(id: 'moonshot-cash', label: '现金余额', balance: 20, currency: 'CNY'),
        Credits(id: 'moonshot-voucher', label: '代金券余额', balance: 25.6, currency: 'CNY'),
      ],
    );
  }
}
