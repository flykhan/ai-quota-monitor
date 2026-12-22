import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tokenbar_core/tokenbar_core.dart';

import 'proot_executor.dart';

/// Runs local CLI tools (`arkcli`, `bl`, ...) with `Process.run`.
///
/// Desktop only: on Android/iOS the process runner is unavailable, and the
/// providers that need it are hidden by the UI (`canUseLocalLogins`).
class ProcessCliExecutor implements CliExecutor {
  const ProcessCliExecutor();

  @override
  Future<CliResult> run(
    String program,
    List<String> args, {
    Duration timeout = const Duration(seconds: 30),
    Map<String, String>? environment,
  }) async {
    try {
      final result = await Process.run(
        program,
        args,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        environment: environment,
      ).timeout(timeout);
      return CliResult(
        exitCode: result.exitCode,
        stdout: result.stdout as String,
        stderr: result.stderr as String,
      );
    } on TimeoutException {
      return CliResult(
        exitCode: -1,
        stdout: '',
        stderr: '$program timed out after ${timeout.inSeconds}s',
      );
    } on ProcessException catch (e) {
      return CliResult(exitCode: 127, stdout: '', stderr: e.message);
    }
  }

  @override
  Future<CliResult> runShell(String command, {Duration timeout = const Duration(seconds: 120)}) async =>
      // The desktop executor runs on the host, not inside proot: never expose
      // it as a "Linux terminal" (that would execute arbitrary commands).
      const CliResult(exitCode: 127, stdout: '', stderr: 'Linux 终端仅在 Android 的 proot 环境中可用');

  @override
  Future<String> checkUpdates() async => 'CLI updates are only available on Android (proot)';

  @override
  Future<String> upgradeAll() async => 'CLI upgrades are only available on Android (proot)';

  @override
  Future<String> selfTest() async {
    final r = await run('bl', ['--version'], timeout: const Duration(seconds: 30));
    return 'bl: ${r.stdout.trim()}${r.stderr.trim()}';
  }
}

/// Android uses proot + Alpine; desktop uses the host process runner.
CliExecutor createCliExecutor({String? alpineMirror}) => Platform.isAndroid
    ? ProotCliExecutor(mirror: alpineMirror ?? kDefaultAlpineMirror)
    : const ProcessCliExecutor();
