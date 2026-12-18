import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart' show AdminColors, asMap;
import 'clinic_common.dart';

// First authentication screen pieces: the two registration paths, the
// "Login as" chooser and the clinical sign-in forms.

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.cardKey,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.bullets,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<String> bullets;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: InkWell(
        key: cardKey,
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border:
                Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: color.withValues(alpha: 0.08),
                  blurRadius: 22,
                  offset: const Offset(0, 8)),
            ],
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: const TextStyle(
                              fontSize: 13, color: AdminColors.muted)),
                    ]),
              ),
              Icon(Icons.arrow_forward_rounded, color: color),
            ]),
            const SizedBox(height: 14),
            for (final b in bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle, size: 16, color: color),
                      const SizedBox(width: 8),
                      Expanded(
                          child:
                              Text(b, style: const TextStyle(fontSize: 13.5))),
                    ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Step 0: choose how you'll use the app.
class AuthLanding extends StatelessWidget {
  const AuthLanding({
    super.key,
    required this.onRegisterCaregiver,
    required this.onRegisterClinic,
    required this.onLoginCaregiver,
    required this.onLoginClinical,
  });

  final VoidCallback onRegisterCaregiver;
  final VoidCallback onRegisterClinic;
  final VoidCallback onLoginCaregiver;
  final VoidCallback onLoginClinical;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      const Center(
        child: Text('Welcome to Ethio AAC',
            style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4)),
      ),
      const SizedBox(height: 4),
      const Center(
        child: Text('How will you use the app?',
            style: TextStyle(color: AdminColors.muted)),
      ),
      const SizedBox(height: 20),
      _OptionCard(
        cardKey: const Key('auth_register_caregiver'),
        icon: Icons.favorite_outline,
        color: const Color(0xFF1565C0),
        title: 'Register as Caregiver',
        subtitle: 'For parents and independent caregivers',
        bullets: const [
          'Your own individual account',
          'You manage your own words and settings',
          'No clinical organization needed',
        ],
        onTap: onRegisterCaregiver,
      ),
      const SizedBox(height: 14),
      _OptionCard(
        cardKey: const Key('auth_register_clinic'),
        icon: Icons.local_hospital_outlined,
        color: AdminColors.brand,
        title: 'Register as Clinical Organization',
        subtitle: 'For clinics managing several caregivers',
        bullets: const [
          'One Clinical Admin account for your team',
          'Choose caregiver seats, billed monthly',
          'Invite caregivers with secure access codes',
        ],
        onTap: onRegisterClinic,
      ),
      const SizedBox(height: 24),
      Row(children: const [
        Expanded(child: Divider()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('Already have an account?',
              style: TextStyle(color: AdminColors.muted, fontSize: 13)),
        ),
        Expanded(child: Divider()),
      ]),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('auth_login_caregiver'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: onLoginCaregiver,
            icon: const Icon(Icons.login, size: 19),
            label: const Text('Login as Caregiver'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('auth_login_clinical'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: AdminColors.brand,
              side: const BorderSide(color: AdminColors.brand),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: onLoginClinical,
            icon: const Icon(Icons.local_hospital_outlined, size: 19),
            label: const Text('Login as Clinical'),
          ),
        ),
      ]),
    ]);
  }
}

/// "Select your clinical role".
class ClinicalRoleChooser extends StatelessWidget {
  const ClinicalRoleChooser(
      {super.key,
      required this.onAdmin,
      required this.onCaregiver,
      required this.onBack});

  final VoidCallback onAdmin;
  final VoidCallback onCaregiver;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Back')),
      ),
      const Text('Select your clinical role',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 18),
      _OptionCard(
        cardKey: const Key('clinical_role_admin'),
        icon: Icons.admin_panel_settings_outlined,
        color: AdminColors.brand,
        title: 'Clinical Administrator',
        subtitle: 'Manage caregivers, seats and billing',
        bullets: const ['Sign in with your organization username or email'],
        onTap: onAdmin,
      ),
      const SizedBox(height: 14),
      _OptionCard(
        cardKey: const Key('clinical_role_caregiver'),
        icon: Icons.badge_outlined,
        color: const Color(0xFF1565C0),
        title: 'Caregiver',
        subtitle: 'You received an access code from your clinic',
        bullets: const ['Join with your name, a username and your access code'],
        onTap: onCaregiver,
      ),
    ]);
  }
}

/// Clinical Administrator sign-in.
class ClinicalAdminLogin extends StatefulWidget {
  const ClinicalAdminLogin(
      {super.key,
      required this.api,
      required this.onSignedIn,
      required this.onBack});

  final AccountApi api;
  final void Function(Map<dynamic, dynamic> session) onSignedIn;
  final VoidCallback onBack;

  @override
  State<ClinicalAdminLogin> createState() => _ClinicalAdminLoginState();
}

class _ClinicalAdminLoginState extends State<ClinicalAdminLogin> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(
          () => _error = 'Enter your username or email and your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res =
          await widget.api.orgLogin(_id.text.trim(), _pw.text, asAdmin: true);
      if (!mounted) return;
      _pw.clear();
      widget.onSignedIn(res);
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormShell(
      title: 'Clinical Administrator',
      subtitle: 'Sign in to manage your organization.',
      onBack: widget.onBack,
      error: _error,
      children: [
        ClinicField(
            controller: _id,
            label: 'Organization username or email',
            icon: Icons.alternate_email,
            type: TextInputType.emailAddress),
        ClinicField(
            controller: _pw,
            label: 'Password',
            icon: Icons.lock_outline,
            obscure: true,
            onSubmitted: _busy ? null : _submit),
        ClinicButton(
            key: const Key('clinic_admin_login_btn'),
            label: 'Sign in',
            busy: _busy,
            onPressed: _submit),
      ],
    );
  }
}

enum _CgMode { activate, signIn, recover }

/// Clinical caregiver: first-time activation with an access code, later
/// sign-ins with a password, and password recovery with a reset code.
class ClinicalCaregiverLogin extends StatefulWidget {
  const ClinicalCaregiverLogin(
      {super.key,
      required this.api,
      required this.onSignedIn,
      required this.onBack});

  final AccountApi api;
  final void Function(Map<dynamic, dynamic> session) onSignedIn;
  final VoidCallback onBack;

  @override
  State<ClinicalCaregiverLogin> createState() => _ClinicalCaregiverLoginState();
}

class _ClinicalCaregiverLoginState extends State<ClinicalCaregiverLogin> {
  final _name = TextEditingController();
  final _user = TextEditingController();
  final _code = TextEditingController();
  final _pw = TextEditingController();
  _CgMode _mode = _CgMode.activate;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    for (final c in [_name, _user, _code, _pw]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setMode(_CgMode m) => setState(() {
        _mode = m;
        _error = null;
        _info = null;
        _pw.clear();
        _code.clear();
      });

  Future<void> _submit() async {
    final user = _user.text.trim();
    if (user.isEmpty) return setState(() => _error = 'Enter your username.');
    if (_mode == _CgMode.activate && _name.text.trim().length < 2) {
      return setState(() => _error = 'Enter your full name.');
    }
    if (_mode != _CgMode.signIn && _code.text.trim().isEmpty) {
      return setState(() => _error = 'Enter the code from your clinic.');
    }
    if (_pw.text.isEmpty)
      return setState(() => _error = 'Enter your password.');
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      switch (_mode) {
        case _CgMode.activate:
          final res = await widget.api.activateCaregiver(
              fullName: _name.text.trim(),
              username: user,
              code: _code.text.trim(),
              password: _pw.text);
          if (!mounted) return;
          widget.onSignedIn(res);
        case _CgMode.signIn:
          final res = await widget.api.orgLogin(user, _pw.text, asAdmin: false);
          if (!mounted) return;
          widget.onSignedIn(res);
        case _CgMode.recover:
          await widget.api.recoverCaregiver(
              username: user, code: _code.text.trim(), password: _pw.text);
          if (!mounted) return;
          setState(() {
            _mode = _CgMode.signIn;
            _code.clear();
            _pw.clear();
            _info = 'Password updated. Sign in with your new password.';
          });
      }
      if (mounted) _pw.clear();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, button) = switch (_mode) {
      _CgMode.activate => (
          'Join your clinic',
          'Enter the access code your Clinical Administrator gave you. You only use it once.',
          'Activate my account'
        ),
      _CgMode.signIn => (
          'Welcome back',
          'Sign in with your username and password.',
          'Sign in'
        ),
      _CgMode.recover => (
          'Reset your password',
          'Enter the reset code your Clinical Administrator gave you and choose a new password.',
          'Set new password'
        ),
    };
    return _FormShell(
      title: title,
      subtitle: subtitle,
      onBack: widget.onBack,
      error: _error,
      info: _info,
      children: [
        if (_mode == _CgMode.activate)
          ClinicField(
              controller: _name,
              label: 'Full name',
              icon: Icons.badge_outlined,
              maxLength: 60),
        ClinicField(
            controller: _user,
            label: _mode == _CgMode.activate ? 'Choose a username' : 'Username',
            icon: Icons.alternate_email,
            maxLength: 30),
        if (_mode != _CgMode.signIn)
          ClinicField(
              controller: _code,
              label: _mode == _CgMode.activate
                  ? 'Clinical access code'
                  : 'Reset code',
              icon: Icons.vpn_key_outlined,
              helper: _mode == _CgMode.activate
                  ? 'Looks like CLN-XXXX-XXXX-XXXX'
                  : 'Looks like RST-XXXX-XXXX-XXXX'),
        ClinicField(
            controller: _pw,
            label: switch (_mode) {
              _CgMode.activate => 'Create a password (8+ characters)',
              _CgMode.signIn => 'Password',
              _CgMode.recover => 'New password (8+ characters)',
            },
            icon: Icons.lock_outline,
            obscure: true,
            onSubmitted: _busy ? null : _submit),
        ClinicButton(
            key: const Key('clinic_caregiver_submit'),
            label: button,
            busy: _busy,
            onPressed: _submit),
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
          if (_mode != _CgMode.activate)
            TextButton(
                key: const Key('clinic_caregiver_mode_activate'),
                onPressed: () => _setMode(_CgMode.activate),
                child: const Text('I have a new access code')),
          if (_mode != _CgMode.signIn)
            TextButton(
                key: const Key('clinic_caregiver_mode_signin'),
                onPressed: () => _setMode(_CgMode.signIn),
                child: const Text('Already activated? Sign in')),
          if (_mode != _CgMode.recover)
            TextButton(
                key: const Key('clinic_caregiver_mode_recover'),
                onPressed: () => _setMode(_CgMode.recover),
                child: const Text('Forgot password?')),
        ]),
      ],
    );
  }
}

class _FormShell extends StatelessWidget {
  const _FormShell({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.children,
    this.error,
    this.info,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final List<Widget> children;
  final String? error;
  final String? info;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('Back')),
      ),
      Text(title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AdminColors.muted)),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 24,
                offset: const Offset(0, 8))
          ],
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (error != null)
            ClinicNotice(error!, noticeKey: const Key('clinic_auth_error')),
          if (info != null)
            ClinicNotice(info!,
                isError: false, noticeKey: const Key('clinic_auth_info')),
          ...children,
        ]),
      ),
    ]);
  }
}

/// Parses the `account` of a clinical sign-in response.
AccountInfo sessionAccount(Map<dynamic, dynamic> session) =>
    AccountInfo.fromJson(asMap(session['account']));

/// Wraps the caregiver tools. For a clinical caregiver it asks the server
/// whether their membership and clinic subscription still allow management
/// access, and shows why when they do not. Anyone else (independent caregivers,
/// signed-out or offline users) is never blocked: the communicator itself must
/// always keep working, so only this management area is gated, and only on an
/// explicit "no" from the server.
class OrgAccessGate extends StatefulWidget {
  const OrgAccessGate({super.key, required this.child, this.api});

  final Widget child;
  final AccountApi? api;

  @override
  State<OrgAccessGate> createState() => _OrgAccessGateState();
}

class _OrgAccessGateState extends State<OrgAccessGate> {
  String? _blockedMessage;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final api = widget.api ?? AccountApi();
    if (!api.hasToken) return;
    try {
      final res = asMap(await api.orgMe());
      final access = asMap(res['access']);
      if (access['allowed'] == false && mounted) {
        setState(() => _blockedMessage =
            (access['message'] ?? 'Your clinic access is not active.')
                .toString());
      }
    } on AccountApiException {
      // Not a clinical account, offline, or an expired login: do not block.
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = _blockedMessage;
    if (msg == null) return widget.child;
    return Scaffold(
      key: const Key('org_access_blocked'),
      appBar: AppBar(title: const Text('Caregiver tools')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 46, color: AdminColors.bad),
              const SizedBox(height: 14),
              Text(msg,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 10),
              const Text('The communication board keeps working as usual.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AdminColors.muted)),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back')),
            ]),
          ),
        ),
      ),
    );
  }
}
