import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/design/glass.dart';
import '../../app/design/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../services/backup_crypto.dart';
import '../../services/backup_service.dart';
import '../../services/backup_store.dart';
import '../../services/webdav_client.dart';
import '../../state/app_controller.dart';
import '../../state/settings.dart';

/// Local and WebDAV encrypted backups as a two-level tree.
///
/// Root 「备份」 → 「本地备份（N）」 (`<app support>/backups/*.qbackup`) and,
/// when a WebDAV URL is configured, 「WebDAV 备份（N）」 (the `quotalens`
/// collection, listed when the node is expanded). Every entry offers restore /
/// export / delete; the backup password is asked for each time and never stored.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.store});

  /// Injectable for tests: a store backed by a temporary directory instead of
  /// the real app support directory.
  final BackupStore? store;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  /// Collection inside the WebDAV account that holds the backups.
  static const String _webdavDir = 'quotalens';

  late final AppController _controller;
  late final BackupStore _store;

  List<BackupEntry> _local = const <BackupEntry>[];
  List<BackupEntry> _webdav = const <BackupEntry>[];
  bool _loadingLocal = true;
  bool _loadingWebdav = false;
  bool _webdavLoaded = false;
  bool _busy = false;
  String? _localError;
  String? _webdavError;

  /// Whether the push animation is over. The folder listing only starts then:
  /// disk work on the first frame competes with the route transition.
  bool _ready = false;
  Animation<double>? _routeAnimation;
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _controller = context.read<AppController>();
    _store = widget.store ?? BackupStore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready || _routeAnimation != null) return;
    final route = ModalRoute.of(context);
    final animation = route?.animation;
    // A route is built once while still offstage with a fake "already complete"
    // animation: only trust `completed` when the route is on stage.
    if (route == null || animation == null || (!route.offstage && animation.isCompleted)) {
      _markReady();
      return;
    }
    _route = route;
    _routeAnimation = animation..addStatusListener(_onRouteStatus);
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || (_route?.offstage ?? false)) return;
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _routeAnimation = null;
    if (mounted) setState(_markReady);
  }

  void _markReady() {
    if (_ready) return;
    _ready = true;
    unawaited(_loadLocal());
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    super.dispose();
  }

  // ------------------------------------------------------------- loading

  Future<void> _loadLocal() async {
    final l = AppLocalizations.of(context);
    try {
      final entries = await _store.listLocal();
      if (!mounted) return;
      setState(() {
        _local = entries;
        _localError = null;
        _loadingLocal = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _localError = _errorText(error, l);
        _loadingLocal = false;
      });
    }
  }

  Future<void> _loadWebdav(AppLocalizations l) async {
    setState(() {
      _loadingWebdav = true;
      _webdavLoaded = true;
      _webdavError = null;
    });
    final client = await _openWebdav();
    if (client == null) {
      if (!mounted) return;
      setState(() {
        _loadingWebdav = false;
        _webdavError = l.webdavUrlRequired;
      });
      return;
    }
    try {
      await client.ensureCollection(_webdavDir);
      final names = await client.list(_webdavDir);
      final entries = <BackupEntry>[];
      for (final name in names) {
        final lower = name.toLowerCase();
        if (!lower.endsWith('.json') && !lower.endsWith('.$kBackupExtension')) continue;
        // PROPFIND only yields names, so there is no date / size to show.
        entries.add(
          BackupEntry(
            name: name,
            createdAt: DateTime.fromMillisecondsSinceEpoch(0),
            size: 0,
            source: BackupSource.webdav,
          ),
        );
      }
      // Names are date-stamped, so a reverse name sort is newest first.
      entries.sort((a, b) => b.name.compareTo(a.name));
      if (!mounted) return;
      setState(() {
        _webdav = entries;
        _loadingWebdav = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _webdavError = _errorText(error, l);
        _loadingWebdav = false;
      });
    } finally {
      client.close();
    }
  }

  Future<void> _refreshAll() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _loadingLocal = true;
      _localError = null;
    });
    await _loadLocal();
    if (_webdavLoaded && _controller.settings.webdavUrl.trim().isNotEmpty) {
      await _loadWebdav(l);
    }
  }

  Future<WebDavClient?> _openWebdav() async {
    final uri = parseWebdavBaseUri(_controller.settings.webdavUrl);
    if (uri == null) return null;
    final stored = await _controller.persistence.loadWebdavPassword();
    return WebDavClient(
      baseUri: uri,
      username: _controller.settings.webdavUsername,
      password: stored ?? '',
    );
  }

  // ------------------------------------------------------------- actions

  Future<void> _newLocalBackup() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final password = await _askPassword(confirm: true);
    if (password == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await buildEncryptedBundle(_controller, password);
      final entry = await _store.saveLocal(bytes);
      await _loadLocal();
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupSaved(entry.name))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFile() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      final file = (result == null || result.files.isEmpty) ? null : result.files.first;
      if (file == null) return; // cancelled
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l.backupImportFailed)));
        return;
      }
      if (!mounted) return;
      final entry = await _store.saveLocal(bytes, name: file.name);
      await _loadLocal();
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupImportDone(entry.name))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    }
  }

  Future<void> _restoreLocal(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await _store.readLocal(entry.name);
      if (!mounted) return;
      final password = await _askPassword(confirm: false);
      if (password == null || !mounted) return;
      await _applyRestore(l, bytes, password);
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    }
  }

  Future<void> _exportLocal(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await _store.readLocal(entry.name);
      if (!mounted) return;
      await _exportBytes(l, bytes, entry.name, existingPath: entry.path);
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    }
  }

  Future<void> _deleteLocal(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await _confirmDelete(l, entry.name)) return;
    try {
      await _store.deleteLocal(entry.name);
      await _loadLocal();
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupDeleted(entry.name))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    }
  }

  Future<void> _restoreWebdav(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    final client = await _openWebdav();
    if (client == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.webdavUrlRequired)));
      return;
    }
    Uint8List bytes;
    try {
      bytes = await client.get('$_webdavDir/${entry.name}');
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
      }
      return;
    } finally {
      client.close();
    }
    if (!mounted) return;
    final password = await _askPassword(confirm: false);
    if (password == null || !mounted) return;
    await _applyRestore(l, bytes, password);
  }

  Future<void> _downloadWebdav(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!localBackupSupported) {
      messenger.showSnackBar(SnackBar(content: Text(l.backupUnsupported)));
      return;
    }
    final client = await _openWebdav();
    if (client == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.webdavUrlRequired)));
      return;
    }
    try {
      final bytes = await client.get('$_webdavDir/${entry.name}');
      final stored = await _store.saveLocal(bytes, name: entry.name);
      await _loadLocal();
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupDownloaded(stored.name))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    } finally {
      client.close();
    }
  }

  Future<void> _deleteWebdav(AppLocalizations l, BackupEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await _confirmDelete(l, entry.name)) return;
    final client = await _openWebdav();
    if (client == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.webdavUrlRequired)));
      return;
    }
    try {
      await client.delete('$_webdavDir/${entry.name}');
      await _loadWebdav(l);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupDeleted(entry.name))));
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_errorText(error, l))));
    } finally {
      client.close();
    }
  }

  /// Restores [bytes] and reports what happened; the restored accounts show up
  /// right away instead of waiting for the next timer tick.
  Future<void> _applyRestore(AppLocalizations l, Uint8List bytes, String password) async {
    setState(() => _busy = true);
    RestoreReport report;
    try {
      report = await restoreFromBytes(
        controller: _controller,
        bytes: bytes,
        password: password,
        isDesktop: isDesktopPlatform,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_errorText(error, l))));
      }
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _showReport(l, report);
    if (report.hasChanges) unawaited(_controller.refresh(queueIfBusy: true));
  }

  /// `FilePicker.saveFile` writes the bytes itself on every platform it
  /// supports; where it is missing (web) a local backup is the fallback.
  Future<void> _exportBytes(
    AppLocalizations l,
    Uint8List bytes,
    String suggestedName, {
    String? existingPath,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: l.backupExportTitle,
        fileName: suggestedName,
        bytes: bytes,
      );
      if (path == null || !mounted) return; // cancelled
      messenger.showSnackBar(SnackBar(content: Text(l.backupExportDone(path))));
    } catch (_) {
      if (!mounted) return;
      if (existingPath != null) {
        messenger.showSnackBar(SnackBar(content: Text(l.backupExportFallback(existingPath))));
        return;
      }
      final stored = await _store.saveLocal(bytes, name: suggestedName);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.backupExportSavedLocal(stored.name))));
    }
  }

  /// Maps every failure to a Chinese sentence: no exception type names leak into
  /// the UI (`SocketException`, `LateInitializationError`, ...).
  String _errorText(Object error, AppLocalizations l) => switch (error) {
    WebDavException(:final message) => message,
    BackupCryptoException(:final message) => message,
    BackupStoreException(:final message) => message,
    ArgumentError(:final message) => message?.toString() ?? l.backupFileNameInvalid,
    _ => l.backupActionFailed,
  };

  // ------------------------------------------------------------- dialogs

  Future<String?> _askPassword({required bool confirm}) => showGlassDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BackupPasswordDialog(confirm: confirm),
  );

  Future<bool> _confirmDelete(AppLocalizations l, String name) async {
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        title: Text(l.backupDeleteTitle),
        content: Text(l.backupDeleteBody(name)),
        actions: [
          GlassButton(
            kind: GlassButtonKind.ghost,
            label: l.cancel,
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          GlassButton(
            kind: GlassButtonKind.primary,
            label: l.confirm,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _showReport(AppLocalizations l, RestoreReport report) {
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

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Watched so a WebDAV URL saved elsewhere shows up without leaving the page.
    final webdavConfigured = context.watch<AppController>().settings.webdavUrl.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(l.backupTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _toolbar(l),
                  const SizedBox(height: Sp.x2),
                  GlassCard(child: _tree(l, webdavConfigured)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(AppLocalizations l) {
    final localDisabled = !localBackupSupported || !_ready || _busy;
    return Wrap(
      spacing: Sp.x2,
      runSpacing: Sp.x2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        GlassButton(
          kind: GlassButtonKind.primary,
          icon: Icons.add_a_photo_outlined,
          label: l.backupNewLocal,
          onPressed: localDisabled ? null : _newLocalBackup,
        ),
        GlassButton(
          icon: Icons.file_open_outlined,
          label: l.backupImportFile,
          onPressed: localDisabled ? null : _importFile,
        ),
        GlassButton(
          icon: Icons.refresh,
          label: l.backupRefresh,
          onPressed: _busy ? null : _refreshAll,
        ),
        if (_busy)
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      ],
    );
  }

  Widget _tree(AppLocalizations l, bool webdavConfigured) => ExpansionTile(
    key: const PageStorageKey<String>('backup-root'),
    initiallyExpanded: true,
    shape: const Border(),
    collapsedShape: const Border(),
    leading: const Icon(Icons.inventory_2_outlined),
    title: Text(l.backupRoot),
    children: [_localTile(l), if (webdavConfigured) _webdavTile(l)],
  );

  Widget _localTile(AppLocalizations l) => ExpansionTile(
    key: const PageStorageKey<String>('backup-local'),
    initiallyExpanded: true,
    shape: const Border(),
    collapsedShape: const Border(),
    leading: const Icon(Icons.smartphone_outlined),
    title: Text(l.backupLocalGroup(_local.length)),
    children: [
      if (_localError != null) _messageRow(_localError!, isError: true),
      if (_loadingLocal && _localError == null) _messageRow(l.backupLoading),
      if (!_loadingLocal && _localError == null && _local.isEmpty) _messageRow(l.backupEmptyLocal),
      for (final entry in _local) _localRow(l, entry),
    ],
  );

  Widget _webdavTile(AppLocalizations l) => ExpansionTile(
    key: const PageStorageKey<String>('backup-webdav'),
    shape: const Border(),
    collapsedShape: const Border(),
    leading: const Icon(Icons.cloud_outlined),
    title: Text(l.backupWebdavGroup(_webdav.length)),
    subtitle: _loadingWebdav
        ? Text(l.backupLoading)
        : (_webdavError == null
              ? null
              : Text(_webdavError!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
    // Listed on every expand, so a backup uploaded from another device shows up.
    onExpansionChanged: (open) {
      if (open && !_loadingWebdav) unawaited(_loadWebdav(l));
    },
    children: [
      if (_webdavError != null) _messageRow(_webdavError!, isError: true),
      if (!_loadingWebdav && _webdavError == null && _webdav.isEmpty)
        _messageRow(l.backupEmptyWebdav),
      for (final entry in _webdav) _webdavRow(l, entry),
    ],
  );

  Widget _localRow(AppLocalizations l, BackupEntry entry) => ListTile(
    dense: true,
    leading: const Icon(Icons.description_outlined, size: 20),
    title: Text(entry.name),
    subtitle: Text('${_formatTime(entry.createdAt)} · ${_formatSize(entry.size)}'),
    trailing: PopupMenuButton<String>(
      tooltip: l.backupActions,
      onSelected: (value) {
        switch (value) {
          case 'restore':
            unawaited(_restoreLocal(l, entry));
          case 'export':
            unawaited(_exportLocal(l, entry));
          case 'delete':
            unawaited(_deleteLocal(l, entry));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'restore', child: Text(l.backupRestore)),
        PopupMenuItem(value: 'export', child: Text(l.backupExportFile)),
        PopupMenuItem(value: 'delete', child: Text(l.backupDelete)),
      ],
    ),
  );

  Widget _webdavRow(AppLocalizations l, BackupEntry entry) => ListTile(
    dense: true,
    leading: const Icon(Icons.cloud_outlined, size: 20),
    title: Text(entry.name),
    trailing: PopupMenuButton<String>(
      tooltip: l.backupActions,
      onSelected: (value) {
        switch (value) {
          case 'restore':
            unawaited(_restoreWebdav(l, entry));
          case 'download':
            unawaited(_downloadWebdav(l, entry));
          case 'delete':
            unawaited(_deleteWebdav(l, entry));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'restore', child: Text(l.backupRestore)),
        PopupMenuItem(value: 'download', child: Text(l.backupDownloadLocal)),
        PopupMenuItem(value: 'delete', child: Text(l.backupDelete)),
      ],
    ),
  );

  Widget _messageRow(String text, {bool isError = false}) => ListTile(
    dense: true,
    title: Text(
      text,
      style: isError ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
    ),
  );
}

/// Accepts only https (or http on a loopback / emulator host): Basic auth must
/// never travel in clear text.
Uri? parseWebdavBaseUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !uri.hasScheme) return null;
  final local = uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '10.0.2.2';
  if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) return null;
  return uri;
}

String _formatTime(DateTime time) {
  final t = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = <String>['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}

/// Asks for the backup password (twice when creating a backup). The value is
/// only handed back to the caller: never stored, never logged.
class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.confirm});

  final bool confirm;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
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
