import 'package:flutter/material.dart';

import '../services/account_api.dart';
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
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: const Color(0xFF1D4ED8), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    )),
                const SizedBox(height: 2),
                Text(body,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12.5,
                    )),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF94A3B8), size: 20),
          ]),
        ),
      ),
    );
  }

  Widget _caregiverToggle() {
    Widget tab(String label, bool active, VoidCallback onTap, {Key? key}) {
      return Expanded(
        child: GestureDetector(
          key: key,
          onTap: active ? null : onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: active ? const Color(0xFF0F172A) : const Color(0xFF64748B),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab('Activate', _mode == _Mode.firstTime, () => _setMode(_Mode.firstTime)),
          tab('Sign in', _mode == _Mode.returning, () => _setMode(_Mode.returning),
              key: const Key('clinic_cg_have_account')),
        ],
      ),
    );
  }

  List<Widget> _roleStep() => [
        const Text('Clinic Login',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Color(0xFF0F172A),
            )),
        const SizedBox(height: 4),
        const Text('Choose your role to continue.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
        const SizedBox(height: 20),
        _roleCard(
          key: const Key('clinic_role_admin'),
          icon: Icons.admin_panel_settings_outlined,
          title: 'Clinical Administrator',
          body: 'Manage caregivers, codes and seats',
          onTap: () => _setMode(_Mode.admin),
        ),
        const SizedBox(height: 12),
        _roleCard(
          key: const Key('clinic_role_caregiver'),
          icon: Icons.favorite_outline,
          title: 'Caregiver',
          body: 'Activate with code or sign in',
          onTap: () => _setMode(_Mode.firstTime),
        ),
      ];

  List<Widget> _adminStep() => [
        const Text('Admin Sign in',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Color(0xFF0F172A),
            )),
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
        const SizedBox(height: 4),
        ClinicButton(
            key: const Key('clinic_login_submit'),
            label: 'Sign in',
            busy: _busy,
            onPressed: _adminLogin),
      ];

  List<Widget> _firstTimeStep() => [
        const Text('Caregiver Account',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Color(0xFF0F172A),
            )),
        const SizedBox(height: 4),
        const Text('Enter the code from your clinic.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
        const SizedBox(height: 16),
        _caregiverToggle(),
        ClinicField(
            key: const Key('clinic_cg_name'),
            controller: _fullName,
            label: 'Full name',
            icon: Icons.badge_outlined),
        ClinicField(
            key: const Key('clinic_cg_username'),
            controller: _username,
            label: 'Username',
            icon: Icons.alternate_email),
        ClinicField(
            key: const Key('clinic_cg_code'),
            controller: _code,
            label: 'Access code',
            icon: Icons.vpn_key_outlined,
            helper: 'CLN-XXXX-XXXX-XXXX'),
        ClinicField(
            key: const Key('clinic_cg_password'),
            controller: _password,
            label: 'Password (8+ chars)',
            icon: Icons.lock_outline,
            obscure: true,
            onSubmitted: _activate),
        const SizedBox(height: 4),
        ClinicButton(
            key: const Key('clinic_cg_activate'),
            label: 'Activate',
            busy: _busy,
            onPressed: _activate),
      ];

  List<Widget> _returningStep() => [
        const Text('Caregiver Account',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Color(0xFF0F172A),
            )),
        const SizedBox(height: 4),
        const Text('Sign in with your username and password.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
        const SizedBox(height: 16),
        _caregiverToggle(),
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
        const SizedBox(height: 4),
        ClinicButton(
            key: const Key('clinic_cg_login_submit'),
            label: 'Sign in',
            busy: _busy,
            onPressed: _caregiverLogin),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            key: const Key('clinic_cg_forgot'),
            onPressed: () => _setMode(_Mode.recover),
            child: const Text(
              'Forgot password?',
              style: TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ];

  List<Widget> _recoverStep() => [
        const Text('Reset password',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: Color(0xFF0F172A),
            )),
        const SizedBox(height: 4),
        const Text('Use the reset code from your clinic admin.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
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
            helper: 'RST-XXXX-XXXX-XXXX'),
        ClinicField(
            key: const Key('clinic_rc_password'),
            controller: _password,
            label: 'New password (8+ chars)',
            icon: Icons.lock_reset,
            obscure: true,
            onSubmitted: _recover),
        const SizedBox(height: 4),
        ClinicButton(
            key: const Key('clinic_rc_submit'),
            label: 'Reset password',
            busy: _busy,
            onPressed: _recover),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1D4ED8)),
      scaffoldBackgroundColor: const Color(0xFFF3F6FB),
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
              if (_mode == _Mode.role ||
                  widget.initialRole != null &&
                      _mode != _Mode.recover &&
                      _mode != _Mode.returning) {
                Navigator.of(context).maybePop();
              } else if (_mode == _Mode.recover) {
                _setMode(_Mode.returning);
              } else {
                _setMode(_Mode.role);
              }
            },
          ),
          title: const Text(
            'Clinic Login',
            style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (_error != null)
                  ClinicNotice(_error!, noticeKey: const Key('clinic_login_error')),
                if (_info != null)
                  ClinicNotice(_info!,
                      isError: false, noticeKey: const Key('clinic_login_info')),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: steps,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
