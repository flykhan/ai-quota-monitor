import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tokenbar_core/tokenbar_core.dart';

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
}
