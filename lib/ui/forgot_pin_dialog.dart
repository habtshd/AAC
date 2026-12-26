import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import '../services/dedicated_mode_service.dart';

/// Checks the account PIN or password of the person signed in on this device.
/// Returns null when it is correct, otherwise a message to show.
typedef AccountSecretCheck = Future<String?> Function(String secret);

final accountSecretCheckProvider = Provider<AccountSecretCheck>((ref) {
  return (secret) async {
    final api = AccountApi();
    String? failure;
    try {
      // Only the account already signed in here counts. Signing in with some
      // other account must not open this caregiver lock.
      final me = await api.me();
      if (me != null) {
        final username = me.username ?? '';
        if (me.isOrg) {
          await api.orgLogin(
              username.isNotEmpty ? username : (me.email ?? ''), secret,
              asAdmin: me.isOrgAdmin);
        } else if (username.isNotEmpty) {
          await api.deviceLogin(username, secret);
        } else {
          await api.login(me.phone, secret);
        }
        return null;
      }
    } on AccountApiException catch (e) {
      failure = e.message;
    }
    // Offline, or an account kept only on this device.
    final local = ref.read(trialServiceProvider);
    if (await local.verifyLocalPin(secret)) return null;
    return failure ?? 'Sign in to your account first, then try again.';
  };
});

/// Asks for the account PIN and, when it is right, removes the caregiver PIN.
/// Returns true if the PIN was removed.
Future<bool> showForgotPinDialog(
  BuildContext context, {
  required String language,
}) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _ForgotPinDialog(language: language),
  );
  return done == true;
}

class _ForgotPinDialog extends ConsumerStatefulWidget {
  const _ForgotPinDialog({required this.language});

  final String language;

  @override
  ConsumerState<_ForgotPinDialog> createState() => _ForgotPinDialogState();
}

class _ForgotPinDialogState extends ConsumerState<_ForgotPinDialog> {
  final _secret = TextEditingController();
  bool _busy = false;
  String? _error;

  String t(String en, String am, String om, String ti) =>
      switch (widget.language) { 'en' => en, 'om' => om, 'ti' => ti, _ => am };

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final secret = _secret.text;
    if (secret.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref.read(accountSecretCheckProvider)(secret);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    final repo = ref.read(repositoryProvider);
    await repo.saveSetting('edit_pin', '');
    await repo.saveSetting(DedicatedModeService.keyPinHash, '');
    if (!mounted) return;
    ref.read(editPinProvider.notifier).state = null;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const font = TextStyle(fontFamily: 'Menbere');
    return AlertDialog(
      title: Text(
          t('Reset caregiver PIN', 'የአሳዳጊ PIN ዳግም አስጀምር',
              'PIN Kunuunsaa haaromsi', 'PIN ኣላዪ ዳግማይ ኣጀምር'),
          style: font),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              t(
                  'Enter the PIN or password of your account.',
                  'የመለያዎን PIN ወይም የይለፍ ቃል ያስገቡ።',
                  'PIN yookin jecha darbii herrega keetii galchi.',
                  'PIN ወይ ቃል ምስጢር ናይ ሕሳብካ ኣእቱ።'),
              style: font),
          const SizedBox(height: 12),
          TextField(
            key: const Key('forgot_pin_secret'),
            controller: _secret,
            autofocus: true,
            obscureText: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'), style: font),
        ),
        FilledButton(
          key: const Key('forgot_pin_submit'),
          onPressed: _busy ? null : _submit,
          child: Text(t('Reset PIN', 'PIN አጥፋ', 'PIN Haqi', 'PIN ኣጥፍእ'),
              style: font),
        ),
      ],
    );
  }
}
