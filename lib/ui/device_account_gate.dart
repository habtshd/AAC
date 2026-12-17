import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/account_api.dart';
import '../services/web_user_identity.dart';

/// Wraps the app and, on the web, checks once at start-up whether the server
/// has automatically created an account for this device. If its owner has not
/// yet chosen their own credentials, a dialog shows the default name, username
/// and temporary code and lets them set permanent ones.
///
/// It never blocks communication: "Later" closes the dialog and the app works
/// exactly as before; the dialog returns the next time the app is opened.
class DeviceAccountGate extends StatefulWidget {
  const DeviceAccountGate({super.key, required this.child, this.api});

  final Widget child;
  final AccountApi? api;

  @override
  State<DeviceAccountGate> createState() => _DeviceAccountGateState();
}

class _DeviceAccountGateState extends State<DeviceAccountGate> {
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  Future<void> _check() async {
    final api = widget.api ?? AccountApi();
    final status = await api.deviceStatus();
    if (!mounted || status == null || status.confirmed) return;
    if ((status.tempCode ?? '').isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeviceAccountDialog(api: api, status: status),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shows the automatically created account and lets the person make it theirs.
class DeviceAccountDialog extends StatefulWidget {
  const DeviceAccountDialog({super.key, required this.api, required this.status});

  final AccountApi api;
  final DeviceAccountStatus status;

  @override
  State<DeviceAccountDialog> createState() => _DeviceAccountDialogState();
}

class _DeviceAccountDialogState extends State<DeviceAccountDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.status.displayName);
  late final TextEditingController _username =
      TextEditingController(text: widget.status.username);
  final TextEditingController _password = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_password.text != _repeat.text) {
      setState(() => _error = 'The two passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.deviceConfirm(
        tempCode: widget.status.tempCode ?? '',
        displayName: _name.text.trim(),
        username: _username.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = true;
      });
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _restore() async {
    final restored = await showDialog<bool>(
      context: context,
      builder: (_) => _RestoreDialog(api: widget.api),
    );
    if (restored == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return AlertDialog(
        title: const Text('Your account is set up'),
        content: const Text(
            'Your previous activities and uploaded images are still here. '
            'Use your new username and password to sign in on any device.'),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(120, 56)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Continue'),
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Your account is ready!'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your account is ready! Your previous activities and uploaded '
                'images have been saved.',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Name: ${widget.status.displayName}'),
                    Text('Username: ${widget.status.username}'),
                    const SizedBox(height: 4),
                    const Text('Temporary login code:'),
                    SelectableText(
                      widget.status.tempCode ?? '',
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(letterSpacing: 4),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Keep this code private. It is only used once, to set up '
                      'your own password below.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text('Make it yours', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Display name'),
              ),
              TextField(
                controller: _username,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  helperText: 'Letters, numbers and _ (3-30 characters)',
                ),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New password or code',
                  helperText: 'At least 6 characters',
                ),
              ),
              TextField(
                controller: _repeat,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Repeat password or code'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _restore,
                child: const Text(
                    'Already have an account? Restore my data on this device'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(160, 56)),
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving...' : 'Save my account'),
        ),
      ],
    );
  }
}

/// Device replacement / switching person: sign in with a username and
/// password and load that account's saved data on this device.
class _RestoreDialog extends StatefulWidget {
  const _RestoreDialog({required this.api});

  final AccountApi api;

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _revokeOthers = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final owner = await widget.api.deviceRecover(
        _username.text.trim(),
        _password.text,
        revokeOthers: _revokeOthers,
      );
      if (owner.isNotEmpty) setWebUserId(owner);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      reloadApp();
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Restore my data'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  'Sign in with your own username and password to bring your '
                  'words, images and settings to this device.'),
              TextField(
                controller: _username,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password or code'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _revokeOthers,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _revokeOthers = v ?? false),
                title: const Text('This replaces a lost device: sign out my other devices'),
              ),
              if (_error != null)
                Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(160, 56)),
          onPressed: _busy ? null : _restore,
          child: Text(_busy ? 'Restoring...' : 'Restore'),
        ),
      ],
    );
  }
}
