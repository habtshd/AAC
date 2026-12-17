import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'caregiver_dashboard_screen.dart';
import 'clinic_common.dart';
import 'clinic_portal_screen.dart';

/// "Login as Clinical": pick a role, then sign in.
///
///  * Clinical Administrator: username or email + password, then the portal.
///  * Caregiver, first time: full name, username, the access code the clinic
///    gave them, and a password for future sign-ins. The server checks the code
///    and organization, creates the account and burns the code.
///  * Caregiver, returning: username + password. No code needed again.
///  * Forgot password: username + the one-time reset code from the admin.
///
/// Nothing here decides access: the server does, on every request.
class ClinicLoginScreen extends StatefulWidget {
  const ClinicLoginScreen({super.key, required this.api, this.initialRole});

  final AccountApi api;

  /// `admin` or `caregiver` to skip the role question.
  final String? initialRole;

  @override
  State<ClinicLoginScreen> createState() => _ClinicLoginScreenState();
}

enum _Mode { role, admin, firstTime, returning, recover }

class _ClinicLoginScreenState extends State<ClinicLoginScreen> {
  late _Mode _mode = switch (widget.initialRole) {
    'admin' => _Mode.admin,
    'caregiver' => _Mode.firstTime,
    _ => _Mode.role,
  };

  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _fullName = TextEditingController();
  final _username = TextEditingController();
  final _code = TextEditingController();

  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    for (final c in [_identifier, _password, _fullName, _username, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setMode(_Mode m) => setState(() {
        _mode = m;
        _error = null;
        _info = null;
        _password.clear();
        _code.clear();
      });

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await action();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPortal() => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => ClinicPortalScreen(api: widget.api)),
      );

  void _openCaregiverDashboard() => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const CaregiverDashboardScreen()),
      );

  Future<void> _adminLogin() => _run(() async {
        await widget.api.orgLogin(_identifier.text.trim(), _password.text, asAdmin: true);
        if (mounted) _openPortal();
      });

  Future<void> _caregiverLogin() => _run(() async {
        await widget.api.orgLogin(_identifier.text.trim(), _password.text, asAdmin: false);
        if (mounted) _openCaregiverDashboard();
      });

  Future<void> _activate() => _run(() async {
        await widget.api.activateCaregiver(
          fullName: _fullName.text.trim(),
          username: _username.text.trim(),
          code: _code.text.trim(),
          password: _password.text,
        );
        if (mounted) _openCaregiverDashboard();
      });

  Future<void> _recover() => _run(() async {
        await widget.api.recoverCaregiver(
          username: _username.text.trim(),
          code: _code.text.trim(),
          password: _password.text,
        );
        if (!mounted) return;
        _identifier.text = _username.text.trim();
        setState(() {
          _mode = _Mode.returning;
          _password.clear();
          _code.clear();
          _info = 'Password changed. Sign in with your new password.';
        });
      });

  // ------------------------------------------------------------------ UI --

  Widget _roleCard({
    required Key key,
    required IconData icon,
    required String title,
    required String body,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AdminColors.line),
          ),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AdminColors.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: AdminColors.brand),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(body, style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: AdminColors.muted),
          ]),
        ),
      ),
    );
  }

  List<Widget> _roleStep() => [
        const Text('Select your clinical role',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        const SizedBox(height: 6),
        const Text('Your clinic gave you access. Choose how you use the app.',
            style: TextStyle(color: AdminColors.muted)),
        const SizedBox(height: 20),
        _roleCard(
          key: const Key('clinic_role_admin'),
          icon: Icons.admin_panel_settings_outlined,
          title: 'Clinical Administrator',
          body: 'Manage caregivers, access codes, seats and billing.',
          onTap: () => _setMode(_Mode.admin),
        ),
        const SizedBox(height: 12),
        _roleCard(
          key: const Key('clinic_role_caregiver'),
          icon: Icons.favorite_outline,
          title: 'Caregiver',
          body: 'Use the access code your clinic gave you.',
          onTap: () => _setMode(_Mode.firstTime),
        ),
      ];

  List<Widget> _adminStep() => [
        const Text('Clinical Administrator',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        const SizedBox(height: 18),
        ClinicField(
            key: const Key('clinic_login_identifier'),
            controller: _identifier,
            label: 'Username or email',
            icon: Icons.person_outline,
            autofillHints: const [AutofillHints.username]),
        ClinicField(
            key: const Key('clinic_login_password'),
            controller: _password,
            label: 'Password',
            icon: Icons.lock_outline,
            obscure: true,
            onSubmitted: _adminLogin),
        ClinicButton(
            key: const Key('clinic_login_submit'),
            label: 'Sign in',
            icon: Icons.login,
            busy: _busy,
            onPressed: _adminLogin),
      ];

  List<Widget> _firstTimeStep() => [
        const Text('Activate your caregiver account',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        const SizedBox(height: 6),
        const Text(
            'Enter the access code your clinic gave you. It works once, so choose a password for next time.',
            style: TextStyle(color: AdminColors.muted)),
        const SizedBox(height: 18),
        ClinicField(
            key: const Key('clinic_cg_name'),
            controller: _fullName,
            label: 'Full name',
            icon: Icons.badge_outlined),
        ClinicField(
            key: const Key('clinic_cg_username'),
            controller: _username,
            label: 'Choose a username',
            icon: Icons.alternate_email,
            helper: '3–30 letters, numbers, dots, dashes or underscores'),
        ClinicField(
            key: const Key('clinic_cg_code'),
            controller: _code,
            label: 'Clinical access code',
            icon: Icons.vpn_key_outlined,
            helper: 'Looks like CLN-XXXX-XXXX-XXXX'),
        ClinicField(
            key: const Key('clinic_cg_password'),
            controller: _password,
            label: 'Choose a password',
            icon: Icons.lock_outline,
            obscure: true,
            helper: '8–64 characters',
            onSubmitted: _activate),
        ClinicButton(
            key: const Key('clinic_cg_activate'),
            label: 'Activate and continue',
            icon: Icons.check_circle_outline,
            busy: _busy,
            onPressed: _activate),
        const SizedBox(height: 10),
        TextButton(
          key: const Key('clinic_cg_have_account'),
          onPressed: () => _setMode(_Mode.returning),
          child: const Text('Already activated? Sign in'),
        ),
      ];

  List<Widget> _returningStep() => [
        const Text('Caregiver sign in',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        const SizedBox(height: 18),
        ClinicField(
            key: const Key('clinic_cg_login_username'),
            controller: _identifier,
            label: 'Username',
            icon: Icons.alternate_email),
        ClinicField(
            key: const Key('clinic_cg_login_password'),
            controller: _password,
            label: 'Password',
            icon: Icons.lock_outline,
            obscure: true,
            onSubmitted: _caregiverLogin),
        ClinicButton(
            key: const Key('clinic_cg_login_submit'),
            label: 'Sign in',
            icon: Icons.login,
            busy: _busy,
            onPressed: _caregiverLogin),
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          TextButton(
            key: const Key('clinic_cg_forgot'),
            onPressed: () => _setMode(_Mode.recover),
            child: const Text('Forgot password?'),
          ),
          TextButton(
            onPressed: () => _setMode(_Mode.firstTime),
            child: const Text('I have an access code'),
          ),
        ]),
      ];

  List<Widget> _recoverStep() => [
        const Text('Reset your password',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        const SizedBox(height: 6),
        const Text(
            'Ask your Clinical Administrator for a reset code (Caregivers → Reset password access). It works once.',
            style: TextStyle(color: AdminColors.muted)),
        const SizedBox(height: 18),
        ClinicField(
            key: const Key('clinic_rc_username'),
            controller: _username,
            label: 'Username',
            icon: Icons.alternate_email),
        ClinicField(
            key: const Key('clinic_rc_code'),
            controller: _code,
            label: 'Reset code',
            icon: Icons.vpn_key_outlined,
            helper: 'Looks like RST-XXXX-XXXX-XXXX'),
        ClinicField(
            key: const Key('clinic_rc_password'),
            controller: _password,
            label: 'New password',
            icon: Icons.lock_reset,
            obscure: true,
            helper: '8–64 characters',
            onSubmitted: _recover),
        ClinicButton(
            key: const Key('clinic_rc_submit'),
            label: 'Set new password',
            busy: _busy,
            onPressed: _recover),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: AdminColors.brand),
      scaffoldBackgroundColor: AdminColors.surface,
    );
    final steps = switch (_mode) {
      _Mode.role => _roleStep(),
      _Mode.admin => _adminStep(),
      _Mode.firstTime => _firstTimeStep(),
      _Mode.returning => _returningStep(),
      _Mode.recover => _recoverStep(),
    };
    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: BackButton(
            key: const Key('clinic_login_back'),
            onPressed: () {
              if (_mode == _Mode.role || widget.initialRole != null && _mode != _Mode.recover && _mode != _Mode.returning) {
                Navigator.of(context).maybePop();
              } else if (_mode == _Mode.recover) {
                _setMode(_Mode.returning);
              } else {
                _setMode(_Mode.role);
              }
            },
          ),
          title: const Text('Login as Clinical', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (_error != null) ClinicNotice(_error!, noticeKey: const Key('clinic_login_error')),
                if (_info != null)
                  ClinicNotice(_info!, isError: false, noticeKey: const Key('clinic_login_info')),
                ...steps,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
