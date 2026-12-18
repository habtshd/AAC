import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_dashboard_screen.dart';
import 'caregiver_dashboard_screen.dart';
import 'clinic_auth.dart';
import 'clinic_portal_screen.dart';
import 'clinic_register_screen.dart';

/// Profile & account page.
///
/// Signed out: one clean card to sign in or create an account (phone + PIN).
/// The server decides the role: new accounts are caregivers; clinical
/// accounts wait for admin approval; the first admin uses a setup code.
/// Signed in: a profile header, account details, and a short list of actions
/// (edit name, change PIN, admin portal for admins, sign out).
class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({super.key, this.lang = 'en'});

  /// Active app language (`en`, `am`, `om`, `ti`).
  final String lang;

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  final AccountApi _api = AccountApi();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _pin = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _adminCode = TextEditingController();
  final TextEditingController _oldPin = TextEditingController();
  final TextEditingController _newPin = TextEditingController();

  AccountInfo? _account;
  bool _loading = true;
  bool _busy = false;
  bool _registerMode = false;

  /// Signed-out stage: landing | form | clinicalRole | clinicAdmin | clinicCaregiver
  String _stage = 'landing';
  bool _clinical = false;
  bool _showAdminCode = false;
  bool _changingPin = false;
  String? _error;
  String? _status;

  String t(String en, String am, String om, String ti) => switch (widget.lang) {
        'en' => en,
        'om' => om,
        'ti' => ti,
        _ => am,
      };

  String _roleLabel(String role) => switch (role) {
        'clinical' => t('Clinical', 'ክሊኒካዊ', 'Kiliinikaa', 'ክሊኒካዊ'),
        'admin' => t('Admin', 'አስተዳዳሪ', 'Bulchaa', 'ኣመሓዳሪ'),
        'org_admin' => 'Clinical Administrator',
        'org_caregiver' => 'Clinical Caregiver',
        _ => t('Caregiver', 'አሳዳጊ', 'Kunuunsaa', 'ኣላዪ'),
      };

  String _statusLabel(String status) => switch (status) {
        'pending' => t('Waiting for approval', 'ፈቃድ በመጠበቅ ላይ',
            'Eeyyama eegaa jira', 'ምርጋጽ ይጽበ'),
        'suspended' => t('Suspended', 'ታግዷል', 'Hanga\'ame', 'ተኣጊዱ'),
        _ => t('Active', 'ንቁ', 'Hojiirra', 'ንጡፍ'),
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_phone, _pin, _name, _adminCode, _oldPin, _newPin]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final acct = await _api.me();
      if (!mounted) return;
      setState(() {
        _account = acct;
        _name.text = acct?.displayName ?? '';
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    try {
      await action();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitAuth() => _run(() async {
        final phone = _phone.text.trim();
        final pin = _pin.text;
        final AccountInfo acct;
        if (_registerMode) {
          acct = await _api.register(
            phone: phone,
            pin: pin,
            displayName: _name.text.trim(),
            clinical: _clinical,
            adminCode: _showAdminCode ? _adminCode.text.trim() : '',
          );
        } else if (_looksLikeUsername(phone)) {
          // Accounts created from a device sign in with a username.
          acct = await _api.loginWithUsername(phone, pin);
        } else {
          acct = await _api.login(phone, pin);
        }
        if (!mounted) return;
        setState(() {
          _account = acct;
          _name.text = acct.displayName;
          _pin.clear();
          _adminCode.clear();
        });
      });

  /// A phone number is digits (and + - spaces); anything else is a username.
  bool _looksLikeUsername(String id) =>
      !_registerMode && !RegExp(r'^\+?[0-9 ()\-]+$').hasMatch(id);

  Future<void> _linkThisDevice() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Use this device with your account?', 'ይህን መሣሪያ ከመለያዎ ጋር ይጠቀሙ?',
            'Meeshaa kana akkaawuntii kee waliin fayyadamtaa?', 'ነዚ መሳርሒ ምስ ኣካውንትካ ትጥቀም?')),
        content: Text(t(
          'This device will show the words and images saved in your account. Anything already saved on this device stays saved and is not deleted.',
          'ይህ መሣሪያ በመለያዎ ውስጥ የተቀመጡትን ቃላት እና ምስሎች ያሳያል። በዚህ መሣሪያ ላይ ቀድሞ የተቀመጠው አይሰረዝም።',
          'Meeshaan kun jechoota fi suuraawwan akkaawuntii kee keessa kuufame agarsiisa. Wanti meeshaa kana irratti duraan kuufame hin haqamu.',
          'እዚ መሳርሒ ኣብ ኣካውንትካ ዝተሓለዉ ቃላትን ስእልታትን የርኢ። ኣብዚ መሳርሒ ዝነበረ ኣይጠፍእን።',
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'))),
          FilledButton(
              key: const Key('account_link_confirm'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(t('Use this device', 'ይህን መሣሪያ ተጠቀም', 'Meeshaa kana fayyadami', 'ነዚ መሳርሒ ተጠቐም'))),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await _api.linkThisDevice();
      if (!mounted) return;
      setState(() => _status = t('This device now uses your account.',
          'ይህ መሣሪያ አሁን መለያዎን ይጠቀማል።', 'Meeshaan kun amma akkaawuntii kee fayyadama.',
          'እዚ መሳርሒ ሕጂ ኣካውንትካ ይጥቀም።'));
    });
  }

  Future<void> _finishSetup(AccountInfo a) async {
    final code = TextEditingController();
    final name = TextEditingController(text: a.displayName);
    final user = TextEditingController(text: a.username ?? '');
    final pass = TextEditingController();
    String? err;
    var busy = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(t('Choose your own sign-in', 'የራስዎን መግቢያ ይምረጡ', 'Seensa kee filadhu', 'ናይ ባዕልኻ መእተዊ ምረጽ')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(err!, style: const TextStyle(color: Color(0xFFD32F2F))),
                ),
              TextField(
                  key: const Key('setup_temp_code'),
                  controller: code,
                  decoration: InputDecoration(
                      labelText: t('Temporary login code', 'ጊዜያዊ የመግቢያ ኮድ', 'Koodii seensa yeroo', 'ግዝያዊ ኮድ'))),
              TextField(
                  key: const Key('setup_name'),
                  controller: name,
                  decoration: InputDecoration(labelText: t('Display name', 'የሚታየው ስም', 'Maqaa agarsiifamu', 'ዝረኤ ስም'))),
              TextField(
                  key: const Key('setup_username'),
                  controller: user,
                  decoration: InputDecoration(labelText: t('Username', 'የተጠቃሚ ስም', 'Maqaa fayyadamaa', 'ስም ተጠቃሚ'))),
              TextField(
                  key: const Key('setup_password'),
                  controller: pass,
                  obscureText: true,
                  decoration: InputDecoration(
                      labelText: t('New password (6+ characters)', 'አዲስ የይለፍ ቃል (6+ ቁምፊ)',
                          'Jecha darbii haaraa (mallattoo 6+)', 'ሓድሽ ቃል ሕላፈ (6+ ፊደል)'))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'))),
            FilledButton(
              key: const Key('setup_save'),
              onPressed: busy
                  ? null
                  : () async {
                      setD(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        final acct = await _api.confirmCredentials(
                          tempCode: code.text.trim(),
                          displayName: name.text.trim(),
                          username: user.text.trim(),
                          newPassword: pass.text,
                        );
                        if (!mounted) return;
                        setState(() {
                          _account = acct;
                          _name.text = acct.displayName;
                        });
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } on AccountApiException catch (e) {
                        setD(() {
                          busy = false;
                          err = e.message;
                        });
                      }
                    },
              child: Text(t('Save', 'አስቀምጥ', 'Kuusi', 'ቐምጥ')),
            ),
          ],
        ),
      ),
    );
    for (final c in [code, name, user, pass]) {
      c.dispose();
    }
    if (done == true && mounted) {
      setState(() => _status = t('Saved.', 'ተቀምጧል።', 'Kuufameera.', 'ተቐሚጡ።'));
    }
  }

  Future<void> _changeUsername(AccountInfo a) async {
    final user = TextEditingController(text: a.username ?? '');
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Change username', 'የተጠቃሚ ስም ቀይር', 'Maqaa fayyadamaa jijjiiri', 'ስም ተጠቃሚ ቀይር')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const Key('change_username_field'),
              controller: user,
              decoration: InputDecoration(labelText: t('New username', 'አዲስ የተጠቃሚ ስም', 'Maqaa fayyadamaa haaraa', 'ሓድሽ ስም ተጠቃሚ'))),
          TextField(
              key: const Key('change_username_password'),
              controller: pass,
              obscureText: true,
              decoration: InputDecoration(labelText: t('Current password', 'አሁን ያለው የይለፍ ቃል', 'Jecha darbii amma', 'ናይ ሕጂ ቃል ሕላፈ'))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ'))),
          FilledButton(
              key: const Key('change_username_save'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(t('Save', 'አስቀምጥ', 'Kuusi', 'ቐምጥ'))),
        ],
      ),
    );
    final newUser = user.text.trim();
    final password = pass.text;
    user.dispose();
    pass.dispose();
    if (ok != true) return;
    await _run(() async {
      final acct = await _api.updateProfile(
          name: a.displayName, username: newUser, currentPassword: password);
      if (!mounted) return;
      setState(() {
        _account = acct;
        _status = t('Saved.', 'ተቀምጧል።', 'Kuufameera.', 'ተቐሚጡ።');
      });
    });
  }

  Future<void> _saveName() => _run(() async {
        final acct = await _api.updateName(_name.text.trim());
        if (!mounted) return;
        setState(() {
          _account = acct;
          _status = t('Saved.', 'ተቀምጧል።', 'Kuufameera.', 'ተቐሚጡ።');
        });
      });

  Future<void> _savePin() => _run(() async {
        if (_account?.isOrg ?? false) {
          await _api.changeOrgPassword(_oldPin.text, _newPin.text);
        } else {
          await _api.changePin(_oldPin.text, _newPin.text);
        }
        if (!mounted) return;
        setState(() {
          _changingPin = false;
          _oldPin.clear();
          _newPin.clear();
          _status = t('PIN changed.', 'ፒኑ ተቀይሯል።', 'PIN jijjiirameera.',
              'ፒን ተቐይሩ።');
        });
      });

  /// A clinical sign-in or registration succeeded: show the right workspace.
  Future<void> _onClinicalSignedIn(Map<dynamic, dynamic> session) async {
    final acct = sessionAccount(session);
    setState(() {
      _account = acct;
      _name.text = acct.displayName;
      _stage = 'landing';
      _error = null;
    });
    await _openWorkspace(acct);
  }

  Future<void> _openWorkspace(AccountInfo acct) async {
    if (acct.isOrgAdmin) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ClinicPortalScreen(api: _api)));
    } else if (acct.isOrgCaregiver) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const CaregiverDashboardScreen()));
    }
    if (mounted) _load();
  }

  Future<void> _registerClinic() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ClinicRegistrationScreen(api: _api)));
    if (mounted) _load();
  }

  void _signOut() {
    _api.signOut();
    setState(() {
      _stage = 'landing';
      _account = null;
      _status = null;
      _error = null;
      _name.clear();
      _changingPin = false;
    });
  }

  String _date(int ms) => DateTime.fromMillisecondsSinceEpoch(ms)
      .toLocal()
      .toString()
      .split(' ')
      .first;

  // ---------------------------------------------------------------- build --

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          t('Profile & Account', 'መገለጫ እና መለያ', 'Ibsa fi Akkaawuntii',
              'መግለጺን ኣካውንትን'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                  children: [
                    if (_error != null) _banner(_error!, isError: true),
                    if (_status != null) _banner(_status!, isError: false),
                    if (_account == null)
                      ..._signedOut(scheme)
                    else
                      ..._signedIn(_account!, scheme),
                  ],
                ),
              ),
            ),
    );
  }

  // ------------------------------------------------------------- widgets --

  Widget _banner(String text, {required bool isError}) {
    final color = isError ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32);
    return Container(
      key: Key(isError ? 'account_error' : 'account_status'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.error_outline : Icons.check_circle_outline,
              color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _card(ColorScheme scheme, {required Widget child}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: child,
      );

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 22),
        filled: true,
        counterText: '',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      );

  Widget _field(
    Key key,
    TextEditingController c,
    String label,
    IconData icon, {
    bool obscure = false,
    TextInputType? type,
    int? maxLength,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          key: key,
          controller: c,
          obscureText: obscure,
          keyboardType: type,
          maxLength: maxLength,
          decoration: _decoration(label, icon),
        ),
      );

  Widget _primaryButton(Key key, String label, VoidCallback? onPressed,
      {IconData? icon}) {
    return SizedBox(
      height: 56,
      child: FilledButton(
        key: key,
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        child: _busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: Colors.white),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                  Text(label),
                ],
              ),
      ),
    );
  }

  // ----------------------------------------------------------- signed out --

  Widget _roleTile({
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
    required ColorScheme scheme,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.10)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: selected ? scheme.primary : scheme.outline),
              const SizedBox(height: 8),
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: TextStyle(fontSize: 12, color: scheme.outline)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _signedOut(ColorScheme scheme) {
    switch (_stage) {
      case 'landing':
        return [
          AuthLanding(
            onRegisterCaregiver: () => setState(() {
              _stage = 'form';
              _registerMode = true;
              _error = null;
            }),
            onRegisterClinic: _registerClinic,
            onLoginCaregiver: () => setState(() {
              _stage = 'form';
              _registerMode = false;
              _error = null;
            }),
            onLoginClinical: () => setState(() {
              _stage = 'clinicalRole';
              _error = null;
            }),
          ),
        ];
      case 'clinicalRole':
        return [
          ClinicalRoleChooser(
            onBack: () => setState(() => _stage = 'landing'),
            onAdmin: () => setState(() => _stage = 'clinicAdmin'),
            onCaregiver: () => setState(() => _stage = 'clinicCaregiver'),
          ),
        ];
      case 'clinicAdmin':
        return [
          ClinicalAdminLogin(
            api: _api,
            onBack: () => setState(() => _stage = 'clinicalRole'),
            onSignedIn: _onClinicalSignedIn,
          ),
        ];
      case 'clinicCaregiver':
        return [
          ClinicalCaregiverLogin(
            api: _api,
            onBack: () => setState(() => _stage = 'clinicalRole'),
            onSignedIn: _onClinicalSignedIn,
          ),
        ];
    }
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('account_back_to_landing'),
          onPressed: () => setState(() {
            _stage = 'landing';
            _error = null;
          }),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text(t('Back', 'ተመለስ', 'Deebi\'i', 'ተመለስ')),
        ),
      ),
      const SizedBox(height: 4),
      Center(
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [scheme.primary, scheme.tertiary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(Icons.person_rounded, color: Colors.white, size: 38),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: Text(
          _registerMode
              ? t('Create your account', 'መለያዎን ይፍጠሩ', 'Akkaawuntii kee uumi',
                  'ኣካውንትካ ፍጠር')
              : t('Welcome back', 'እንኳን ደህና መጡ', 'Baga nagaan deebitan',
                  'እንቋዕ ደሓን መጻእኩም'),
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          key: const Key('account_mode_toggle'),
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
                value: false,
                label: Text(t('Sign in', 'ግባ', 'Seeni', 'እተው'))),
            ButtonSegment(
                value: true,
                label: Text(t('Create account', 'መለያ ፍጠር', 'Akkaawuntii uumi',
                    'ኣካውንት ፍጠር'))),
          ],
          selected: {_registerMode},
          onSelectionChanged: (v) => setState(() {
            _registerMode = v.first;
            _error = null;
          }),
        ),
      ),
      const SizedBox(height: 16),
      _card(
        scheme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_registerMode)
              _field(const Key('account_display_name'), _name,
                  t('Your name', 'ስምዎ', 'Maqaa kee', 'ስምካ'),
                  Icons.badge_outlined,
                  maxLength: 60),
            _field(
              const Key('account_phone'),
              _phone,
              _registerMode
                  ? t('Phone number', 'ስልክ ቁጥር', 'Lakkoofsa bilbilaa', 'ቁጽሪ ስልኪ')
                  : t('Phone number or username', 'ስልክ ቁጥር ወይም የተጠቃሚ ስም',
                      'Lakkoofsa bilbilaa ykn maqaa fayyadamaa', 'ቁጽሪ ስልኪ ወይ ስም ተጠቃሚ'),
              Icons.phone_outlined,
              type: _registerMode ? TextInputType.phone : TextInputType.text,
            ),
            _field(
              const Key('account_pin'),
              _pin,
              t('PIN (6+ characters)', 'ፒን (6+ ቁምፊ)', 'PIN (mallattoo 6+)',
                  'ፒን (6+ ፊደል)'),
              Icons.lock_outline,
              obscure: true,
            ),
            if (_registerMode) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  _roleTile(
                    key: const Key('account_type_caregiver'),
                    icon: Icons.favorite_outline,
                    title: _roleLabel('caregiver'),
                    subtitle: t('Parent or carer', 'ወላጅ ወይም አሳዳጊ',
                        'Maatii ykn kunuunsaa', 'ወላዲ ወይ ኣላዪ'),
                    selected: !_clinical,
                    onTap: () => setState(() => _clinical = false),
                    scheme: scheme,
                  ),
                  const SizedBox(width: 12),
                  _roleTile(
                    key: const Key('account_type_clinical'),
                    icon: Icons.medical_services_outlined,
                    title: _roleLabel('clinical'),
                    subtitle: t('Independent clinician', 'ገለልተኛ ክሊኒሻን',
                        'Kiliiniishaana of-danda\'e', 'ናጻ ክሊኒሻን'),
                    selected: _clinical,
                    onTap: () => setState(() => _clinical = true),
                    scheme: scheme,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('account_admin_code_toggle'),
                  onPressed: () =>
                      setState(() => _showAdminCode = !_showAdminCode),
                  icon: Icon(
                      _showAdminCode
                          ? Icons.expand_less
                          : Icons.vpn_key_outlined,
                      size: 18),
                  label: Text(t('I have an admin setup code',
                      'የአስተዳዳሪ ማዋቀሪያ ኮድ አለኝ', 'Koodii qindaa\'ina bulchaa qaba',
                      'ኮድ ምድላው ኣመሓዳሪ ኣለኒ')),
                ),
              ),
              if (_showAdminCode)
                _field(
                  const Key('account_admin_code'),
                  _adminCode,
                  t('Admin setup code', 'የአስተዳዳሪ ማዋቀሪያ ኮድ',
                      'Koodii qindaa\'ina bulchaa', 'ኮድ ምድላው ኣመሓዳሪ'),
                  Icons.admin_panel_settings_outlined,
                  obscure: true,
                ),
            ],
            const SizedBox(height: 6),
            _primaryButton(
              const Key('account_submit_btn'),
              _registerMode
                  ? t('Create account', 'መለያ ፍጠር', 'Akkaawuntii uumi',
                      'ኣካውንት ፍጠር')
                  : t('Sign in', 'ግባ', 'Seeni', 'እተው'),
              _busy ? null : _submitAuth,
            ),
          ],
        ),
      ),
    ];
  }

  // ------------------------------------------------------------ signed in --

  Color _statusColor(String status) => switch (status) {
        'pending' => const Color(0xFFF9A825),
        'suspended' => const Color(0xFFD32F2F),
        _ => const Color(0xFF2E7D32),
      };

  Widget _pill(Key key, String text, Color color, {Color? textColor}) =>
      Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: textColor ?? Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12.5)),
      );

  Widget _detailRow(IconData icon, String label, String value, {Key? key}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 12),
            Text(label,
                style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            const Spacer(),
            Text(value,
                key: key, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _actionTile({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) =>
      ListTile(
        key: key,
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: color),
        title: Text(label,
            style: TextStyle(fontWeight: FontWeight.w600, color: color)),
        trailing: Icon(Icons.chevron_right, color: color),
      );

  List<Widget> _signedIn(AccountInfo a, ColorScheme scheme) {
    final initial = (a.displayName.isNotEmpty ? a.displayName : a.phone)
        .characters
        .first
        .toUpperCase();
    return [
      // Profile header.
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            colors: [scheme.primary, scheme.tertiary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 38,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              child: Text(initial,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 12),
            Text(
              a.displayName.isEmpty ? a.phone : a.displayName,
              style: const TextStyle(
                  color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(a.phone.isNotEmpty ? a.phone : (a.username ?? a.email ?? ''),
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _pill(const Key('account_role_chip'), _roleLabel(a.role),
                    Colors.white.withValues(alpha: 0.25)),
                _pill(const Key('account_status_chip'), _statusLabel(a.status),
                    _statusColor(a.status)),
              ],
            ),
          ],
        ),
      ),
      if (a.isPending)
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF9A825).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.hourglass_top_rounded, color: Color(0xFFF9A825)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(t(
                  'An administrator needs to approve your clinical account.',
                  'አስተዳዳሪ የክሊኒካዊ መለያዎን ማጽደቅ አለበት።',
                  'Bulchaan akkaawuntii kiliinikaa kee mirkaneessuu qaba.',
                  'ኣመሓዳሪ ክሊኒካዊ ኣካውንትካ ክጸድቕ ኣለዎ።',
                )),
              ),
            ],
          ),
        ),
      if (!a.credentialsConfirmed)
        Container(
          key: const Key('account_unconfirmed_banner'),
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF9A825).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t(
                'You are still using a temporary code. Choose your own username and password to protect your account.',
                'አሁንም ጊዜያዊ ኮድ እየተጠቀሙ ነው። መለያዎን ለመጠበቅ የራስዎን የተጠቃሚ ስም እና የይለፍ ቃል ይምረጡ።',
                'Ammallee koodii yeroo fayyadamaa jirta. Akkaawuntii kee eegsisuuf maqaa fayyadamaa fi jecha darbii kee filadhu.',
                'ሕጂ ውን ግዝያዊ ኮድ ትጥቀም ኣለኻ። ኣካውንትካ ንምሕላው ናይ ባዕልኻ ስምን ቃል ሕላፈን ምረጽ።',
              )),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('account_finish_setup_btn'),
                onPressed: () => _finishSetup(a),
                child: Text(t('Set up now', 'አሁን አዘጋጅ', 'Amma qopheessi', 'ሕጂ ኣዳሉ')),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      // Details.
      _card(
        scheme,
        child: Column(
          children: [
            _detailRow(
                Icons.tag,
                t('Account ID', 'የመለያ ቁጥር', 'Lakkoofsa akkaawuntii',
                    'ቁጽሪ ኣካውንት'),
                a.id,
                key: const Key('account_user_id')),
            if ((a.username ?? '').isNotEmpty && !a.isOrg) ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.alternate_email,
                  t('Username', 'የተጠቃሚ ስም', 'Maqaa fayyadamaa', 'ስም ተጠቃሚ'),
                  a.username!,
                  key: const Key('account_username')),
            ],
            if (a.accountType == 'individual_caregiver') ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.favorite_outline,
                  t('Account type', 'የመለያ አይነት', 'Gosa akkaawuntii', 'ዓይነት ኣካውንት'),
                  t('Individual Caregiver', 'ግለሰብ አሳዳጊ', 'Kunuunsaa Dhuunfaa', 'ውልቀ ኣላዪ'),
                  key: const Key('account_type_label')),
            ],
            if (a.createdAt > 0) ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.calendar_today_outlined,
                  t('Member since', 'አባል የሆኑበት', 'Miseensa kan ta\'e',
                      'ኣባል ዝኾንካሉ'),
                  _date(a.createdAt)),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      // Edit name.
      _card(
        scheme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field(
              const Key('account_display_name'),
              _name,
              t('Display name', 'የሚታየው ስም', 'Maqaa agarsiifamu', 'ዝረኤ ስም'),
              Icons.badge_outlined,
              maxLength: 60,
            ),
            _primaryButton(
              const Key('account_save_btn'),
              t('Save', 'አስቀምጥ', 'Kuusi', 'ቐምጥ'),
              _busy ? null : _saveName,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      // Actions.
      _card(
        scheme,
        child: Column(
          children: [
            if (_changingPin) ...[
              const SizedBox(height: 4),
              _field(
                const Key('account_old_pin'),
                _oldPin,
                t('Current PIN', 'አሁን ያለው ፒን', 'PIN yeroo ammaa', 'ናይ ሕጂ ፒን'),
                Icons.lock_outline,
                obscure: true,
              ),
              _field(
                const Key('account_new_pin'),
                _newPin,
                t('New PIN (6+ characters)', 'አዲስ ፒን (6+ ቁምፊ)',
                    'PIN haaraa (mallattoo 6+)', 'ሓድሽ ፒን (6+ ፊደል)'),
                Icons.lock_reset,
                obscure: true,
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() => _changingPin = false),
                    child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _primaryButton(
                      const Key('account_pin_save_btn'),
                      t('Change PIN', 'ፒን ቀይር', 'PIN jijjiiri', 'ፒን ቀይር'),
                      _busy ? null : _savePin,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ] else
              _actionTile(
                key: const Key('account_change_pin_btn'),
                icon: Icons.lock_reset,
                label: t('Change PIN', 'ፒን ቀይር', 'PIN jijjiiri', 'ፒን ቀይር'),
                onTap: () => setState(() => _changingPin = true),
              ),
            if (!a.isOrg && a.credentialsConfirmed && (a.username ?? '').isNotEmpty) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_change_username_btn'),
                icon: Icons.alternate_email,
                label: t('Change username', 'የተጠቃሚ ስም ቀይር', 'Maqaa fayyadamaa jijjiiri', 'ስም ተጠቃሚ ቀይር'),
                onTap: () => _changeUsername(a),
              ),
            ],
            if (!a.isOrg && a.credentialsConfirmed) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_link_device_btn'),
                icon: Icons.devices_other_outlined,
                label: t('Use this device with my account', 'ይህን መሣሪያ ከመለያዬ ጋር ተጠቀም',
                    'Meeshaa kana akkaawuntii kiyya waliin fayyadami', 'ነዚ መሳርሒ ምስ ኣካውንተይ ተጠቐም'),
                onTap: _linkThisDevice,
              ),
            ],
            if (a.isOrgAdmin) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_open_clinic_portal_btn'),
                icon: Icons.local_hospital_outlined,
                label: 'Clinical Portal',
                onTap: () => _openWorkspace(a),
              ),
            ],
            if (a.isOrgCaregiver) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_open_caregiver_dashboard_btn'),
                icon: Icons.tune_rounded,
                label: 'Caregiver Dashboard',
                onTap: () => _openWorkspace(a),
              ),
            ],
            if (a.isAdmin) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_open_admin_btn'),
                icon: Icons.admin_panel_settings_outlined,
                label: t('Admin Portal', 'የአስተዳዳሪ መግቢያ', 'Poortaala Bulchaa',
                    'ፖርታል ኣመሓዳሪ'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AdminDashboardScreen(api: _api)),
                ),
              ),
            ],
            const Divider(height: 1),
            _actionTile(
              key: const Key('account_sign_out_btn'),
              icon: Icons.logout,
              label: t('Sign out', 'ውጣ', 'Ba\'i', 'ኣውጽእ'),
              color: const Color(0xFFD32F2F),
              onTap: _signOut,
            ),
          ],
        ),
      ),
    ];
  }
}
