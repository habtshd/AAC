import 'package:flutter/material.dart';

import '../services/account_api.dart';
import '../services/web_user_identity.dart';
import 'admin_dashboard_screen.dart';
import 'caregiver_dashboard_screen.dart';
import 'clinic_login_screen.dart';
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
  const AccountProfileScreen(
      {super.key, this.lang = 'am', this.popWhenSignedIn = false});

  /// Goes back to the caller as soon as sign-in or registration succeeds.
  final bool popWhenSignedIn;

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
  Map<dynamic, dynamic>? _plan;
  String? _planFor; // account the plan was asked for
  bool _loading = true;
  bool _busy = false;
  bool _registerMode = false;
  bool _showForm = false; // false: the two-way chooser (caregiver / clinical)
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
        'org_admin' => 'Clinical Administrator',
        'org_caregiver' => 'Clinical Caregiver',
        'admin' => t('Admin', 'አስተዳዳሪ', 'Bulchaa', 'ኣመሓዳሪ'),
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
        if (widget.popWhenSignedIn) Navigator.of(context).pop();
      });

  Future<void> _saveName() => _run(() async {
        final acct = await _api.updateName(_name.text.trim());
        if (!mounted) return;
        setState(() {
          _account = acct;
          _status = t('Saved.', 'ተቀምጧል።', 'Kuufameera.', 'ተቐሚጡ።');
        });
      });

  Future<void> _savePin() => _run(() async {
        if (_account?.isOrg == true) {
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

  void _signOut() {
    _api.signOut();
    setState(() {
      _account = null;
      _status = null;
      _error = null;
      _name.clear();
      _changingPin = false;
      _showForm = false;
    });
  }

  /// Opens a clinical screen and re-reads the session when it comes back, since
  /// signing in or registering there changes who is signed in.
  Future<void> _openClinical(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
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

  Widget _chooseCard({
    required Key key,
    required ColorScheme scheme,
    required IconData icon,
    required String title,
    required String body,
    required String cta,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    final fg = primary ? Colors.white : scheme.onSurface;
    return Material(
      color: primary ? scheme.primary : scheme.surface,
      borderRadius: BorderRadius.circular(24),
      elevation: primary ? 0 : 1,
      shadowColor: Colors.black26,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (primary ? Colors.white : scheme.primary).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: primary ? Colors.white : scheme.primary, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
                const SizedBox(height: 4),
                Text(body,
                    style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.78))),
                const SizedBox(height: 8),
                Text(cta,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: primary ? Colors.white : scheme.primary)),
              ]),
            ),
            Icon(Icons.chevron_right, color: fg.withValues(alpha: 0.7)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _chooser(ColorScheme scheme) => [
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
            t('Get started', 'ይጀምሩ', 'Jalqabi', 'ጀምር'),
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            t('Choose how you will use the app.', 'መተግበሪያውን እንዴት እንደሚጠቀሙ ይምረጡ።',
                'Akkamitti akka itti fayyadamtu filadhu.', 'ከመይ ከም እትጥቀም ምረጽ።'),
            style: TextStyle(color: scheme.outline),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 20),
        _chooseCard(
          key: const Key('account_register_caregiver'),
          scheme: scheme,
          icon: Icons.favorite_outline,
          title: t('Register as Caregiver', 'እንደ አሳዳጊ ይመዝገቡ', 'Akka Kunuunsaatti galmaa\'i',
              'ከም ኣላዪ ተመዝገብ'),
          body: t('For a parent or carer using the app on their own.',
              'መተግበሪያውን በግል ለሚጠቀም ወላጅ ወይም አሳዳጊ።',
              'Maatii ykn kunuunsaa dhuunfaadhaaf.', 'ንውልቀ-ሰብ ወላዲ ወይ ኣላዪ።'),
          cta: t('Create caregiver account', 'የአሳዳጊ መለያ ፍጠር', 'Akkaawuntii uumi',
              'ኣካውንት ፍጠር'),
          primary: true,
          onTap: () => setState(() {
            _showForm = true;
            _registerMode = true;
            _clinical = false;
            _error = null;
          }),
        ),
        const SizedBox(height: 12),
        _chooseCard(
          key: const Key('account_register_clinical_org'),
          scheme: scheme,
          icon: Icons.local_hospital_outlined,
          title: t('Register as Clinical Organization', 'እንደ ክሊኒካዊ ድርጅት ይመዝገቡ',
              'Akka Dhaabbata Kiliinikaatti galmaa\'i', 'ከም ክሊኒካዊ ትካል ተመዝገብ'),
          body: t('For a clinic that manages several caregivers under one monthly subscription.',
              'ብዙ አሳዳጊዎችን በአንድ ወርሃዊ ክፍያ ለሚያስተዳድር ክሊኒክ።',
              'Kiliinikii kunuunsaa baay\'ee jiʼaan tokko kaffaluun bulchu.',
              'ንብዙሓት ኣላይቲ ብሓደ ወርሓዊ ክፍሊት ዘመሓድር ክሊኒክ።'),
          cta: t('Set up organization', 'ድርጅት አዋቅር', 'Dhaabbata qindeessi', 'ትካል ኣቕድም'),
          onTap: () => _openClinical(ClinicRegistrationScreen(api: _api)),
        ),
        const SizedBox(height: 22),
        Center(
          child: Text(
            t('Already have an account?', 'መለያ አለዎት?', 'Akkaawuntii qabduu?', 'ኣካውንት ኣለካ?'),
            style: TextStyle(color: scheme.outline, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('account_login_caregiver'),
              onPressed: () => setState(() {
                _showForm = true;
                _registerMode = false;
                _error = null;
              }),
              icon: const Icon(Icons.favorite_outline, size: 18),
              label: Text(t('Login as Caregiver', 'እንደ አሳዳጊ ግባ', 'Kunuunsaatti seeni',
                  'ከም ኣላዪ እተው')),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('account_login_clinical'),
              onPressed: () => _openClinical(ClinicLoginScreen(api: _api)),
              icon: const Icon(Icons.local_hospital_outlined, size: 18),
              label: Text(t('Login as Clinical', 'እንደ ክሊኒካዊ ግባ', 'Kiliinikaatti seeni',
                  'ከም ክሊኒካዊ እተው')),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            ),
          ),
        ]),
      ];

  List<Widget> _signedOut(ColorScheme scheme) {
    if (!_showForm) return _chooser(scheme);
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('account_back_to_choice'),
          onPressed: () => setState(() {
            _showForm = false;
            _error = null;
          }),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text(t('Back', 'ተመለስ', 'Duubatti', 'ተመለስ')),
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
              t('Phone number', 'ስልክ ቁጥር', 'Lakkoofsa bilbilaa', 'ቁጽሪ ስልኪ'),
              Icons.phone_outlined,
              type: TextInputType.phone,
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
                    subtitle: t('Needs approval', 'ፈቃድ ያስፈልጋል',
                        'Eeyyama barbaada', 'ምርጋጽ የድሊ'),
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
            const Divider(height: 24),
            _actionTile(
              key: const Key('account_username_signin_btn'),
              icon: Icons.badge_outlined,
              label: t('Sign in with username', 'በተጠቃሚ ስም ግባ',
                  'Maqaa fayyadamaatiin seeni', 'ብስም ተጠቃሚ እተው'),
              onTap: _usernameSignIn,
            ),
            const Divider(height: 1),
            _actionTile(
              key: const Key('account_enter_link_code_btn'),
              icon: Icons.qr_code_2,
              label: t('I have a link code', 'የማገናኛ ኮድ አለኝ',
                  'Koodii wal-qabsiisaa qaba', 'ኮድ ምርኻብ ኣለኒ'),
              onTap: _enterLinkCode,
            ),
          ],
        ),
      ),
    ];
  }

  /// Sign in with the username and password chosen when the automatically
  /// created account was set up.
  Future<void> _usernameSignIn() async {
    final user = TextEditingController();
    final pass = TextEditingController();
    String? error;
    final acct = await showDialog<AccountInfo>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(t('Sign in with username', 'በተጠቃሚ ስም ግባ',
              'Maqaa fayyadamaatiin seeni', 'ብስም ተጠቃሚ እተው')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: user,
                autocorrect: false,
                decoration: InputDecoration(
                    labelText: t('Username', 'የተጠቃሚ ስም', 'Maqaa', 'ስም ተጠቃሚ')),
              ),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: InputDecoration(
                    labelText: t('Password or code', 'የይለፍ ቃል ወይም ኮድ',
                        'Jecha iccitii', 'ቃል ሕፍሽሽ')),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ')),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final a = await _api.deviceLogin(user.text.trim(), pass.text);
                  if (ctx.mounted) Navigator.of(ctx).pop(a);
                } on AccountApiException catch (e) {
                  setLocal(() => error = e.message);
                }
              },
              child: Text(t('Sign in', 'ግባ', 'Seeni', 'እተው')),
            ),
          ],
        ),
      ),
    );
    user.dispose();
    pass.dispose();
    if (acct == null || !mounted) return;
    setState(() {
      _account = acct;
      _name.text = acct.displayName;
      _error = null;
    });
  }

  /// Shows a one-time code that links another device to this account.
  Future<void> _linkAnotherDevice() async {
    String? code;
    String? error;
    try {
      code = await _api.deviceLinkCode();
    } on AccountApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Link another device', 'ሌላ መሣሪያ አገናኝ',
            'Meeshaa biraa wal-qabsiisi', 'ካልእ መሳርሒ ኣራኽብ')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (code != null) ...[
              Text(t(
                  'On the other device, open Profile, choose "I have a link code" and enter this code within 10 minutes. It works once.',
                  'በሌላው መሣሪያ ላይ ይህን ኮድ በ10 ደቂቃ ውስጥ ያስገቡ። አንድ ጊዜ ብቻ ይሰራል።',
                  'Meeshaa biraa irratti koodii kana daqiiqaa 10 keessatti galchi. al tokko qofa hojjeta.',
                  'ኣብቲ ካልእ መሳርሒ እዚ ኮድ ኣብ 10 ደቒቕ ኣእትዉ። ሓንሳብ ጥራይ ይሰርሕ።')),
              const SizedBox(height: 12),
              SelectableText(code,
                  key: const Key('account_link_code'),
                  style: Theme.of(ctx)
                      .textTheme
                      .headlineMedium
                      ?.copyWith(letterSpacing: 4)),
            ] else
              Text(error ?? ''),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t('Done', 'ተጠናቋል', 'Xumurame', 'ተወዲኡ')),
          ),
        ],
      ),
    );
  }

  /// On a new device: enter a link code from a signed-in device.
  Future<void> _enterLinkCode() async {
    final ctrl = TextEditingController();
    String? error;
    final owner = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(t('Link code', 'የማገናኛ ኮድ', 'Koodii wal-qabsiisaa',
              'ኮድ ምርኻብ')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: '8-character code'),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t('Cancel', 'ሰርዝ', 'Haqi', 'ሰርዝ')),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final o = await _api.deviceLink(ctrl.text.trim());
                  if (ctx.mounted) Navigator.of(ctx).pop(o);
                } on AccountApiException catch (e) {
                  setLocal(() => error = e.message);
                }
              },
              child: Text(t('Link', 'አገናኝ', 'Wal-qabsiisi', 'ኣራኽብ')),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (owner == null || owner.isEmpty) return;
    setWebUserId(owner);
    reloadApp();
  }

  // ------------------------------------------------------------ signed in --

  /// Asks the server for the plan once per account; the rows are simply left
  /// out when it cannot be reached.
  Future<void> _ensurePlan(String accountId) async {
    if (_planFor == accountId) return;
    _planFor = accountId;
    _plan = null;
    try {
      final plan = await _api.plan();
      if (mounted && _planFor == accountId) setState(() => _plan = plan);
    } catch (_) {}
  }

  List<Widget> _planRows() {
    final p = _plan;
    if (p == null) return const [];
    final plan = '${p['plan']}';
    final free = plan == 'free' || plan == 'free_ended';
    final until = (p[free ? 'free_ends_at' : 'paid_until'] as num?)?.toInt();
    final name = switch (plan) {
      'free' => t('Free trial', 'ነፃ ሙከራ', 'Yaalii bilisaa', 'ነፃ ፈተነ'),
      'free_ended' => t('Free plan', 'ነፃ ዕቅድ', 'Karoora bilisaa', 'ነፃ መደብ'),
      'pro' => 'PRO',
      'clinic' => t('Clinic', 'ክሊኒክ', 'Kilinika', 'ክሊኒክ'),
      'admin' => _roleLabel('admin'),
      _ => plan,
    };
    final includes = plan == 'free_ended'
        ? t('Amharic, female voice', 'አማርኛ፣ የሴት ድምፅ',
            'Afaan Amaaraa, sagalee dubartii', 'ኣምሓርኛ፣ ናይ ሰበይቲ ድምፂ')
        : t('All languages and voices', 'ሁሉም ቋንቋዎች እና ድምፆች',
            'Afaanota fi sagaleewwan hunda', 'ኩሎም ቋንቋታትን ድምፅታትን');
    Widget row(IconData icon, String label, String value, String key) =>
        Column(children: [
          const Divider(height: 1),
          _detailRow(icon, label, value, key: Key(key)),
        ]);
    return [
      row(Icons.workspace_premium_outlined,
          t('Plan', 'ዕቅድ', 'Karoora', 'መደብ'), name, 'account_plan'),
      if (plan == 'free')
        row(
            Icons.hourglass_bottom_outlined,
            t('Days left', 'የቀሩ ቀናት', 'Guyyoota hafan', 'ዝተረፉ መዓልታት'),
            '${p['free_days_left']}',
            'account_days_left'),
      if (until != null && plan != 'free_ended')
        row(Icons.event_outlined,
            t('Valid until', 'የሚያበቃበት', 'Hanga', 'ክሳብ'), _date(until),
            'account_valid_until'),
      row(Icons.record_voice_over_outlined,
          t('Includes', 'የሚያካትተው', 'Kan hammatu', 'ዘጠቓልሎ'), includes,
          'account_includes'),
    ];
  }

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
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  key: key,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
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
      // Own Material: the tile sits inside a decorated card, which would
      // otherwise hide the ink and trip a ListTile assertion.
      Material(
        type: MaterialType.transparency,
        child: ListTile(
          key: key,
          onTap: onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(icon, color: color),
          title: Text(label,
              style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          trailing: Icon(Icons.chevron_right, color: color),
        ),
      );

  List<Widget> _signedIn(AccountInfo a, ColorScheme scheme) {
    _ensurePlan(a.id);
    final initial = [a.displayName, a.username ?? '', a.phone, '?']
        .firstWhere((v) => v.isNotEmpty)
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
              a.displayName.isEmpty ? (a.phone.isNotEmpty ? a.phone : (a.username ?? '')) : a.displayName,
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
            if (a.createdAt > 0) ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.calendar_today_outlined,
                  t('Member since', 'አባል የሆኑበት', 'Miseensa kan ta\'e',
                      'ኣባል ዝኾንካሉ'),
                  _date(a.createdAt)),
            ],
            if ((a.lastLoginAt ?? 0) > 0) ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.login_outlined,
                  t('Last sign-in', 'መጨረሻ የገቡበት', 'Seensa dhumaa',
                      'መጨረሻ ዝኣተኻሉ'),
                  _date(a.lastLoginAt!),
                  key: const Key('account_last_login')),
            ],
            if ((a.username ?? '').isNotEmpty) ...[
              const Divider(height: 1),
              _detailRow(
                  Icons.alternate_email,
                  t('Username', 'የተጠቃሚ ስም', 'Maqaa fayyadamaa', 'ስም ተጠቃሚ'),
                  a.username!),
            ],
            if ((a.email ?? '').isNotEmpty) ...[
              const Divider(height: 1),
              _detailRow(Icons.mail_outline,
                  t('Email', 'ኢሜይል', 'Imeelii', 'ኢሜይል'), a.email!),
            ],
            ..._planRows(),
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
            if (a.isOrgAdmin) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_open_clinic_portal_btn'),
                icon: Icons.local_hospital_outlined,
                label: 'Clinical Portal',
                onTap: () => _openClinical(ClinicPortalScreen(api: _api)),
              ),
            ],
            if (a.isOrgCaregiver && a.status == 'active') ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_open_caregiver_dashboard_btn'),
                icon: Icons.dashboard_customize_outlined,
                label: t('Caregiver Dashboard', 'የአሳዳጊ ዳሽቦርድ', 'Daashboordii Kunuunsaa',
                    'ዳሽቦርድ ኣላዪ'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const CaregiverDashboardScreen())),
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
              key: const Key('account_link_device_btn'),
              icon: Icons.devices_outlined,
              label: t('Link another device', 'ሌላ መሣሪያ አገናኝ',
                  'Meeshaa biraa wal-qabsiisi', 'ካልእ መሳርሒ ኣራኽብ'),
              onTap: _linkAnotherDevice,
            ),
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
