/// Result of running a local CLI tool (e.g. `arkcli`, `bl`).
class CliResult {
  const CliResult({required this.exitCode, required this.stdout, required this.stderr});

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;

  /// First non-empty line of stderr, for compact error messages.
  String get errorLine {
    for (final line in stderr.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }
}

/// Runs local CLI tools. Desktop only; the app implements this with
/// `Process.run`, tests use a fake.
abstract class CliExecutor {
  Future<CliResult> run(
    String program,
    List<String> args, {
    Duration timeout,
    Map<String, String>? environment,
  });

  /// Optional diagnostic: verify the executor can run a real command.
  /// Returns a human-readable report (empty when not supported).
  Future<String> selfTest() async => '';
}
