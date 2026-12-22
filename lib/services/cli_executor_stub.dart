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
}
