import 'dart:convert';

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
      if (trimmed.isEmpty) continue;
      // Some CLIs (bl) print a JSON error object; show its message + hint
      // instead of dumping the raw JSON into the UI.
      if (trimmed.startsWith('{')) {
        try {
          final map = jsonDecode(trimmed);
          final error = map is Map ? map['error'] : null;
          if (error is Map && error['message'] is String) {
            final hint = error['hint'];
            return hint is String && hint.isNotEmpty
                ? '${error['message']}（$hint）'
                : error['message'] as String;
          }
        } on FormatException {
          // Not JSON after all: fall through to the raw line.
        }
      }
      return trimmed;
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

  /// Optional: report installed vs latest versions of the bundled CLIs.
  Future<String> checkUpdates() async => '';

  /// Optional: upgrade the bundled CLIs to their latest versions.
  Future<String> upgradeAll() async => '';

  /// Optional: run an arbitrary shell command (terminal page).
  Future<CliResult> runShell(String command, {Duration timeout = const Duration(seconds: 120)}) async =>
      CliResult(exitCode: 127, stdout: '', stderr: 'shell is not available on this platform');
}
