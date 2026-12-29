import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import '../services/auth_token_store.dart';
import '../services/web_user_identity.dart';
import 'account_profile_screen.dart';

/// Opens the set-up dialog if this device has an automatic account whose owner
/// has not chosen credentials yet. Returns false when there is nothing to set up.
Future<bool> showDeviceAccountDialog(BuildContext context, AccountApi api) async {
  final status = await api.deviceStatus();
  if (!context.mounted || status == null || status.confirmed) return false;
  if ((status.tempCode ?? '').isEmpty) return false;
  markAccountPromptShown();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DeviceAccountDialog(api: api, status: status),
  );
  return true;
}

/// The unprompted offer: once per browser, and never to someone signed in.
Future<void> offerDeviceAccount(BuildContext context, AccountApi api) async {
  if (api.hasToken || wasAccountPromptShown()) return;
  await showDeviceAccountDialog(context, api);
}

/// Keeps the communicator closed until this device has had an account once.
/// After that it opens offline too, even if the sign-in has expired. Signing
/// out closes it again.
class AccountRequiredGate extends ConsumerStatefulWidget {
  const AccountRequiredGate({super.key, required this.child, this.api});

  final Widget child;
  final AccountApi? api;

  @override
  ConsumerState<AccountRequiredGate> createState() => _AccountRequiredGateState();
}

class _AccountRequiredGateState extends ConsumerState<AccountRequiredGate> {
  late final AccountApi _api = widget.api ?? AccountApi();
  bool? _ready;

  @override
  void initState() {
    super.initState();
    accountSessionChanges.addListener(_onSessionChange);
    _check(offerDevice: kIsWeb);
  }

  @override
  void dispose() {
    accountSessionChanges.removeListener(_onSessionChange);
    super.dispose();
  }

  void _onSessionChange() {
    if (_api.hasToken) markAccountReady();
    if (mounted) setState(() => _ready = readAccountReady());
  }

  Future<void> _check({bool offerDevice = false}) async {
    // Never read from the settings: those travel in backups and web sync, which
    // would open the app on a device that has no account.
    var ready = _api.hasToken || readAccountReady();
    if (!ready && offerDevice && mounted) {
      // A device that already has an automatic account keeps its saved work.
      await showDeviceAccountDialog(context, _api);
      ready = _api.hasToken;
    }
    if (ready) markAccountReady();
    if (!mounted) return;
    setState(() => _ready = ready);
  }

  Future<void> _openAuth({required bool register}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountProfileScreen(
          initialRegisterMode: register,
          popWhenSignedIn: true,
        ),
      ),
    );
    if (_api.hasToken) {
      try {
        final plan = await _api.plan();
        await ref.read(subscriptionProvider.notifier).applyPlan(plan);
      } on AccountApiException {
        // Fetched again at the next start.
      }
    }
    if (mounted) await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready == true) return widget.child;
    if (_ready == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('አካውንት ይፍጠሩ\nCreate your account',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  const Text(
                      'An account is needed to use the app. The free trial lasts '
                      '30 days. You need internet only for this step.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('account_required_sign_in'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(64)),
                    onPressed: () => _openAuth(register: false),
                    child: const Text('Sign in'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('account_required_create_account'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56)),
                    onPressed: () => _openAuth(register: true),
                    child: const Text('Create account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps the app and, on the web, offers the automatic account at start-up.
///
/// It never blocks communication: "Later" closes the dialog for good; it can be
/// reopened from Settings.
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

  Future<void> _check() =>
      offerDeviceAccount(context, widget.api ?? AccountApi());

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
  // The one-time code is the starting password: save it as is, or type your own.
  late final TextEditingController _password =
      TextEditingController(text: widget.status.tempCode ?? '');
  late final TextEditingController _repeat =
      TextEditingController(text: widget.status.tempCode ?? '');
  bool _busy = false;
  bool _done = false;
  bool _hide = false;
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
    final scheme = theme.colorScheme;
    InputDecoration field(String label, {IconData? icon, Widget? suffix, String? helper}) =>
        InputDecoration(
          labelText: label,
          helperText: helper,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          suffixIcon: suffix,
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
        );
    return Dialog(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_rounded,
                      size: 32, color: scheme.onPrimaryContainer),
                ),
              ),
              const SizedBox(height: 16),
              Text('Your account is ready!',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                'Your previous activities and uploaded images have been saved.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: field('Display name', icon: Icons.person_outline),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _username,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: field('Username', icon: Icons.alternate_email),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.next,
                decoration: field(
                  'Password',
                  icon: Icons.lock_outline,
                  helper: 'Your login code is filled in. Keep it, or choose your own.',
                  suffix: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _repeat,
                obscureText: _hide,
                decoration: field('Repeat password', icon: Icons.lock_outline),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving...' : 'Save my account'),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(72, 48)),
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Later'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(72, 48)),
                    onPressed: _busy ? null : _restore,
                    child: const Text('Restore existing account'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
