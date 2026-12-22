import 'package:tokenbar_core/tokenbar_core.dart';

/// Web / unsupported platforms: no process runner.
class ProcessCliExecutor implements CliExecutor {
  const ProcessCliExecutor();

  @override
  Future<CliResult> run(
    String program,
    List<String> args, {
    Duration timeout = const Duration(seconds: 30),
    Map<String, String>? environment,
  }) async => CliResult(
    exitCode: 127,
    stdout: '',
    stderr: '$program is not available on this platform',
  );

  @override
  Future<String> selfTest() async => 'proot is only available on Android';

  @override
  Future<String> checkUpdates() async => 'proot is only available on Android';

  @override
  Future<String> upgradeAll() async => 'proot is only available on Android';

  @override
  Future<CliResult> runShell(String command, {Duration timeout = const Duration(seconds: 120)}) async =>
      const CliResult(exitCode: 127, stdout: '', stderr: 'proot is only available on Android');
}

/// Web / unsupported platforms: no process runner.
CliExecutor createCliExecutor({String? alpineMirror}) => const ProcessCliExecutor();
