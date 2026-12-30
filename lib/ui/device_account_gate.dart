import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/account_api.dart';
import '../services/account_data.dart';
import '../services/auth_token_store.dart';
import '../services/web_user_identity.dart';
import 'account_profile_screen.dart';

/// Opens the set-up dialog if this device has an automatic account whose owner
/// has not chosen credentials yet. Returns false when there is nothing to set up.
Future<bool> showDeviceAccountDialog(
  BuildContext context,
  AccountApi api, {
  bool required = false,
}) async {
  final status = await api.deviceStatus();
  if (!context.mounted || status == null || status.confirmed) return false;
  if ((status.tempCode ?? '').isEmpty) return false;
  markAccountPromptShown();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: !required,
      child: DeviceAccountDialog(api: api, status: status, required: required),
    ),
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
  bool _switching = false;
  bool _switchFailed = false;
  // The server could not be asked, and no other account ever used this browser.
  bool _keepUnclaimed = false;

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
    if (mounted) {
      setState(() {
        _ready = readAccountReady();
        _switchFailed = false;
        _keepUnclaimed = false;
      });
    }
  }

  /// Opens the signed-in account's own tiles.
  Future<void> _switchData() async {
    final reopen = reopenWithAccountData;
    if (_switching || reopen == null) return;
    _switching = true;
    var opened = true;
    if (kIsWeb) {
      final before = getWebUserId();
      opened = await openWebAccountData(_api);
      // The browser already had this account's data: nothing to reload.
      if (opened && getWebUserId() == before) {
        _switching = false;
        if (mounted) setState(() => _keepUnclaimed = true);
        return;
      }
    } else if (accountDataUnclaimed) {
      // First account on this phone: the tiles already open become its own.
      await openAccountDatabaseName();
      _switching = false;
      if (mounted) setState(() {});
      return;
    }
    if (opened) {
      await reopen();
    }
    _switching = false;
    if (mounted) setState(() => _switchFailed = !opened);
  }

  Future<void> _check({bool offerDevice = false}) async {
    // Never read from the settings: those travel in backups and web sync, which
    // would open the app on a device that has no account.
    var ready = _api.hasToken || readAccountReady();
    if (!ready && offerDevice && mounted) {
      // A device that already has an automatic account keeps its saved work.
      await showDeviceAccountDialog(context, _api, required: true);
      ready = _api.hasToken;
    }
    if (ready) markAccountReady();
    if (!mounted) return;
    setState(() => _ready = ready);
  }

  @override
  Widget build(BuildContext context) {
    if (_ready == true) {
      if (!accountDataSwitchPending ||
          _keepUnclaimed ||
          reopenWithAccountData == null) {
        return widget.child;
      }
      // Someone else signed in: the previous person's tiles are hidden at once.
      // The clinic portal opened on top is left alone until it is closed.
      final onTop = ModalRoute.of(context)?.isCurrent ?? true;
      if (onTop && !_switchFailed) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _switchData());
      }
      return Scaffold(
        body: Center(
          child: _switchFailed
              ? FilledButton.icon(
                  key: const Key('account_data_retry'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(200, 64)),
                  onPressed: () => setState(() => _switchFailed = false),
                  icon: const Icon(Icons.refresh),
                  label: const Text('እንደገና ሞክር (Retry)'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    if (_ready == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return const AccountProfileScreen(
      key: Key('account_required_sign_in'),
      initialRegisterMode: false,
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
  const DeviceAccountDialog({
    super.key,
    required this.api,
    required this.status,
    this.required = false,
  });

  final AccountApi api;
  final DeviceAccountStatus status;
  final bool required;

  @override
  State<DeviceAccountDialog> createState() => _DeviceAccountDialogState();
}

class _DeviceAccountDialogState extends State<DeviceAccountDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.status.displayName);
  late final TextEditingController _username =
      TextEditingController(text: widget.status.username);
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  bool _busy = false;
  bool _done = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _phone.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final password = _password.text;
    if (name.isEmpty) {
      setState(() => _error = 'Enter your name.');
      return;
    }
    if (digits.length < 7 || digits.length > 15) {
      setState(() => _error = 'Enter a valid phone number (e.g. 0912345678).');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (password != _repeat.text) {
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
        displayName: name,
        username: _username.text.trim(),
        phone: phone,
        password: password,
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
        title: const Text('Your account is ready'),
        content: const Text(
            'All your saved words and images are kept. '
            'Use your phone number and password to sign in on any device.'),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(120, 52),
              backgroundColor: const Color(0xFF1D4ED8),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Continue'),
          ),
        ],
      );
    }
    InputDecoration field(String label, {IconData? icon, Widget? suffix, String? hint}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.8),
          ),
        );
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Finish your account',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  )),
              const SizedBox(height: 6),
              const Text(
                'Enter the phone number registered on your Telegram and choose a password to keep your saved content.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: field('Full name', icon: Icons.person_outline),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: field(
                  'Phone number (used for Telegram)',
                  icon: Icons.phone_outlined,
                  hint: '0912345678',
                ),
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
                  'Password (6+ chars)',
                  icon: Icons.lock_outline,
                  suffix: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _repeat,
                obscureText: _hide,
                onSubmitted: (_) => _busy ? null : _save(),
                decoration: field('Repeat password', icon: Icons.lock_outline),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: const TextStyle(
                        color: Color(0xFFD32F2F), fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  backgroundColor: const Color(0xFF1D4ED8),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy ? 'Saving...' : 'Save account',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: widget.required
                    ? WrapAlignment.center
                    : WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!widget.required)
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
