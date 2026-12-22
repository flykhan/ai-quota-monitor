import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/l10n/app_localizations.dart';
import 'package:token_bar/services/proot_executor.dart';
import 'package:token_bar/ui/pages/proot_terminal_page.dart';
import 'package:xterm/xterm.dart';

const _zh = Locale('zh', 'CN');

const _nativeLibDir = '/data/app/~~test/lib/arm64';
const _rootfs = '/data/user/0/app.quotalens.android/support/proot/rootfs';
const _home = '/data/user/0/app.quotalens.android/support/proot/home';
const _tmp = '/data/user/0/app.quotalens.android/support/proot/tmp';
const _lib = '/data/user/0/app.quotalens.android/support/proot/lib';

final _runtime = buildProotShellRuntime(
  nativeLibDir: _nativeLibDir,
  rootfs: _rootfs,
  home: _home,
  tmp: _tmp,
  lib: _lib,
);

MaterialApp _app({required Widget home}) => MaterialApp(
  locale: _zh,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: home,
);

/// In-memory stand-in for `Pty`: `Pty.start` loads a native library that only
/// exists in an Android build.
class _FakePty implements PtySession {
  final _output = StreamController<Uint8List>();
  final _exit = Completer<int>();
  final writes = <String>[];
  final resizes = <({int rows, int columns})>[];
  bool killed = false;

  @override
  Stream<Uint8List> get output => _output.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  void write(Uint8List data) => writes.add(utf8.decode(data));

  @override
  void resize(int rows, int columns) => resizes.add((rows: rows, columns: columns));

  @override
  void kill() => killed = true;

  void emit(String text) => _output.add(Uint8List.fromList(utf8.encode(text)));

  void exit(int code) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  Future<void> dispose() => _output.close();
}

void main() {
  group('buildProotShellRuntime', () {
    test('spawns the bundled proot with a login shell', () {
      expect(_runtime.executable, '$_nativeLibDir/libproot.so');
      expect(_runtime.arguments, [
        '-0',
        '-L',
        '--kill-on-exit',
        '-r',
        _rootfs,
        '-b',
        '$_home:/root',
        '-b',
        '/proc',
        '-b',
        '/dev',
        '-b',
        '/sys',
        '-w',
        '/root',
        '/bin/sh',
        '-l',
      ]);
    });

    test('keeps the Android host environment out of the guest', () {
      final env = _runtime.environment;
      expect(env['PATH'], '/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin');
      expect(env['PATH'], isNot(contains('/system/bin')));
      expect(env['HOME'], '/root');
      expect(env['TMPDIR'], '/tmp');
      expect(env['PROOT_TMP_DIR'], _tmp);
      expect(env['PROOT_LOADER'], '$_nativeLibDir/libproot-loader.so');
      expect(env['LD_LIBRARY_PATH'], _lib);
      expect(env['TERM'], 'xterm-256color');
      expect(env['LANG'], 'en_US.UTF-8');
    });

    test('one-shot commands reuse the same argv with -c', () {
      final oneShot = buildProotShellRuntime(
        nativeLibDir: _nativeLibDir,
        rootfs: _rootfs,
        home: _home,
        tmp: _tmp,
        lib: _lib,
        shell: const ['/bin/sh', '-c', 'apk add vim'],
      );
      final prefix = _runtime.arguments.sublist(0, _runtime.arguments.length - 2);
      expect(oneShot.arguments.sublist(0, prefix.length), prefix);
      expect(oneShot.arguments.sublist(prefix.length), ['/bin/sh', '-c', 'apk add vim']);
    });
  });

  group('terminalGrid', () {
    const style = TerminalStyle(fontSize: 10, height: 1.0); // cell = 6 x 10 px

    test('fits the available size', () {
      expect(terminalGrid(const Size(300, 200), style), (rows: 20, columns: 50));
    });

    test('never reports less than one cell', () {
      expect(terminalGrid(Size.zero, style), (rows: 1, columns: 1));
    });

    test('falls back to 24x80 for unbounded constraints', () {
      expect(
        terminalGrid(const Size(double.infinity, double.infinity), style),
        (rows: 24, columns: 80),
      );
    });
  });

  group('ProotTerminalPage', () {
    testWidgets('starts a pty, streams guest output and forwards input', (tester) async {
      final pty = _FakePty();
      addTearDown(pty.dispose);
      ProotRuntime? startedWith;
      (int, int)? startedSize;

      await tester.pumpWidget(
        _app(
          home: ProotTerminalPage(
            runtimeLoader: () async => _runtime,
            ptyStarter: ({
              required ProotRuntime runtime,
              required int rows,
              required int columns,
            }) async {
              startedWith = runtime;
              startedSize = (rows, columns);
              return pty;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(startedWith, same(_runtime));
      expect(startedSize, isNotNull);
      expect(startedSize!.$1, greaterThan(0));
      expect(startedSize!.$2, greaterThan(0));
      expect(find.text('Linux 终端'), findsOneWidget);
      expect(find.byType(TerminalView), findsOneWidget);
      // The page resizes the pty to the grid xterm measured.
      expect(pty.resizes, isNotEmpty);
      expect(pty.resizes.last.rows, greaterThan(0));
      expect(pty.killed, isFalse);

      final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
      expect(terminal.buffer.getText(), contains('QuotaLens Linux'));

      // Guest output is decoded (UTF-8) and written into the terminal buffer.
      pty.emit('hello from alpine 你好\r\n');
      await tester.pump();
      expect(terminal.buffer.getText(), contains('hello from alpine 你好'));

      // Keystrokes from the on-screen keyboard go back to the pty.
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'ls\n'));
      await tester.pump();
      expect(pty.writes, contains('ls\n'));
    });

    testWidgets('the clear button wipes the screen and scrollback', (tester) async {
      final pty = _FakePty();
      addTearDown(pty.dispose);

      await tester.pumpWidget(
        _app(
          home: ProotTerminalPage(
            runtimeLoader: () async => _runtime,
            ptyStarter: ({required runtime, required rows, required columns}) async => pty,
          ),
        ),
      );
      await tester.pumpAndSettle();

      pty.emit('throwaway output\r\n');
      await tester.pump();
      final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
      expect(terminal.buffer.getText(), contains('throwaway output'));

      await tester.tap(find.byTooltip('清屏'));
      await tester.pump();
      expect(terminal.buffer.getText().trim(), isEmpty);
    });

    testWidgets('shows the error and retries when the pty cannot start', (tester) async {
      var attempts = 0;
      final pty = _FakePty();
      addTearDown(pty.dispose);

      await tester.pumpWidget(
        _app(
          home: ProotTerminalPage(
            runtimeLoader: () async => _runtime,
            ptyStarter: ({required runtime, required rows, required columns}) async {
              attempts++;
              if (attempts == 1) throw StateError('Failed to create PTY: no /dev/ptmx');
              return pty;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('终端启动失败'), findsOneWidget);
      expect(find.textContaining('Failed to create PTY'), findsOneWidget);
      expect(find.byType(TerminalView), findsOneWidget);

      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('终端启动失败'), findsNothing);
    });

    testWidgets('reports the exit code and restarts the shell', (tester) async {
      final pty = _FakePty();
      addTearDown(pty.dispose);
      var starts = 0;

      await tester.pumpWidget(
        _app(
          home: ProotTerminalPage(
            runtimeLoader: () async => _runtime,
            ptyStarter: ({required runtime, required rows, required columns}) async {
              starts++;
              return pty;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(starts, 1);

      pty.exit(3);
      await tester.pumpAndSettle();
      expect(find.text('会话已结束（退出码 3）'), findsOneWidget);

      await tester.tap(find.text('重新启动'));
      await tester.pumpAndSettle();
      expect(starts, 2);
      expect(pty.killed, isTrue);
      expect(find.text('会话已结束（退出码 3）'), findsNothing);
    });

    testWidgets('kills the pty when the page is disposed', (tester) async {
      final pty = _FakePty();
      addTearDown(pty.dispose);

      await tester.pumpWidget(
        _app(
          home: ProotTerminalPage(
            runtimeLoader: () async => _runtime,
            ptyStarter: ({required runtime, required rows, required columns}) async => pty,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(pty.killed, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(pty.killed, isTrue);
    });
  });
}