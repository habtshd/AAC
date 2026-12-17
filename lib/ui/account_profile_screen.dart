import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_portal_screen.dart';

/// Profile & account page.
///
/// Signed out: sign in or create an account with phone number + PIN. The
/// server decides the role: new accounts are caregivers; clinical accounts
/// wait for admin approval; the first admin is created with a setup code.
/// Signed in: shows role/status, lets the user rename, change PIN, sign out,
/// and (admins only) open the Admin Portal.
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
        await _api.changePin(_oldPin.text, _newPin.text);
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
    });
  }

  String _date(int ms) => DateTime.fromMillisecondsSinceEpoch(ms)
      .toLocal()
      .toString()
      .split(' ')
      .first;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Profile & Account', 'መገለጫ እና መለያ',
            'Ibsa fi Akkaawuntii', 'መግለጺን ኣካውንትን')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _error!,
                      key: const Key('account_error'),
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                if (_status != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_status!, key: const Key('account_status')),
                  ),
                if (_account == null) ..._signedOut() else ..._signedIn(_account!),
              ],
            ),
    );
  }

  Widget _field(
    Key key,
    TextEditingController c,
    String label, {
    bool obscure = false,
    TextInputType? type,
    int? maxLength,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: key,
          controller: c,
          obscureText: obscure,
          keyboardType: type,
          maxLength: maxLength,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  Widget _bigButton(Key key, String label, VoidCallback? onPressed) =>
      FilledButton(
        key: key,
        onPressed: onPressed,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        child: Text(label),
      );

  List<Widget> _signedOut() {
    final phoneLabel =
        t('Phone number', 'ስልክ ቁጥር', 'Lakkoofsa bilbilaa', 'ቁጽሪ ስልኪ');
    final pinLabel = t('PIN (at least 6 characters)', 'ፒን (ቢያንስ 6 ቁምፊ)',
        'PIN (xiqqaatu mallattoo 6)', 'ፒን (እንተወሓደ 6 ፊደል)');
    return [
      Text(
        _registerMode
            ? t('Create account', 'መለያ ፍጠር', 'Akkaawuntii uumi',
                'ኣካውንት ፍጠር')
            : t('Sign in', 'ግባ', 'Seeni', 'እተው'),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 16),
      if (_registerMode)
        _field(const Key('account_display_name'), _name,
            t('Your name', 'ስምዎ', 'Maqaa kee', 'ስምካ'),
            maxLength: 60),
      _field(const Key('account_phone'), _phone, phoneLabel,
          type: TextInputType.phone),
      _field(const Key('account_pin'), _pin, pinLabel, obscure: true),
      if (_registerMode) ...[
        Text(
          t('Account type', 'የመለያ ዓይነት', 'Gosa akkaawuntii',
              'ዓይነት ኣካውንት'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          ChoiceChip(
            key: const Key('account_type_caregiver'),
            label: Text(_roleLabel('caregiver')),
            selected: !_clinical,
            onSelected: (_) => setState(() => _clinical = false),
          ),
          ChoiceChip(
            key: const Key('account_type_clinical'),
            label: Text(_roleLabel('clinical')),
            selected: _clinical,
            onSelected: (_) => setState(() => _clinical = true),
          ),
        ]),
        if (_clinical)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t(
              'Clinical accounts must be approved by an administrator before they can be used.',
              'ክሊኒካዊ መለያዎች ከመጠቀማቸው በፊት በአስተዳዳሪ መጽደቅ አለባቸው።',
              'Akkaawuntiiwwan kiliinikaa osoo hin fayyadamin dura bulchaan mirkaneessuu qaba.',
              'ክሊኒካዊ ኣካውንትታት ቅድሚ ምጥቃሞም ብኣመሓዳሪ ክጸድቑ ኣለዎም።',
            )),
          ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('account_admin_code_toggle'),
          onPressed: () => setState(() => _showAdminCode = !_showAdminCode),
          child: Text(t('I have an admin setup code', 'የአስተዳዳሪ ማዋቀሪያ ኮድ አለኝ',
              'Koodii qindaa\'ina bulchaa qaba', 'ኮድ ምድላው ኣመሓዳሪ ኣለኒ')),
        ),
        if (_showAdminCode)
          _field(const Key('account_admin_code'), _adminCode,
              t('Admin setup code', 'የአስተዳዳሪ ማዋቀሪያ ኮድ',
                  'Koodii qindaa\'ina bulchaa', 'ኮድ ምድላው ኣመሓዳሪ'),
              obscure: true),
      ],
      const SizedBox(height: 8),
      _bigButton(
        const Key('account_submit_btn'),
        _busy
            ? t('Please wait…', 'እባክዎ ይጠብቁ…', 'Maaloo eegaa…', 'በይዘኦ ተጸበ…')
            : _registerMode
                ? t('Create account', 'መለያ ፍጠር', 'Akkaawuntii uumi',
                    'ኣካውንት ፍጠር')
                : t('Sign in', 'ግባ', 'Seeni', 'እተው'),
        _busy ? null : _submitAuth,
      ),
      const SizedBox(height: 8),
      TextButton(
        key: const Key('account_mode_toggle'),
        onPressed: () => setState(() {
          _registerMode = !_registerMode;
          _error = null;
        }),
        child: Text(_registerMode
            ? t('I already have an account', 'መለያ አለኝ', 'Akkaawuntii qaba',
                'ኣካውንት ኣለኒ')
            : t('Create a new account', 'አዲስ መለያ ፍጠር',
                'Akkaawuntii haaraa uumi', 'ሓድሽ ኣካውንት ፍጠር')),
      ),
    ];
  }

  List<Widget> _signedIn(AccountInfo a) {
    return [
      Text(
        t('Account ID', 'የመለያ ቁጥር', 'Lakkoofsa akkaawuntii', 'ቁጽሪ ኣካውንት'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Text(a.id, key: const Key('account_user_id')),
      const SizedBox(height: 4),
      Text(a.phone),
      if (a.createdAt > 0)
        Text(t('Created: ${_date(a.createdAt)}', 'የተፈጠረበት: ${_date(a.createdAt)}',
            'Uumame: ${_date(a.createdAt)}', 'ዝተፈጠረሉ: ${_date(a.createdAt)}')),
      const SizedBox(height: 16),
      Wrap(spacing: 8, children: [
        Chip(
          key: const Key('account_role_chip'),
          label: Text(_roleLabel(a.role)),
        ),
        Chip(
          key: const Key('account_status_chip'),
          label: Text(_statusLabel(a.status)),
        ),
      ]),
      if (a.isPending)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(t(
            'An administrator needs to approve your clinical account.',
            'አስተዳዳሪ የክሊኒካዊ መለያዎን ማጽደቅ አለበት።',
            'Bulchaan akkaawuntii kiliinikaa kee mirkaneessuu qaba.',
            'ኣመሓዳሪ ክሊኒካዊ ኣካውንትካ ክጸድቕ ኣለዎ።',
          )),
        ),
      const SizedBox(height: 20),
      _field(const Key('account_display_name'), _name,
          t('Display name', 'የሚታየው ስም', 'Maqaa agarsiifamu', 'ዝረኤ ስም'),
          maxLength: 60),
      _bigButton(
        const Key('account_save_btn'),
        t('Save', 'አስቀምጥ', 'Kuusi', 'ቐምጥ'),
        _busy ? null : _saveName,
      ),
      const SizedBox(height: 16),
      if (_changingPin) ...[
        _field(const Key('account_old_pin'), _oldPin,
            t('Current PIN', 'አሁን ያለው ፒን', 'PIN yeroo ammaa', 'ናይ ሕጂ ፒን'),
            obscure: true),
        _field(const Key('account_new_pin'), _newPin,
            t('New PIN (at least 6 characters)', 'አዲስ ፒን (ቢያንስ 6 ቁምፊ)',
                'PIN haaraa (xiqqaatu mallattoo 6)', 'ሓድሽ ፒን (እንተወሓደ 6 ፊደል)'),
            obscure: true),
        _bigButton(
          const Key('account_pin_save_btn'),
          t('Change PIN', 'ፒን ቀይር', 'PIN jijjiiri', 'ፒን ቀይር'),
          _busy ? null : _savePin,
        ),
      ] else
        OutlinedButton(
          key: const Key('account_change_pin_btn'),
          onPressed: () => setState(() => _changingPin = true),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(t('Change PIN', 'ፒን ቀይር', 'PIN jijjiiri', 'ፒን ቀይር')),
        ),
      if (a.isAdmin) ...[
        const SizedBox(height: 16),
        _bigButton(
          const Key('account_open_admin_btn'),
          t('Open Admin Portal', 'የአስተዳዳሪ መግቢያ ክፈት', 'Poortaala Bulchaa banuu',
              'ፖርታል ኣመሓዳሪ ክፈት'),
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => AdminPortalScreen(api: _api)),
          ),
        ),
      ],
      const SizedBox(height: 16),
      OutlinedButton(
        key: const Key('account_sign_out_btn'),
        onPressed: _signOut,
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        child: Text(t('Sign out', 'ውጣ', 'Ba\'i', 'ኣውጽእ')),
      ),
    ];
  }
}
