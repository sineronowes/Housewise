import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../files.dart';
import '../l10n.dart';
import '../theme.dart';
import '../util.dart';
import '../vault_crypto.dart';

/// Where the encrypted vault lives: a private file inside the app folder of this phone.
File vaultFile() => File(p.join(docsPath, 'vault', 'passwords.hwpv'));

class PasswordsScreen extends StatefulWidget {
  const PasswordsScreen({super.key});

  @override
  State<PasswordsScreen> createState() => _PasswordsScreenState();
}

class _PasswordsScreenState extends State<PasswordsScreen>
    with WidgetsBindingObserver {
  VaultSession? _session;
  bool _exists = false;
  bool _checked = false;
  bool _busy = false;
  String? _error;
  String _query = '';
  Timer? _clipTimer;

  final _pw = TextEditingController();
  final _pw2 = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clipTimer?.cancel();
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  /// Lock when the app goes to the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _session != null) {
      setState(() => _session = null);
    }
  }

  Future<void> _check() async {
    final e = await vaultFile().exists();
    if (!mounted) return;
    setState(() {
      _exists = e;
      _checked = true;
    });
  }

  Future<void> _write() async {
    final s = _session;
    if (s == null) return;
    final bytes = await sealVault(s);
    final f = vaultFile();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
    _exists = true;
  }

  Future<void> _create() async {
    final a = _pw.text;
    if (a.length < 6) {
      setState(() => _error = tr(context, 'pw_short'));
      return;
    }
    if (a != _pw2.text) {
      setState(() => _error = tr(context, 'pw_mismatch'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final s = await createVault(a);
    _session = s;
    await _write();
    _pw.clear();
    _pw2.clear();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _unlock() async {
    final wrong = tr(context, 'pw_wrong');
    setState(() {
      _busy = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 60));
    try {
      final bytes = await vaultFile().readAsBytes();
      final s = await openVault(bytes, _pw.text);
      _pw.clear();
      if (!mounted) return;
      setState(() {
        _session = s;
        _busy = false;
      });
    } on WrongPassword {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = wrong;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = wrong;
      });
    }
  }

  void _lock() => setState(() => _session = null);

  Future<void> _copy(String text) async {
    final msg = tr(context, 'pw_copied');
    await Clipboard.setData(ClipboardData(text: text));
    _clipTimer?.cancel();
    _clipTimer = Timer(const Duration(seconds: 30), () {
      Clipboard.setData(const ClipboardData(text: ''));
    });
    if (mounted) toast(context, msg);
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final s = _session;
    if (s == null) return;
    final res = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder: (_) => _LoginEditScreen(item: item),
      ),
    );
    if (res == null || !mounted) return;
    if (res['_delete'] == true) {
      s.items.removeWhere((e) => e['id'] == item?['id']);
    } else if (item == null) {
      s.items.add(res);
    } else {
      final i = s.items.indexWhere((e) => e['id'] == item['id']);
      if (i >= 0) s.items[i] = res;
    }
    await _write();
    if (mounted) setState(() {});
  }

  Future<void> _changeMaster() async {
    final s = _session;
    if (s == null) return;
    final c = TextEditingController();
    final title = tr(context, 'pw_change');
    final done = tr(context, 'pw_changed');
    final short = tr(context, 'pw_short');
    final newPw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(labelText: tr(ctx, 'pw_new_master')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr(ctx, 'cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: Text(tr(ctx, 'save'))),
        ],
      ),
    );
    c.dispose();
    if (newPw == null || !mounted) return;
    if (newPw.length < 6) {
      toast(context, short);
      return;
    }
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    _session = await changePassword(s, newPw);
    await _write();
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, done);
  }

  Future<void> _erase() async {
    final ok = await confirm(
        context, tr(context, 'pw_erase'), tr(context, 'pw_erase_confirm'));
    if (!ok) return;
    try {
      final f = vaultFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _session = null;
      _exists = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 't_passwords')),
        actions: [
          if (s != null) ...[
            IconButton(
              tooltip: tr(context, 'pw_lock'),
              icon: const Icon(Icons.lock),
              onPressed: _lock,
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'change') _changeMaster();
                if (v == 'erase') _erase();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'change', child: Text(tr(context, 'pw_change'))),
                PopupMenuItem(
                    value: 'erase', child: Text(tr(context, 'pw_erase'))),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: s == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: Text(tr(context, 'pw_add')),
            ),
      body: !_checked
          ? const Center(child: CircularProgressIndicator())
          : (s == null ? _gate(context) : _list(context, s)),
    );
  }

  Widget _gate(BuildContext context) {
    final creating = !_exists;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 24),
        const Icon(Icons.lock_outline, size: 64, color: Hw.gold),
        const SizedBox(height: 12),
        Text(
          creating ? tr(context, 'pw_create_title') : tr(context, 'pw_unlock'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          tr(context, 'pw_file_note'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _pw,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: tr(context, 'pw_master'),
            errorText: creating ? null : _error,
          ),
          onSubmitted: (_) => creating ? null : _unlock(),
        ),
        if (creating) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _pw2,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr(context, 'pw_confirm'),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: const Color(0xFF3B2A12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, color: Hw.amber),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr(context, 'pw_warn'))),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : (creating ? _create : _unlock),
          child: _busy
              ? Text(tr(context, 'pw_busy'))
              : Text(creating ? tr(context, 'save') : tr(context, 'pw_unlock')),
        ),
        if (!creating) ...[
          const SizedBox(height: 24),
          TextButton(
            onPressed: _erase,
            child: Text(tr(context, 'pw_erase')),
          ),
        ],
      ],
    );
  }

  Widget _list(BuildContext context, VaultSession s) {
    final q = _query.toLowerCase();
    final shown = [
      for (final e in s.items)
        if (q.isEmpty ||
            '${e['site']}'.toLowerCase().contains(q) ||
            '${e['user']}'.toLowerCase().contains(q))
          e,
    ]..sort((a, b) =>
        '${a['site']}'.toLowerCase().compareTo('${b['site']}'.toLowerCase()));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: tr(context, 'search'),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(tr(context, 'pw_empty'))),
          ),
        for (final e in shown)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 5),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF3A2D12),
                foregroundColor: Hw.gold,
                child: Icon(Icons.vpn_key),
              ),
              title: Text('${e['site']}'),
              subtitle: Text('${e['user'] ?? ''}'),
              trailing: IconButton(
                tooltip: tr(context, 'pw_pass'),
                icon: const Icon(Icons.copy),
                onPressed: () => _copy('${e['pass'] ?? ''}'),
              ),
              onTap: () => _edit(e),
            ),
          ),
      ],
    );
  }
}

class _LoginEditScreen extends StatefulWidget {
  final Map<String, dynamic>? item;
  const _LoginEditScreen({this.item});

  @override
  State<_LoginEditScreen> createState() => _LoginEditScreenState();
}

class _LoginEditScreenState extends State<_LoginEditScreen> {
  final _site = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _notes = TextEditingController();
  bool _show = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    if (i != null) {
      _site.text = '${i['site'] ?? ''}';
      _user.text = '${i['user'] ?? ''}';
      _pass.text = '${i['pass'] ?? ''}';
      _notes.text = '${i['notes'] ?? ''}';
    }
  }

  @override
  void dispose() {
    _site.dispose();
    _user.dispose();
    _pass.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (_site.text.trim().isEmpty) {
      setState(() => _error = tr(context, 'pw_need_site'));
      return;
    }
    Navigator.of(context).pop(<String, dynamic>{
      'id': widget.item?['id'] ?? DateTime.now().microsecondsSinceEpoch,
      'site': _site.text.trim(),
      'user': _user.text.trim(),
      'pass': _pass.text,
      'notes': _notes.text.trim(),
      'updated': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _delete() async {
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok || !mounted) return;
    Navigator.of(context).pop(<String, dynamic>{'_delete': true});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null
            ? tr(context, 'pw_add')
            : tr(context, 'edit')),
        actions: [
          if (widget.item != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _site,
            decoration: InputDecoration(
              labelText: tr(context, 'pw_site'),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _user,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: tr(context, 'pw_user')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pass,
            obscureText: !_show,
            decoration: InputDecoration(
              labelText: tr(context, 'pw_pass'),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                  IconButton(
                    tooltip: tr(context, 'pw_generate'),
                    icon: const Icon(Icons.autorenew),
                    onPressed: () => setState(() {
                      _pass.text = generatePassword();
                      _show = true;
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(labelText: tr(context, 'pw_notes')),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(tr(context, 'save')),
          ),
        ],
      ),
    );
  }
}
