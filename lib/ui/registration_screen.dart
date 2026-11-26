import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/auth_security.dart';
import '../services/sync_service.dart';
import '../services/trial_service.dart';

/// First-launch registration (Sign Up) and returning-user Sign In screen.
/// Works 100% offline using local SQLite storage and syncs with Neon PostgreSQL
/// when internet is available.
class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({super.key});

  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _signInPhoneController = TextEditingController();
  final TextEditingController _signInPinController = TextEditingController();
  final ScrollController _agreementScrollController = ScrollController();

  bool _isSignInMode = false;
  bool _agreed = false;
  bool _isSubmitting = false;
  bool _obscurePin = true;
  bool _obscureSignInPin = true;
  String? _signInError;

  @override
  void initState() {
    super.initState();
    final trial = ref.read(trialStateProvider);
    if (trial.isRegistered && !trial.isSignedIn) {
      _isSignInMode = true;
      _signInPhoneController.text = trial.phone;
    }
  }

  bool get _isNameValid => TrialService.isValidName(_nameController.text);

  bool get _isPhoneValid =>
      TrialService.isValidEthiopianPhone(_phoneController.text);

  bool get _isPinValid =>
      AuthSecurity.isValidPinOrPassword(_pinController.text);

  bool get _canSubmit =>
      _isNameValid && _isPhoneValid && _isPinValid && _agreed && !_isSubmitting;

  bool get _canSignIn =>
      TrialService.isValidEthiopianPhone(_signInPhoneController.text) &&
      AuthSecurity.isValidPinOrPassword(_signInPinController.text) &&
      !_isSubmitting;

  String? _phoneErrorFor(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (!TrialService.isValidEthiopianPhone(text)) {
      return 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ (09xxxxxxxx ወይም 07xxxxxxxx)';
    }
    return null;
  }

  String? _pinErrorFor(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (!AuthSecurity.isValidPinOrPassword(text)) {
      return 'PIN ወይም የይለፍ ቃል ቢያንስ ${AuthSecurity.minPinLength} ቁምፊ መሆን አለበት';
    }
    return null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _signInPhoneController.dispose();
    _signInPinController.dispose();
    _agreementScrollController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (!_canSubmit) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);

    try {
      await ref.read(trialStateProvider.notifier).register(
            name: _nameController.text,
            phone: _phoneController.text,
            pin: _pinController.text,
          );
      await ref.read(settingsProvider.notifier).setOnboardingCompleted(true);
      ref.read(syncServiceProvider).syncIfNeeded();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _handleSignIn() async {
    if (!_canSignIn) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isSubmitting = true;
      _signInError = null;
    });

    try {
      final result = await ref.read(syncServiceProvider).signIn(
            phone: _signInPhoneController.text,
            pin: _signInPinController.text,
          );
      if (!mounted) return;
      switch (result.status) {
        case AuthSignInStatus.success:
          if (result.trialState != null) {
            ref
                .read(trialStateProvider.notifier)
                .updateFromSync(result.trialState!);
          }
          await ref.read(settingsProvider.notifier).setOnboardingCompleted(true);
        case AuthSignInStatus.invalidCredentials:
          setState(() {
            _signInError =
                'ስልክ ቁጥር ወይም PIN/የይለፍ ቃል ትክክል አይደለም (Invalid phone or PIN/password).';
          });
        case AuthSignInStatus.notFound:
          setState(() {
            _signInError =
                'ይህ ስልክ ቁጥር አልተመዘገበም። እባክዎ መጀመሪያ ይመዝገቡ (Account not found. Please Sign Up).';
          });
        case AuthSignInStatus.pinNotSet:
          setState(() {
            _signInError =
                'ለዚህ መለያ PIN አልተዘጋጀም። እባክዎ በምዝገባ (Sign Up) በኩል PIN ያዘጋጁ።';
          });
        case AuthSignInStatus.networkError:
          final detail = result.errorDetail;
          setState(() {
            _signInError =
                'ኢንተርኔት የለም ወይም ከሰርቨር ጋር መገናኘት አልተቻለም (Offline or server unreachable${detail != null && detail.isNotEmpty ? ': $detail' : ''}).';
          });
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHighContrast =
        ref.watch(settingsProvider.select((s) => s.highContrast));

    return Scaffold(
      backgroundColor: isHighContrast ? Colors.black : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Card(
                elevation: isHighContrast ? 0 : 3,
                color: isHighContrast ? const Color(0xFF141414) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: isHighContrast
                        ? Colors.white54
                        : const Color(0xFFE2E8F0),
                    width: 1.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'assets/logo/app_logo_liquid_glass.png',
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isSignInMode
                                      ? 'Ethio AAC - መግቢያ (Sign In)'
                                      : 'Ethio AAC - ምዝገባ (Sign Up)',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: isHighContrast
                                        ? Colors.white
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isSignInMode
                                      ? 'በስልክ ቁጥርዎና PIN/የይለፍ ቃልዎ ይግቡ'
                                      : 'የ2 ወር ነፃ የሙከራ ጊዜ ለመጀመር ይመዝገቡ',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isHighContrast
                                        ? Colors.white70
                                        : Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Mode Toggle: Sign Up vs Sign In
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: false,
                            icon: Icon(Icons.person_add_alt_1),
                            label: Text('ምዝገባ (Sign Up)',
                                key: Key('auth_mode_signup')),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            icon: Icon(Icons.login),
                            label: Text('ግባ (Sign In)',
                                key: Key('auth_mode_signin')),
                          ),
                        ],
                        selected: {_isSignInMode},
                        onSelectionChanged: _isSubmitting
                            ? null
                            : (sel) {
                                setState(() {
                                  _isSignInMode = sel.first;
                                  _signInError = null;
                                });
                              },
                      ),
                      const SizedBox(height: 20),

                      if (_isSignInMode) ...[
                        // Sign-In Phone
                        TextField(
                          key: const Key('signin_phone_field'),
                          controller: _signInPhoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: InputDecoration(
                            labelText: 'ስልክ ቁጥር (Phone)',
                            hintText: '09xxxxxxxx ወይም 07xxxxxxxx',
                            errorText:
                                _phoneErrorFor(_signInPhoneController.text),
                            prefixIcon: const Icon(Icons.phone_android),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() => _signInError = null),
                        ),
                        const SizedBox(height: 16),

                        // Sign-In PIN/Password
                        TextField(
                          key: const Key('signin_pin_field'),
                          controller: _signInPinController,
                          obscureText: _obscureSignInPin,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'PIN / የይለፍ ቃል (Password)',
                            hintText: 'ቢያንስ 4 ቁምፊ',
                            errorText: _pinErrorFor(_signInPinController.text),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscureSignInPin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                              onPressed: () => setState(
                                  () => _obscureSignInPin = !_obscureSignInPin),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() => _signInError = null),
                          onSubmitted: (_) => _handleSignIn(),
                        ),
                        if (_signInError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Text(
                              _signInError!,
                              style: TextStyle(
                                color: Colors.red.shade900,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),

                        FilledButton(
                          key: const Key('signin_submit_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 52),
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _canSignIn ? _handleSignIn : null,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'ግባ (Sign In)',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ] else ...[
                        // 1. Name field (ስም)
                        TextField(
                          key: const Key('registration_name_field'),
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'ስም',
                            hintText: 'ሙሉ ስምዎን ያስገቡ',
                            prefixIcon: const Icon(Icons.person_outline),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 16),

                        // 2. Phone number field (ስልክ ቁጥር)
                        TextField(
                          key: const Key('registration_phone_field'),
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: InputDecoration(
                            labelText: 'ስልክ ቁጥር',
                            hintText: '09xxxxxxxx ወይም 07xxxxxxxx',
                            errorText: _phoneErrorFor(_phoneController.text),
                            prefixIcon: const Icon(Icons.phone_android),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 16),

                        // 3. PIN / Password field
                        TextField(
                          key: const Key('registration_pin_field'),
                          controller: _pinController,
                          obscureText: _obscurePin,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'PIN / የይለፍ ቃል (Password)',
                            hintText: 'ቢያንስ 4 ቁምፊ (ለመግቢያ የሚያገለግል)',
                            errorText: _pinErrorFor(_pinController.text),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                              onPressed: () =>
                                  setState(() => _obscurePin = !_obscurePin),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 20),

                        // 4. Scrollable Amharic agreement text box
                        Container(
                          height: 190,
                          decoration: BoxDecoration(
                            color: isHighContrast
                                ? Colors.black
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isHighContrast
                                  ? Colors.white38
                                  : Colors.grey.shade300,
                              width: 1.2,
                            ),
                          ),
                          child: Scrollbar(
                            controller: _agreementScrollController,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              controller: _agreementScrollController,
                              padding: const EdgeInsets.all(14),
                              child: Text(
                                buildAgreementText(),
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.6,
                                  fontWeight: FontWeight.w500,
                                  color: isHighContrast
                                      ? Colors.white
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 5. Agreement Checkbox
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _agreed = !_agreed),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Row(
                              children: [
                                Checkbox(
                                  key: const Key('registration_agree_checkbox'),
                                  value: _agreed,
                                  onChanged: (val) =>
                                      setState(() => _agreed = val ?? false),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'ስምምነቱን አንብቤ ተስማምቻለሁ',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isHighContrast
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // 6. Submit button ("ተመዝገብ")
                        FilledButton(
                          key: const Key('registration_submit_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 52),
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _canSubmit ? _handleRegister : null,
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'ተመዝገብ',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
