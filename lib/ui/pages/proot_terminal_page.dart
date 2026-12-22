import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/design/glass.dart';
import '../../app/design/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_controller.dart';

/// Minimal terminal for the Android proot environment.
///
/// Commands run through [AppController.runProotShell] (`/bin/sh -c`), so it is
/// a command runner rather than a full pty: interactive programs that need a
/// tty (vim, top) will not behave, but every CLI and shell built-in works.
class ProotTerminalPage extends StatefulWidget {
  const ProotTerminalPage({super.key});

  @override
  State<ProotTerminalPage> createState() => _ProotTerminalPageState();
}

class _ProotTerminalPageState extends State<ProotTerminalPage> {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _lines = <String>[];
  bool _busy = false;

  @override
  void dispose() {
    _scroll.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _run(String raw) async {
    final command = raw.trim();
    if (command.isEmpty || _busy) return;
    setState(() {
      _lines.add('\$ $command');
      _busy = true;
    });
    _input.clear();
    _jump();
    final c = context.read<AppController>();
    String out;
    try {
      out = await c.runProotShell(command);
    } catch (e) {
      out = '$e';
    }
    if (!mounted) return;
    setState(() {
      if (out.isNotEmpty) _lines.addAll(out.split('\n'));
      _busy = false;
    });
    _jump();
  }

  void _jump() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.curve,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_lines.isEmpty) _lines.add(l.linuxEnvTerminalWelcome);
    final theme = Theme.of(context);
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(title: Text(l.linuxEnvTerminalTitle)),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, 0),
              decoration: BoxDecoration(
                color: g.fillSubtle,
                borderRadius: BorderRadius.circular(Rd.lg),
                border: Border.all(color: g.hairline),
              ),
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(Sp.x4),
                itemCount: _lines.length,
                itemBuilder: (context, i) => SelectableText(
                  _lines[i],
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.45,
                    color: _lines[i].startsWith(r'$ ') ? g.accentEnd : null,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, Sp.x3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _focus.requestFocus(),
                      child: TextField(
                        controller: _input,
                        focusNode: _focus,
                        autofocus: true,
                        enabled: !_busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _run,
                        style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l.linuxEnvTerminalHint,
                          prefixText: r'$ ',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Sp.x2),
                  GlassButton(
                    kind: GlassButtonKind.primary,
                    compact: true,
                    icon: Icons.keyboard_return,
                    onPressed: _busy ? null : () => _run(_input.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
