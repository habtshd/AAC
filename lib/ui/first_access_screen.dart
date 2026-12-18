import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import '../services/device_account_service.dart';
import 'account_profile_screen.dart';

/// Opens the first-access screen once per app start when this device was just
/// turned into an account and its owner has not chosen their own credentials.
/// The person is never blocked: "Continue to the app" is always available.
class FirstAccessGate extends ConsumerStatefulWidget {
  const FirstAccessGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FirstAccessGate> createState() => _FirstAccessGateState();
}

class _FirstAccessGateState extends ConsumerState<FirstAccessGate> {
  bool _shown = false;

  void _maybeShow(DeviceClaim? claim) {
    if (_shown || claim == null || !claim.needsSetup) return;
    _shown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const FirstAccessScreen(),
      ));
    });
  }

  @override
  void initState() {
    super.initState();
    _maybeShow(ref.read(deviceClaimProvider));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DeviceClaim?>(deviceClaimProvider, (_, next) => _maybeShow(next));
    return widget.child;
  }
}

/// "Your account is ready!" - shows the assigned name, username and temporary
/// code, and lets the person choose their own name, username and password.
class FirstAccessScreen extends ConsumerStatefulWidget {
  const FirstAccessScreen({super.key, this.api});

  final AccountApi? api;

  @override
  ConsumerState<FirstAccessScreen> createState() => _FirstAccessScreenState();
}

class _FirstAccessScreenState extends ConsumerState<FirstAccessScreen> {
  late final AccountApi _api = widget.api ?? AccountApi();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final w = ref.read(deviceClaimProvider)?.welcome;
    _name.text = w?.displayName ?? '';
    _username.text = w?.username ?? '';
  }

  @override
  void dispose() {
    for (final c in [_name, _username, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String lang, String en, String am, String om, String ti) =>
      switch (lang) {
        'en' => en,
        'om' => om,
        'ti' => ti,
        _ => am,
      };

  Future<void> _save(String lang, DeviceWelcome w) async {
    if (_password.text != _confirm.text) {
      setState(() => _error = _t(lang, 'The two passwords do not match.',
          'ሁለቱ የይለፍ ቃሎች አይመሳሰሉም።', 'Jecha darbii lamaan wal hin madaalan.',
          'እቲ ክልቲኡ ቃል ሕላፈ ኣይተመሳሰለን።'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await _api.confirmCredentials(
        tempCode: w.tempCode,
        displayName: _name.text.trim(),
        username: _username.text.trim(),
        newPassword: _password.text,
      );
      if (!mounted) return;
      final claim = ref.read(deviceClaimProvider);
      ref.read(deviceClaimProvider.notifier).state = DeviceClaim(
        deviceId: claim?.deviceId ?? '',
        status: claim?.status ?? 'converted',
        convertedNow: false,
        account: account,
      );
      setState(() {
        _busy = false;
        _done = true;
      });
    } on AccountApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider).resolvedLanguage;
    final welcome = ref.watch(deviceClaimProvider)?.welcome;
    final scheme = Theme.of(context).colorScheme;
    String t(String en, String am, String om, String ti) => _t(lang, en, am, om, ti);

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              children: [
                Icon(Icons.check_circle_rounded, size: 64, color: scheme.primary),
                const SizedBox(height: 12),
                Text(
                  t(
                    'Your account is ready! Your previous activities and uploaded images have been saved.',
                    'መለያዎ ዝግጁ ነው! ቀደም ሲል ያደረጓቸው እንቅስቃሴዎች እና የሰቀሏቸው ምስሎች ተቀምጠዋል።',
                    'Akkaawuntiin kee qophiidha! Sochiiwwan kee duraanii fi suuraawwan ol-kaa\'ame kuufameera.',
                    'ኣካውንትካ ድሉው እዩ! ቀደም ዝገበርካዮም ንጥፈታትን ዝጸዓንካዮም ስእልታትን ተሓሊዮም ኣለዉ።',
                  ),
                  key: const Key('first_access_message'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 20),
                if (_done) ..._doneBody(t, scheme) else if (welcome != null) ..._setupBody(lang, welcome, t, scheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _doneBody(String Function(String, String, String, String) t, ColorScheme scheme) => [
        Container(
          key: const Key('first_access_done'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF2E7D32).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            t(
              'Your own username and password are saved. Use them to sign in on any device.',
              'የራስዎ የተጠቃሚ ስም እና የይለፍ ቃል ተቀምጠዋል። በማንኛውም መሣሪያ ለመግባት ይጠቀሙባቸው።',
              'Maqaan fayyadamaa fi jecha darbii kee kuufameera. Meeshaa kamiyyuu irratti seenuuf itti fayyadami.',
              'ናይ ባዕልኻ ስም ተጠቃሚን ቃል ሕላፈን ተቐሚጦም ኣለዉ። ኣብ ዝኾነ መሳርሒ ንምእታው ተጠቀመሎም።',
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 56,
          child: FilledButton(
            key: const Key('first_access_continue'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t('Continue to the app', 'ወደ መተግበሪያው ቀጥል', 'Gara appii itti fufi', 'ናብ ኣፕ ቀጽል')),
          ),
        ),
      ];

  Widget _row(String label, String value, {Key? key, bool big = false, bool copy = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline)),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  key: key,
                  style: TextStyle(
                    fontSize: big ? 30 : 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: big ? 6 : 0,
                  ),
                ),
              ],
            ),
          ),
          if (copy)
            IconButton(
              tooltip: 'Copy',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () => Clipboard.setData(ClipboardData(text: value)),
            ),
        ],
      ),
    );
  }

  InputDecoration _deco(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      );

  List<Widget> _setupBody(String lang, DeviceWelcome w,
      String Function(String, String, String, String) t, ColorScheme scheme) {
    return [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(t('Name', 'ስም', 'Maqaa', 'ስም'), w.displayName, key: const Key('first_access_name')),
            const Divider(height: 1),
            _row(t('Username', 'የተጠቃሚ ስም', 'Maqaa fayyadamaa', 'ስም ተጠቃሚ'), w.username,
                key: const Key('first_access_username'), copy: true),
            const Divider(height: 1),
            _row(t('Temporary login code', 'ጊዜያዊ የመግቢያ ኮድ', 'Koodii seensa yeroo', 'ግዝያዊ ኮድ መእተዊ'), w.tempCode,
                key: const Key('first_access_code'), big: true, copy: true),
            const SizedBox(height: 6),
            Text(
              t(
                'Write this code down and keep it private. It works until you choose your own password below.',
                'ይህን ኮድ ይጻፉና በሚስጥር ይያዙት። ከታች የራስዎን የይለፍ ቃል እስኪመርጡ ድረስ ይሰራል።',
                'Koodii kana barreessiitii iccitiin qabadhu. Hanga jecha darbii kee armaan gadii filattutti hojjeta.',
                'እዚ ኮድ ጽሓፎን ብሚስጢር ሓዞን። ንታሕቲ ናይ ባዕልኻ ቃል ሕላፈ ክሳብ እትመርጽ ይሰርሕ።',
              ),
              style: TextStyle(fontSize: 13, color: scheme.outline),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      Text(t('Make it yours', 'የራስዎ ያድርጉት', 'Kan kee godhi', 'ናትካ ግበሮ'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(_error!,
              key: const Key('first_access_error'),
              style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w600)),
        ),
      TextField(
        key: const Key('first_access_name_field'),
        controller: _name,
        maxLength: 60,
        decoration: _deco(t('Display name', 'የሚታየው ስም', 'Maqaa agarsiifamu', 'ዝረኤ ስም'), Icons.badge_outlined),
      ),
      const SizedBox(height: 10),
      TextField(
        key: const Key('first_access_username_field'),
        controller: _username,
        maxLength: 30,
        decoration: _deco(t('Username', 'የተጠቃሚ ስም', 'Maqaa fayyadamaa', 'ስም ተጠቃሚ'), Icons.alternate_email),
      ),
      const SizedBox(height: 10),
      TextField(
        key: const Key('first_access_password_field'),
        controller: _password,
        obscureText: true,
        decoration: _deco(t('New password (6+ characters)', 'አዲስ የይለፍ ቃል (6+ ቁምፊ)', 'Jecha darbii haaraa (mallattoo 6+)', 'ሓድሽ ቃል ሕላፈ (6+ ፊደል)'), Icons.lock_outline),
      ),
      const SizedBox(height: 10),
      TextField(
        key: const Key('first_access_confirm_field'),
        controller: _confirm,
        obscureText: true,
        decoration: _deco(t('Repeat the password', 'የይለፍ ቃሉን ይድገሙ', 'Jecha darbii irra deebi\'i', 'ቃል ሕላፈ ደገም'), Icons.lock_reset),
      ),
      const SizedBox(height: 18),
      SizedBox(
        height: 56,
        child: FilledButton(
          key: const Key('first_access_save'),
          onPressed: _busy ? null : () => _save(lang, w),
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(t('Save and continue', 'አስቀምጥና ቀጥል', 'Kuusiitii itti fufi', 'ቐምጥን ቀጽልን')),
        ),
      ),
      const SizedBox(height: 8),
      TextButton(
        key: const Key('first_access_later'),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(t('Continue to the app, set this up later', 'ወደ መተግበሪያው ቀጥል፣ በኋላ አዘጋጃለሁ',
            'Gara appii itti fufi, booda qopheessa', 'ናብ ኣፕ ቀጽል፣ ኣብ ደሓር ከዳሉ')),
      ),
      TextButton.icon(
        key: const Key('first_access_have_account'),
        icon: const Icon(Icons.login, size: 18),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => AccountProfileScreen(lang: lang)),
        ),
        label: Text(t('I already have an account on another device', 'በሌላ መሣሪያ ላይ መለያ አለኝ',
            'Meeshaa biraa irratti akkaawuntii qaba', 'ኣብ ካልእ መሳርሒ ኣካውንት ኣለኒ')),
      ),
    ];
  }
}
