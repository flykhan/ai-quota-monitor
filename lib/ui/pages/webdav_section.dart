import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/design/glass.dart';
import '../../app/design/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backup_crypto.dart';
import '../../services/backup_service.dart';
import '../../services/webdav_client.dart';
import '../../state/app_controller.dart';
import '../../state/settings.dart';

/// WebDAV backup / restore section of the settings page.
///
/// The WebDAV URL and user name live in [AppSettings]; the WebDAV password is
/// kept in the system secure store. The backup password is asked for on every
/// run and never stored.
class WebDavSection extends StatefulWidget {
  const WebDavSection({super.key});

  @override
  State<WebDavSection> createState() => _WebDavSectionState();
}

class _WebDavSectionState extends State<WebDavSection> {
  /// Collection inside the WebDAV account that holds the backups.
  static const String _backupDir = 'quotalens';

  late final AppController _controller;
  late final TextEditingController _url;
  late final TextEditingController _username;
  late final TextEditingController _password;
  bool _passwordEdited = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller = context.read<AppController>();
    _url = TextEditingController(text: _controller.settings.webdavUrl);
    _username = TextEditingController(text: _controller.settings.webdavUsername);
    _password = TextEditingController();
    unawaited(_loadPassword());
  }

  Future<void> _loadPassword() async {
    final stored = await _controller.persistence.loadWebdavPassword();
    if (!mounted || stored == null || stored.isEmpty) return;
    _password.text = stored;
  }

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- helpers

  static Uri? _parseBaseUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme) return null;
    // Basic auth must never travel in clear text. Allow plain HTTP only for
    // loopback / emulator hosts used during development.
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && _isLocalOrPrivate(uri.host))) return null;
    return uri;
  }

  /// Loopback, emulator and RFC1918 hosts may use plain HTTP (home LAN).
  static bool _isLocalOrPrivate(String host) {
    if (host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2') return true;
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    if (a == null || b == null) return false;
    return a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
  }

  String _errorText(Object error, AppLocalizations l) {
    if (error is WebDavException) return error.message;
    if (error is BackupCryptoException) return error.message;
    return '${l.webdavActionFailed}（${error.runtimeType}）';
  }

  /// Saves the current fields and returns the parsed base URI (null when the
  /// URL is missing or not http(s)).
  Future<Uri?> _prepare() async {
    final raw = _url.text.trim();
    final uri = _parseBaseUri(raw);
    if (uri == null) return null;
    await _controller.saveWebdavConfig(
      url: raw,
      username: _username.text.trim(),
      password: _passwordEdited ? _password.text : null,
    );
    return uri;
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await _controller.saveWebdavConfig(
      url: _url.text.trim(),
      username: _username.text.trim(),
      password: _passwordEdited ? _password.text : null,
    );
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l.webdavSaved)));
  }

  // ------------------------------------------------------------- backup

  Future<void> _backup() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final uri = await _prepare();
    if (!mounted) return;
    if (uri == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.webdavUrlRequired)));
      return;
    }
    final password = await _askPassword(confirm: true);
    if (password == null || !mounted) return;
    setState(() => _busy = true);
    final client = WebDavClient(
      baseUri: uri,
      username: _username.text.trim(),
      password: _password.text,
    );
    try {
      final bytes = await buildEncryptedBundle(_controller, password);
      await client.ensureCollection(_backupDir);
      final name = backupFileName(DateTime.now());
      await client.put('$_backupDir/$name', bytes);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('${l.backupDone}：$name')));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------- restore

  Future<void> _restore() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final uri = await _prepare();
    if (!mounted) return;
    if (uri == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.webdavUrlRequired)));
      return;
    }
    setState(() => _busy = true);
    final client = WebDavClient(
      baseUri: uri,
      username: _username.text.trim(),
      password: _password.text,
    );
    try {
      await client.ensureCollection(_backupDir);
      final files = (await client.list(
        _backupDir,
      )).where((f) => f.toLowerCase().endsWith('.json')).toList()..sort((a, b) => b.compareTo(a));
      if (!mounted) return;
      if (files.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l.restoreNoFiles)));
        return;
      }
      final picked = await _pickFile(files);
      if (picked == null || !mounted) return;
      final password = await _askPassword(confirm: false);
      if (password == null || !mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.restoreDownloading)));
      final bytes = await client.get('$_backupDir/$picked');
      final report = await restoreFromBytes(
        controller: _controller,
        bytes: bytes,
        password: password,
        isDesktop: isDesktopPlatform,
      );
      if (!mounted) return;
      await _showReport(report);
      // Restored accounts should show up right away, not on the next timer tick.
      if (report.hasChanges) unawaited(_controller.refresh(queueIfBusy: true));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _pickFile(List<String> files) {
    final l = AppLocalizations.of(context);
    return showGlassDialog<String>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        title: Text(l.restorePickFile),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final file in files)
              ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined, size: 18),
                title: Text(file),
                onTap: () => Navigator.pop(dialogContext, file),
              ),
          ],
        ),
        actions: [
          GlassButton(
            kind: GlassButtonKind.ghost,
            label: l.cancel,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    );
  }

  Future<String?> _askPassword({required bool confirm}) => showGlassDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PasswordDialog(confirm: confirm),
  );

  Future<void> _showReport(RestoreReport report) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lines = <Widget>[];
    final error = report.error;
    if (error != null) {
      lines.add(Text(error, style: TextStyle(color: theme.colorScheme.error)));
    }
    if (report.restored.isNotEmpty) {
      lines.add(Text(l.restoreReportRestored(report.restored.length)));
    }
    if (report.settingsRestored) lines.add(Text(l.restoreReportSettings));
    for (final item in report.skipped) {
      lines.add(Text(l.restoreReportSkipped(item)));
    }
    if (lines.isEmpty) lines.add(Text(l.restoreNothing));
    return showGlassDialog<void>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        width: 460,
        title: Text(l.restoreReportTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: lines,
        ),
        actions: [
          GlassButton(
            kind: GlassButtonKind.primary,
            label: l.confirm,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(l.sectionWebdav),
          GlassCard(
            child: Column(
              children: [
                ListTile(title: Text(l.sectionWebdav), subtitle: Text(l.webdavHint)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.x4, 0, Sp.x4, Sp.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _url,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          labelText: l.webdavUrl,
                          hintText: l.webdavUrlHint,
                        ),
                      ),
                      const SizedBox(height: Sp.x2),
                      TextField(
                        controller: _username,
                        decoration: InputDecoration(labelText: l.webdavUsername),
                      ),
                      const SizedBox(height: Sp.x2),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        onChanged: (_) => _passwordEdited = true,
                        decoration: InputDecoration(
                          labelText: l.webdavPassword,
                          helperText: l.webdavPasswordHint,
                        ),
                      ),
                      const SizedBox(height: Sp.x3),
                      Wrap(
                        spacing: Sp.x2,
                        runSpacing: Sp.x2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          GlassButton(label: l.webdavSave, onPressed: _busy ? null : _save),
                          GlassButton(
                            kind: GlassButtonKind.primary,
                            icon: Icons.backup_outlined,
                            label: l.backupToWebdav,
                            onPressed: _busy ? null : _backup,
                          ),
                          GlassButton(
                            icon: Icons.restore,
                            label: l.restoreFromWebdav,
                            onPressed: _busy ? null : _restore,
                          ),
                          if (_busy)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for the backup password (twice when creating a backup).
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});

  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _first = TextEditingController();
  final TextEditingController _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context);
    final value = _first.text;
    if (value.isEmpty) {
      setState(() => _error = l.backupPasswordEmpty);
      return;
    }
    if (widget.confirm && value != _second.text) {
      setState(() => _error = l.passwordsDoNotMatch);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return GlassDialog(
      title: Text(widget.confirm ? l.backupPasswordTitle : l.restorePasswordTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _first,
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(labelText: l.backupPassword),
          ),
          if (widget.confirm) ...[
            const SizedBox(height: Sp.x3),
            TextField(
              controller: _second,
              obscureText: true,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: l.confirmBackupPassword),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: Sp.x2),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        GlassButton(
          kind: GlassButtonKind.ghost,
          label: l.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        GlassButton(kind: GlassButtonKind.primary, label: l.confirm, onPressed: _submit),
      ],
    );
  }
}
