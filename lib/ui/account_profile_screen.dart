import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import '../services/account_data.dart';
import 'account_devices_dialog.dart';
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
  const AccountProfileScreen({
    super.key,
    this.lang = 'am',
    this.popWhenSignedIn = false,
    this.initialRegisterMode,
  });

  /// Goes back to the caller as soon as sign-in or registration succeeds.
  final bool popWhenSignedIn;

  /// When set, skips the chooser and opens Sign in (`false`) or Create account
  /// (`true`) directly.
  final bool? initialRegisterMode;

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
  bool _obscurePin = true;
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
    if (widget.initialRegisterMode != null) {
      _registerMode = widget.initialRegisterMode!;
    }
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
            clinical: false,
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
        if (_returnForNewAccount()) return;
        if (widget.popWhenSignedIn) Navigator.of(context).pop();
      });

  /// A different account signed in: go back to the board, which opens that
  /// account's own tiles.
  bool _returnForNewAccount() {
    if (!accountDataSwitchPending || accountDataUnclaimed) return false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    return true;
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
    });
  }

  /// Opens a clinical screen and re-reads the session when it comes back, since
  /// signing in or registering there changes who is signed in.
  Future<void> _openClinical(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (!mounted || _returnForNewAccount()) return;
    await _load();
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
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FB),
      appBar: _account != null || canPop
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(
                _account != null
                    ? (widget.lang == 'en' ? 'Profile & Account' : 'መገለጫ እና መለያ')
                    : '',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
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

  List<Widget> _signedOut(ColorScheme scheme) {
    final isEn = widget.lang == 'en';
    String tr(String en, String am) => isEn ? en : am;
    const brandBlue = Color(0xFF1D4ED8);
    const ink = Color(0xFF0F172A);
    const muted = Color(0xFF64748B);

    InputDecoration inputStyle(String label, IconData icon, {Widget? suffix}) =>
        InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20, color: muted),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          counterText: '',
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
            borderSide: const BorderSide(color: brandBlue, width: 1.8),
          ),
        );

    Widget modePill({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          key: key,
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          elevation: selected ? 1 : 0,
          shadowColor: Colors.black.withValues(alpha: 0.08),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: onTap,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? ink : muted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return [
      Center(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: brandBlue.withValues(alpha: 0.14),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset(
              'assets/logo/app_logo_liquid_glass.png',
              width: 68,
              height: 68,
              fit: BoxFit.cover,
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Ethio AAC',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: ink,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        _registerMode
            ? tr('Create your account in one step', 'በአንድ እርምጃ መለያ ይፍጠሩ')
            : tr('Sign in to continue', 'ለመቀጠል ይግቡ'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, color: muted),
      ),
      const SizedBox(height: 22),
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Instant mode switch (Sign in | Create account)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  modePill(
                    key: const Key('account_tab_signin'),
                    label: tr('Sign in', 'ግባ'),
                    selected: !_registerMode,
                    onTap: () => setState(() {
                      _registerMode = false;
                      _error = null;
                    }),
                  ),
                  const SizedBox(width: 4),
                  modePill(
                    key: const Key('account_tab_register'),
                    label: tr('Create account', 'መለያ ፍጠር'),
                    selected: _registerMode,
                    onTap: () => setState(() {
                      _registerMode = true;
                      _error = null;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_registerMode) ...[
              TextField(
                key: const Key('account_display_name'),
                controller: _name,
                maxLength: 60,
                textInputAction: TextInputAction.next,
                decoration: inputStyle(
                  tr('Your name', 'ስምዎ'),
                  Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('account_phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: inputStyle(
                _registerMode
                    ? tr('Phone number (used for Telegram)', 'ስልክ ቁጥር (ለቴሌግራም የሚጠቀሙት)')
                    : tr('Phone number', 'ስልክ ቁጥር'),
                Icons.phone_outlined,
              ).copyWith(
                helperText: _registerMode
                    ? tr('Use the phone number registered on your Telegram',
                        'በቴሌግራም የተመዘገበውን ስልክ ቁጥር ያስገቡ')
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('account_pin'),
              controller: _pin,
              obscureText: _obscurePin,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                if (!_busy) _submitAuth();
              },
              decoration: inputStyle(
                tr('PIN (6+ characters)', 'ፒን (6+ ቁምፊ)'),
                Icons.lock_outline_rounded,
                suffix: IconButton(
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                  icon: Icon(
                    _obscurePin
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: muted,
                  ),
                ),
              ),
            ),
            if (_registerMode && _showAdminCode) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('account_admin_code'),
                controller: _adminCode,
                obscureText: true,
                decoration: inputStyle(
                  tr('Admin setup code', 'የአስተዳዳሪ ኮድ'),
                  Icons.admin_panel_settings_outlined,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 54,
              child: FilledButton(
                key: const Key('account_submit_btn'),
                onPressed: _busy ? null : _submitAuth,
                style: FilledButton.styleFrom(
                  backgroundColor: brandBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _registerMode
                            ? tr('Create account', 'መለያ ፍጠር')
                            : tr('Sign in', 'ግባ'),
                      ),
              ),
            ),
            if (_registerMode) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  key: const Key('account_admin_code_toggle'),
                  onPressed: () =>
                      setState(() => _showAdminCode = !_showAdminCode),
                  child: Text(
                    _showAdminCode
                        ? tr('Hide setup code', 'ኮድ ደብቅ')
                        : tr('Have a setup code?', 'የማዋቀሪያ ኮድ አለዎት?'),
                    style: const TextStyle(fontSize: 12.5, color: muted),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      // Clean one-tap clinic links
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          TextButton.icon(
            key: const Key('account_login_clinical'),
            onPressed: () => _openClinical(ClinicLoginScreen(api: _api)),
            icon: const Icon(Icons.medical_services_outlined, size: 17),
            label: Text(
              tr('Clinic sign in', 'የክሊኒክ መግቢያ'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          TextButton.icon(
            key: const Key('account_register_clinical_org'),
            onPressed: () => _openClinical(ClinicRegistrationScreen(api: _api)),
            icon: const Icon(Icons.business_outlined, size: 17),
            label: Text(
              tr('Register clinic', 'ክሊኒክ መዝግብ'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ];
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

  /// Shows the devices of this account. Freeing a place can give this device
  /// PRO, so the plan is asked for again.
  Future<void> _openDevices(String accountId) async {
    final changed = await showAccountDevicesDialog(context, _api, t);
    if (!changed || !mounted) return;
    _planFor = null;
    await _ensurePlan(accountId);
    final plan = _plan;
    if (plan == null || !mounted) return;
    try {
      await ProviderScope.containerOf(context, listen: false)
          .read(subscriptionProvider.notifier)
          .applyPlan(plan);
    } catch (_) {
      // Applied at the next start.
    }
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
      if (p['device_blocked'] == true)
        Padding(
          key: const Key('account_device_blocked'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            t(
                'PRO is already used on ${p['device_limit']} other devices. Talking still works here. To use PRO on this device, open "My devices" and remove one.',
                'PRO በሌሎች ${p['device_limit']} መሣሪያዎች ላይ ጥቅም ላይ ውሏል። እዚህ መናገር ይሰራል። PROን እዚህ ለመጠቀም "የእኔ መሣሪያዎች"ን ከፍተው አንዱን ያስወግዱ።',
                'PRO meeshaalee biroo ${p['device_limit']} irratti fayyadamaa jira. Dubbachuun asitti ni hojjeta. PRO asitti fayyadamuuf "Meeshaalee koo" banii tokko haqi.',
                'PRO ኣብ ካልኦት ${p['device_limit']} መሳርሒታት ኣብ ጥቕሚ ኣሎ። ምዝራብ ኣብዚ ይሰርሕ። PRO ኣብዚ ንምጥቃም "መሳርሒታተይ" ከፊትኩም ሓደ ኣውጽኡ።'),
            style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600),
          ),
        ),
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
            if (!a.isAdmin && !a.isOrg) ...[
              const Divider(height: 1),
              _actionTile(
                key: const Key('account_my_devices_btn'),
                icon: Icons.phonelink_lock_outlined,
                label: t('My devices', 'የእኔ መሣሪያዎች', 'Meeshaalee koo',
                    'መሳርሒታተይ'),
                onTap: () => _openDevices(a.id),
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
