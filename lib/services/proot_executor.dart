import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tokenbar_core/tokenbar_core.dart';

/// Alpine apk mirrors. The default is USTC (中科大), which is fast in CN.
const Map<String, String> kAlpineMirrors = {
  'ustc': 'https://mirrors.ustc.edu.cn/alpine',
  'tuna': 'https://mirrors.tuna.tsinghua.edu.cn/alpine',
  'aliyun': 'https://mirrors.aliyun.com/alpine',
  'tencent': 'https://mirrors.cloud.tencent.com/alpine',
  'official': 'https://dl-cdn.alpinelinux.org/alpine',
};

const String kDefaultAlpineMirror = 'https://mirrors.ustc.edu.cn/alpine';

/// The guest `PATH`. The host one (Android's `/system/bin`) must never leak
/// into the rootfs, otherwise the guest finds Android's toybox binaries.
const String _guestPath = '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin';

/// Everything needed to spawn an interactive proot session in a pty.
///
/// Deliberately free of file-system access: [buildProotShellRuntime] assembles
/// it from paths, so the terminal page and its tests can assert the exact argv
/// and environment without extracting the rootfs.
class ProotRuntime {
  const ProotRuntime({
    required this.executable,
    required this.arguments,
    required this.environment,
  });

  /// The bundled `proot` binary (`libproot.so` in `nativeLibraryDir`).
  final String executable;

  /// Full argv for [executable]: proot flags, binds, work dir, guest command.
  final List<String> arguments;

  /// Environment of the proot process (which the guest inherits).
  final Map<String, String> environment;
}

/// Builds the argv / environment of a proot session.
///
/// [shell] is the guest command: `['/bin/sh', '-l']` for the login shell the
/// terminal page runs, or `['/bin/sh', '-c', command]` for one-shot commands.
ProotRuntime buildProotShellRuntime({
  required String nativeLibDir,
  required String rootfs,
  required String home,
  required String tmp,
  required String lib,
  List<String> shell = const ['/bin/sh', '-l'],
}) {
  return ProotRuntime(
    executable: '$nativeLibDir/libproot.so',
    arguments: [
      '-0',
      '-L',
      '--kill-on-exit',
      '-r',
      rootfs,
      '-b',
      '$home:/root',
      '-b',
      '/proc',
      '-b',
      '/dev',
      '-b',
      '/sys',
      '-w',
      '/root',
      ...shell,
    ],
    environment: {
      'PROOT_TMP_DIR': tmp,
      'PROOT_LOADER': '$nativeLibDir/libproot-loader.so',
      'LD_LIBRARY_PATH': lib,
      'PATH': _guestPath,
      // The host HOME (usually `/` on Android) would otherwise escape the
      // rootfs; inside the guest the bound home is /root.
      'HOME': '/root',
      'TMPDIR': '/tmp',
      'TERM': 'xterm-256color',
      'LANG': 'en_US.UTF-8',
    },
  );
}

/// Runs CLI tools inside an Alpine rootfs through proot.
///
/// `proot` and `proot-loader` are bundled as `lib*.so` in `jniLibs` and land in
/// `nativeLibraryDir` (the only app directory where SELinux allows
/// `execute_no_trans`). The rootfs is extracted once into the app support dir,
/// then Node/npm and the three CLIs are installed on first use.
class ProotCliExecutor implements CliExecutor {
  const ProotCliExecutor({this.mirror = kDefaultAlpineMirror});

  final String mirror;

  static const _channel = MethodChannel('app.quotalens/proot');
  static const _assetParts = ['alpine-rootfs.tar.gz.part1', 'alpine-rootfs.tar.gz.part2'];

  /// Shared across every executor instance (createCliExecutor() returns a new
  /// one per call), so concurrent first fetches do not race on the same files.
  static Future<_ProotEnv>? _inflight;

  Future<_ProotEnv> _ensure() {
    final existing = _inflight;
    if (existing != null) return existing;
    final future = _ensureImpl();
    _inflight = future;
    future.whenComplete(() {
      if (identical(_inflight, future)) _inflight = null;
    });
    return future;
  }

  Future<_ProotEnv> _ensureImpl() async {
    final nativeLibDir = await _channel.invokeMethod<String>('nativeLibraryDir');
    if (nativeLibDir == null || nativeLibDir.isEmpty) {
      throw const CliUnavailable('无法获取 nativeLibraryDir（Android 专有）');
    }
    final support = await getApplicationSupportDirectory();
    final base = Directory('${support.path}/proot');
    final rootfs = Directory('${base.path}/rootfs');
    final home = Directory('${base.path}/home');
    final tmp = Directory('${base.path}/tmp');
    final libDir = Directory('${base.path}/lib');
    if (!await home.exists()) await home.create(recursive: true);
    if (!await tmp.exists()) await tmp.create(recursive: true);
    if (!await libDir.exists()) await libDir.create(recursive: true);
    // proot's NEEDED is libtalloc.so.2, but Android's jniLibs only packages
    // lib*.so. Copy it (and shmem) out with the SONAME so the linker finds it.
    final talloc = File('${libDir.path}/libtalloc.so.2');
    if (!await talloc.exists()) {
      await File('$nativeLibDir/libtalloc.so').copy(talloc.path);
    }
    final shmem = File('${libDir.path}/libandroid-shmem.so');
    if (!await shmem.exists()) {
      await File('$nativeLibDir/libandroid-shmem.so').copy(shmem.path);
    }

    // The bundled rootfs ships Node + the CLIs. `etc/alpine-release` exists in
    // every Alpine rootfs (including the old 4 MB one), so it cannot tell us
    // whether the *bundled* rootfs is extracted. Use a version marker plus a
    // probe for the CLIs, and re-extract when either is missing.
    final rootfsMarker = File('${base.path}/.rootfs-v2');
    final hasBundledClis = await File('${rootfs.path}/usr/local/bin/bl').exists();
    if (!await rootfsMarker.exists() || !hasBundledClis) {
      await rootfs.create(recursive: true);
      final archiveFile = File('${base.path}/rootfs.tar.gz');
      final sink = archiveFile.openWrite();
      try {
        for (final part in _assetParts) {
          final extracted = await _channel.invokeMethod<String>('extractAsset', {
            'name': part,
            'dest': '${base.path}/$part',
          });
          if (extracted == null) throw const CliUnavailable('无法解出 rootfs 分片');
          await for (final chunk in File(extracted).openRead()) {
            sink.add(chunk);
          }
          await File(extracted).delete().catchError((_) => File(extracted));
        }
      } finally {
        await sink.close();
      }
      var extracted = false;
      try {
        final tar = await Process.run('/system/bin/tar', [
          '-xzf',
          archiveFile.path,
          '-C',
          rootfs.path,
        ]);
        extracted = tar.exitCode == 0;
      } on ProcessException {
        extracted = false;
      }
      if (!extracted) {
        // Fallback: pure Dart extraction (slower, no mode preservation).
        // Only read the 109 MB archive into memory on this rare path.
        final bytes = await archiveFile.readAsBytes();
        final archive = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
        for (final f in archive.files) {
          final path = '${rootfs.path}/${f.name}';
          if (f.isFile) {
            final file = File(path);
            await file.create(recursive: true);
            await file.writeAsBytes(f.content);
          } else if (f.isDirectory) {
            await Directory(path).create(recursive: true);
          }
        }
      }
      try {
        await archiveFile.delete();
      } on FileSystemException {
        // ignore
      }
      await _writeRepositories(rootfs.path, mirror);
      await rootfsMarker.writeAsString('v2');
    }

    return _ProotEnv(
      nativeLibDir: nativeLibDir,
      rootfs: rootfs.path,
      home: home.path,
      tmp: tmp.path,
      lib: libDir.path,
    );
  }

  /// Resolves the proot environment (extracting the rootfs on first use) and
  /// returns everything needed to spawn an interactive login shell in a pty.
  ///
  /// This is what the terminal page uses; one-shot commands keep going through
  /// [run] / [runShell]. Unlike those it does *not* run [bootstrap]: the
  /// terminal must be usable immediately, and `apk add` is the user's job.
  Future<ProotRuntime> runtime({List<String> shell = const ['/bin/sh', '-l']}) async {
    final env = await _ensure();
    return buildProotShellRuntime(
      nativeLibDir: env.nativeLibDir,
      rootfs: env.rootfs,
      home: env.home,
      tmp: env.tmp,
      lib: env.lib,
      shell: shell,
    );
  }

  Future<void> _writeRepositories(String rootfs, String mirror) async {
    final releaseFile = File('$rootfs/etc/alpine-release');
    final version = await releaseFile.exists() ? (await releaseFile.readAsString()).trim() : '3.25';
    final parts = version.split('.');
    final majorMinor = parts.length >= 2 ? '${parts[0]}.${parts[1]}' : version;
    final repos = File('$rootfs/etc/apk/repositories');
    await repos.parent.create(recursive: true);
    await repos.writeAsString('$mirror/v$majorMinor/main\n$mirror/v$majorMinor/community\n');
  }

  /// Installs Node/npm and the three CLIs once. Idempotent via a marker file.
  Future<void> bootstrap({Duration timeout = const Duration(minutes: 20)}) async {
    final env = await _ensure();
    final marker = File('${env.home}/.bootstrap-v1');
    if (await marker.exists()) return;
    // The bundled rootfs already ships Node + the three CLIs; only bootstrap
    // when they are missing (e.g. an older/trimmed rootfs).
    final probe = await _runProot(
      env,
      'command -v bl >/dev/null && command -v arkcli >/dev/null && command -v mmx >/dev/null',
    );
    if (probe.exitCode == 0) {
      await marker.writeAsString('bundled');
      return;
    }
    final script = '''
set -e
apk update
apk add --no-cache nodejs npm
npm config set registry https://registry.npmmirror.com
npm i -g bailian-cli@2.25.0 @volcengine/ark-cli@1.0.101 mmx-cli@1.0.31
''';
    final install = await _runProot(env, script, timeout: timeout);
    // Only remember a *verified* install; a failed one must be retried.
    if (install.exitCode != 0) return;
    final verify = await _runProot(
      env,
      'command -v bl >/dev/null && command -v arkcli >/dev/null && command -v mmx >/dev/null',
    );
    if (verify.exitCode == 0) {
      await marker.writeAsString('installed');
    }
  }

  Future<CliResult> _runProot(
    _ProotEnv env,
    String command, {
    Duration timeout = const Duration(seconds: 180),
    Map<String, String>? extraEnv,
  }) async {
    try {
      final runtime = buildProotShellRuntime(
        nativeLibDir: env.nativeLibDir,
        rootfs: env.rootfs,
        home: env.home,
        tmp: env.tmp,
        lib: env.lib,
        shell: const ['/bin/sh'],
      );
      final result = await Process.run(
        runtime.executable,
        [...runtime.arguments, '-c', command],
        environment: {...runtime.environment, ...?extraEnv},
      ).timeout(timeout);
      return CliResult(
        exitCode: result.exitCode,
        stdout: result.stdout as String,
        stderr: result.stderr as String,
      );
    } on TimeoutException {
      return const CliResult(exitCode: -1, stdout: '', stderr: 'proot timed out');
    } on ProcessException catch (e) {
      return CliResult(exitCode: 127, stdout: '', stderr: e.message);
    } on CliUnavailable catch (e) {
      return CliResult(exitCode: 127, stdout: '', stderr: e.message);
    }
  }

  @override
  Future<CliResult> run(
    String program,
    List<String> args, {
    Duration timeout = const Duration(seconds: 180),
    Map<String, String>? environment,
  }) async {
    try {
      final env = await _ensure();
      if (program == 'bl' || program == 'arkcli' || program == 'mmx') {
        await bootstrap();
      }
      final command = [program, ...args].map(_quote).join(' ');
      return await _runProot(env, command, timeout: timeout, extraEnv: environment);
    } on CliUnavailable catch (e) {
      return CliResult(exitCode: 127, stdout: '', stderr: e.message);
    }
  }

  /// Runs an arbitrary shell command inside the proot environment.
  @override
  Future<CliResult> runShell(
    String command, {
    Duration timeout = const Duration(seconds: 120),
  }) async {
    try {
      final env = await _ensure();
      await bootstrap();
      return await _runProot(env, command, timeout: timeout);
    } on CliUnavailable catch (e) {
      return CliResult(exitCode: 127, stdout: '', stderr: e.message);
    }
  }

  /// Reports installed vs latest versions of the three bundled CLIs.
  @override
  Future<String> checkUpdates() async {
    try {
      final env = await _ensure();
      await bootstrap();
      final r = await _runProot(
        env,
        'echo "== installed =="; bl --version; arkcli --version; mmx --version; '
        'echo "== latest (npm) =="; '
        'for p in bailian-cli @volcengine/ark-cli mmx-cli; do '
        'printf "%s " "\$p"; npm view "\$p" version 2>/dev/null || echo "?"; done',
        timeout: const Duration(seconds: 120),
      );
      return '${r.stdout}${r.stderr}'.trim();
    } on CliUnavailable catch (e) {
      return e.message;
    }
  }

  /// Upgrades the three bundled CLIs to their latest npm versions.
  @override
  Future<String> upgradeAll() async {
    try {
      final env = await _ensure();
      final r = await _runProot(
        env,
        'npm i -g bailian-cli@latest @volcengine/ark-cli@latest mmx-cli@latest 2>&1 | tail -20',
        timeout: const Duration(minutes: 10),
      );
      return '${r.stdout}${r.stderr}'.trim();
    } on CliUnavailable catch (e) {
      return e.message;
    }
  }

  @override
  Future<String> selfTest() async {
    try {
      await bootstrap();
      final r = await run('bl', ['--version'], timeout: const Duration(seconds: 60));
      final a = await run('arkcli', ['--version'], timeout: const Duration(seconds: 60));
      final m = await run('mmx', ['--version'], timeout: const Duration(seconds: 60));
      return [
        'bl: ${r.stdout.trim()}${r.stderr.trim()}',
        'arkcli: ${a.stdout.trim()}${a.stderr.trim()}',
        'mmx: ${m.stdout.trim()}${m.stderr.trim()}',
      ].join('\n');
    } on CliUnavailable catch (e) {
      return e.message;
    }
  }

  static String _quote(String s) => "'${s.replaceAll("'", "'\\''")}'";
}

class _ProotEnv {
  const _ProotEnv({
    required this.nativeLibDir,
    required this.rootfs,
    required this.home,
    required this.tmp,
    required this.lib,
  });

  final String nativeLibDir;
  final String rootfs;
  final String home;
  final String tmp;
  final String lib;
}

class CliUnavailable implements Exception {
  const CliUnavailable(this.message);
  final String message;

  @override
  String toString() => message;
}
