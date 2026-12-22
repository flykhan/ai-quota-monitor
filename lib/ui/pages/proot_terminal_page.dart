import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../../app/design/glass.dart';
import '../../app/design/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../services/proot_executor.dart';

/// The subset of `Pty` the terminal page needs.
///
/// [Pty] is wrapped by [_PtySession]; tests inject a fake because `Pty.start`
/// loads a native library that only exists in an Android build.
abstract interface class PtySession {
  /// Raw bytes written by the guest program (stdout + stderr, merged).
  Stream<Uint8List> get output;

  /// Completes with the exit code once the guest process is gone.
  Future<int> get exitCode;

  /// Sends keystrokes / pasted text to the guest.
  void write(Uint8List data);

  /// New terminal size, in rows and columns.
  void resize(int rows, int columns);

  /// Terminates the guest process.
  void kill();
}

/// Starts the proot login shell in a pty.
///
/// [rows] / [columns] are only the *initial* size: once the terminal has laid
/// out, xterm reports the exact grid and the page calls [PtySession.resize].
typedef PtyStarter = Future<PtySession> Function({
  required ProotRuntime runtime,
  required int rows,
  required int columns,
});

/// Production [PtyStarter]: spawns `proot … /bin/sh -l` on a real pty.
Future<PtySession> startProotPty({
  required ProotRuntime runtime,
  required int rows,
  required int columns,
}) async {
  return _PtySession(
    Pty.start(
      runtime.executable,
      arguments: runtime.arguments,
      environment: runtime.environment,
      rows: rows,
      columns: columns,
    ),
  );
}

class _PtySession implements PtySession {
  _PtySession(this._pty);

  final Pty _pty;

  @override
  Stream<Uint8List> get output => _pty.output;

  @override
  Future<int> get exitCode => _pty.exitCode;

  @override
  void write(Uint8List data) => _pty.write(data);

  @override
  void resize(int rows, int columns) => _pty.resize(rows, columns);

  @override
  void kill() {
    _pty.kill();
  }
}

/// Terminal grid that fits [size] for [style].
///
/// Only used for the *initial* pty size: xterm re-measures the real cell size
/// on layout and reports the exact grid through `Terminal.onResize`.
({int rows, int columns}) terminalGrid(Size size, TerminalStyle style) {
  final cellWidth = style.fontSize * 0.6;
  final cellHeight = style.fontSize * style.height;
  final width = size.width.isFinite ? size.width : cellWidth * 80;
  final height = size.height.isFinite ? size.height : cellHeight * 24;
  return (
    rows: math.max(1, (height / cellHeight).floor()),
    columns: math.max(1, (width / cellWidth).floor()),
  );
}

/// Full-screen pty terminal for the Android proot environment.
///
/// This is a real terminal: `proot … /bin/sh -l` runs on a pseudo terminal
/// ([Pty.start]) and is rendered by xterm's [TerminalView], so interactive
/// programs (`apk add`, `vi`, `top`, `less`, …) behave normally. The page no
/// longer goes through `AppController.runProotShell` (one `sh -c` per line).
class ProotTerminalPage extends StatefulWidget {
  const ProotTerminalPage({
    super.key,
    this.mirror = kDefaultAlpineMirror,
    this.runtimeLoader,
    this.ptyStarter,
  });

  /// apk mirror written into the rootfs when it has to be extracted first.
  final String mirror;

  /// Test seams. Production resolves the proot rootfs and starts a real pty.
  final Future<ProotRuntime> Function()? runtimeLoader;
  final PtyStarter? ptyStarter;

  @override
  State<ProotTerminalPage> createState() => _ProotTerminalPageState();
}

class _ProotTerminalPageState extends State<ProotTerminalPage> {
  static const _textStyle = TerminalStyle(fontSize: 13, height: 1.25);

  late final TerminalController _controller;
  late final Terminal _terminal;
  StreamSubscription<String>? _output;
  PtySession? _pty;
  ({int rows, int columns}) _grid = (rows: 24, columns: 80);
  Object? _error;
  int? _exitCode;
  bool _starting = true;

  @override
  void initState() {
    super.initState();
    _controller = TerminalController();
    _terminal = Terminal(maxLines: 10000, onOutput: _sendToGuest, onResize: _onTerminalResize);
    unawaited(_start());
  }

  @override
  void dispose() {
    final output = _output;
    if (output != null) unawaited(output.cancel());
    _pty?.kill();
    // `Terminal` has no dispose(): it is a plain notifier owned by this page.
    _controller.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final loader = widget.runtimeLoader ?? _loadRuntime;
    final starter = widget.ptyStarter ?? startProotPty;
    try {
      final runtime = await loader();
      final pty = await starter(runtime: runtime, rows: _grid.rows, columns: _grid.columns);
      if (!mounted) {
        pty.kill();
        return;
      }
      final l = AppLocalizations.of(context);
      setState(() {
        _pty = pty;
        _starting = false;
        _error = null;
        _exitCode = null;
      });
      // The pty may have been created before the first layout, so make sure it
      // matches the grid xterm measured.
      pty.resize(_grid.rows, _grid.columns);
      _output = pty.output.cast<List<int>>().transform(const Utf8Decoder()).listen((data) {
        // Ignore stragglers from a pty that was replaced by a restart.
        if (!mounted || !identical(_pty, pty) || data.isEmpty) return;
        _terminal.write(data);
      });
      unawaited(pty.exitCode.then((code) => _onGuestExit(pty, code)));
      _terminal.write('\r\n${l.linuxEnvTerminalWelcome}\r\n');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _starting = false;
      });
    }
  }

  Future<ProotRuntime> _loadRuntime() => ProotCliExecutor(mirror: widget.mirror).runtime();

  void _onGuestExit(PtySession pty, int code) {
    // A pty killed by a restart must not report its exit code.
    if (!mounted || !identical(_pty, pty)) return;
    setState(() => _exitCode = code);
  }

  void _onTerminalResize(int columns, int rows, int pixelWidth, int pixelHeight) {
    // Called by xterm while laying out; no setState, the frame is already
    // being built.
    _grid = (rows: rows, columns: columns);
    _pty?.resize(rows, columns);
  }

  void _sendToGuest(String data) {
    final pty = _pty;
    if (pty == null || data.isEmpty) return;
    pty.write(Uint8List.fromList(utf8.encode(data)));
  }

  /// Clears the screen and the scrollback without touching the shell.
  void _clearScreen() {
    _controller.clearSelection();
    _terminal.write('\x1b[2J\x1b[3J\x1b[H');
  }

  void _restart() {
    final output = _output;
    _output = null;
    // Cancelling can wait on the transformer's sink, so it must not block the
    // restart: fire and forget.
    if (output != null) unawaited(output.cancel());
    final pty = _pty;
    _pty = null;
    pty?.kill();
    if (!mounted) return;
    setState(() {
      _starting = true;
      _error = null;
      _exitCode = null;
    });
    unawaited(_start());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.linuxEnvTerminalTitle),
        actions: [
          IconButton(
            tooltip: l.linuxEnvTerminalClear,
            onPressed: _clearScreen,
            icon: const Icon(Icons.layers_clear_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x1, Sp.x4, Sp.x2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.info_outline, size: 14, color: g.accentEnd),
                  ),
                  const SizedBox(width: Sp.x2),
                  Expanded(
                    child: Text(
                      l.linuxEnvTerminalHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Sp.x3, 0, Sp.x3, Sp.x3),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _grid = terminalGrid(constraints.biggest, _textStyle);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: g.fillSubtle,
                        borderRadius: BorderRadius.circular(Rd.lg),
                        border: Border.all(color: g.hairline),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Rd.lg),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: TerminalView(
                                _terminal,
                                controller: _controller,
                                autofocus: true,
                                textStyle: _textStyle,
                                padding: const EdgeInsets.all(Sp.x3),
                              ),
                            ),
                            if (_starting) const Positioned.fill(child: _StartingOverlay()),
                            if (_error != null)
                              Positioned.fill(
                                child: _ErrorOverlay(error: _error!, onRetry: _restart),
                              ),
                            if (_exitCode case final code?)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: _ExitedBar(code: code, onRestart: _restart),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartingOverlay extends StatelessWidget {
  const _StartingOverlay();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(height: Sp.x3),
            Text(
              l.linuxEnvTerminalStarting,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Sp.x6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(height: Sp.x2),
              Text(l.linuxEnvTerminalError, style: theme.textTheme.titleSmall),
              const SizedBox(height: Sp.x2),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
              ),
              const SizedBox(height: Sp.x4),
              GlassButton(
                kind: GlassButtonKind.secondary,
                compact: true,
                icon: Icons.refresh,
                label: l.linuxEnvTerminalRetry,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExitedBar extends StatelessWidget {
  const _ExitedBar({required this.code, required this.onRestart});

  final int code;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x2, Sp.x2),
        child: Row(
          children: [
            Expanded(child: Text(l.linuxEnvTerminalExited(code), style: theme.textTheme.bodySmall)),
            GlassButton(
              kind: GlassButtonKind.ghost,
              compact: true,
              icon: Icons.refresh,
              label: l.linuxEnvTerminalRestart,
              onPressed: onRestart,
            ),
          ],
        ),
      ),
    );
  }
}
