import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/auth_security.dart';
import '../services/sync_service.dart';
import '../services/trial_service.dart';

/// Modern, simplified Sign-Up & Sign-In screen.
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
      return 'PIN ቢያንስ ${AuthSecurity.minPinLength} ቁምፊ መሆን አለበት';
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
                'ስልክ ቁጥር ወይም PIN ትክክል አይደለም (Invalid phone or PIN).';
          });
        case AuthSignInStatus.notFound:
          setState(() {
            _signInError =
                'ይህ ስልክ ቁጥር አልተመዘገበም። መለያ ከሌለዎት Sign Up ያድርጉ፤ መለያ ካለዎት ኢንተርኔት ያገናኙና ይግቡ (No account for this phone. Sign Up to create one, or connect to the internet to sign in if you already have one).';
          });
        case AuthSignInStatus.pinNotSet:
          setState(() {
            _signInError =
                'ለዚህ መለያ PIN አልተዘጋጀም። እባክዎ በምዝገባ (Sign Up) PIN ያዘጋጁ።';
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

  void _showTermsSheet(bool isHighContrast) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          isHighContrast ? const Color(0xFF141414) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isHighContrast
                          ? Colors.white24
                          : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      color: isHighContrast
                          ? Colors.white
                          : const Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'የአጠቃቀም ስምምነት (Terms of Use)',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: isHighContrast
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isHighContrast
                            ? Colors.black
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isHighContrast
                              ? Colors.white24
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        buildAgreementText(),
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: isHighContrast
                              ? Colors.white
                              : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: const Color(0xFF2563EB),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    setState(() => _agreed = true);
                    Navigator.of(sheetContext).pop();
                  },
                  child: const Text(
                    'ተስማምቻለሁ (I Agree)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  InputDecoration _modernInputDecoration({
    required bool isHighContrast,
    required String label,
    required String hint,
    required IconData icon,
    String? errorText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: errorText,
      prefixIcon: Icon(
        icon,
        size: 20,
        color: isHighContrast ? Colors.white70 : const Color(0xFF64748B),
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor:
          isHighContrast ? const Color(0xFF1F1F1F) : const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: isHighContrast ? Colors.white24 : const Color(0xFFE2E8F0),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.red.shade400),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.red.shade600, width: 1.8),
      ),
    );
  }

  Widget _buildGradientButton({
    required Key buttonKey,
    required String label,
    required VoidCallback? onPressed,
    required bool isHighContrast,
  }) {
    final enabled = onPressed != null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: enabled && !isHighContrast
            ? const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF4F46E5)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              )
            : null,
        color: enabled
            ? (isHighContrast ? const Color(0xFF2563EB) : null)
            : (isHighContrast
                ? const Color(0xFF262626)
                : const Color(0xFFE2E8F0)),
        boxShadow: enabled && !isHighContrast
            ? [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: FilledButton(
        key: buttonKey,
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor:
              isHighContrast ? Colors.white38 : const Color(0xFF94A3B8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: onPressed,
        child: _isSubmitting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isHighContrast =
        ref.watch(settingsProvider.select((s) => s.highContrast));

    return Scaffold(
      backgroundColor: isHighContrast ? Colors.black : const Color(0xFFF1F5F9),
      body: Container(
        decoration: isHighContrast
            ? null
            : const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFFF8FAFC),
                    Color(0xFFEEF4FF),
                    Color(0xFFF5F3FF),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color:
                        isHighContrast ? const Color(0xFF141414) : Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: isHighContrast
                          ? Colors.white38
                          : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
                    ),
                    boxShadow: isHighContrast
                        ? null
                        : [
                            BoxShadow(
                              color: const Color(0xFF1E293B)
                                  .withValues(alpha: 0.07),
                              blurRadius: 32,
                              offset: const Offset(0, 12),
                            ),
                          ],
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Centered Liquid Glass Logo with soft glow
                      Center(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: isHighContrast
                                ? null
                                : [
                                    BoxShadow(
                                      color: const Color(0xFF3B82F6)
                                          .withValues(alpha: 0.22),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/logo/app_logo_liquid_glass.png',
                              width: 60,
                              height: 60,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Ethio AAC',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: isHighContrast
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isSignInMode
                            ? 'በስልክ ቁጥርዎና PIN ይግቡ (Sign In)'
                            : 'የ2 ወር ነፃ የሙከራ ጊዜ ይጀምሩ (Sign Up)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: isHighContrast
                              ? Colors.white70
                              : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Modern Pill Mode Switcher
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isHighContrast
                              ? const Color(0xFF222222)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ModeTab(
                                key: const Key('auth_mode_signup'),
                                label: 'ምዝገባ (Sign Up)',
                                selected: !_isSignInMode,
                                isHighContrast: isHighContrast,
                                onTap: _isSubmitting
                                    ? null
                                    : () => setState(() {
                                          _isSignInMode = false;
                                          _signInError = null;
                                        }),
                              ),
                            ),
                            Expanded(
                              child: _ModeTab(
                                key: const Key('auth_mode_signin'),
                                label: 'ግባ (Sign In)',
                                selected: _isSignInMode,
                                isHighContrast: isHighContrast,
                                onTap: _isSubmitting
                                    ? null
                                    : () => setState(() {
                                          _isSignInMode = true;
                                          _signInError = null;
                                        }),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      if (_isSignInMode) ...[
                        TextField(
                          key: const Key('signin_phone_field'),
                          controller: _signInPhoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: _modernInputDecoration(
                            isHighContrast: isHighContrast,
                            label: 'ስልክ ቁጥር (Phone)',
                            hint: '09xxxxxxxx / 07xxxxxxxx',
                            icon: Icons.phone_android_rounded,
                            errorText:
                                _phoneErrorFor(_signInPhoneController.text),
                          ),
                          onChanged: (_) => setState(() => _signInError = null),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('signin_pin_field'),
                          controller: _signInPinController,
                          obscureText: _obscureSignInPin,
                          textInputAction: TextInputAction.done,
                          decoration: _modernInputDecoration(
                            isHighContrast: isHighContrast,
                            label: 'PIN / የይለፍ ቃል',
                            hint: 'ቢያንስ 4 ቁምፊ',
                            icon: Icons.lock_outline_rounded,
                            errorText: _pinErrorFor(_signInPinController.text),
                            suffixIcon: IconButton(
                              tooltip: _obscureSignInPin ? 'Show PIN' : 'Hide PIN',
                              icon: Icon(_obscureSignInPin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                              onPressed: () => setState(
                                  () => _obscureSignInPin = !_obscureSignInPin),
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
                              borderRadius: BorderRadius.circular(14),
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
                        const SizedBox(height: 22),
                        _buildGradientButton(
                          buttonKey: const Key('signin_submit_button'),
                          label: 'ግባ (Sign In)',
                          onPressed: _canSignIn ? _handleSignIn : null,
                          isHighContrast: isHighContrast,
                        ),
                      ] else ...[
                        TextField(
                          key: const Key('registration_name_field'),
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          decoration: _modernInputDecoration(
                            isHighContrast: isHighContrast,
                            label: 'ስም (Name)',
                            hint: 'ሙሉ ስምዎን ያስገቡ',
                            icon: Icons.person_outline_rounded,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('registration_phone_field'),
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: _modernInputDecoration(
                            isHighContrast: isHighContrast,
                            label: 'ስልክ ቁጥር (Phone)',
                            hint: '09xxxxxxxx / 07xxxxxxxx',
                            icon: Icons.phone_android_rounded,
                            errorText: _phoneErrorFor(_phoneController.text),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('registration_pin_field'),
                          controller: _pinController,
                          obscureText: _obscurePin,
                          textInputAction: TextInputAction.done,
                          decoration: _modernInputDecoration(
                            isHighContrast: isHighContrast,
                            label: 'PIN / የይለፍ ቃል',
                            hint: 'ቢያንስ 4 ቁምፊ',
                            icon: Icons.lock_outline_rounded,
                            errorText: _pinErrorFor(_pinController.text),
                            suffixIcon: IconButton(
                              tooltip: _obscurePin ? 'Show PIN' : 'Hide PIN',
                              icon: Icon(_obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                              onPressed: () =>
                                  setState(() => _obscurePin = !_obscurePin),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 20),

                        _buildGradientButton(
                          buttonKey: const Key('registration_submit_button'),
                          label: 'ተመዝገብ (Sign Up)',
                          onPressed: _canSubmit ? _handleRegister : null,
                          isHighContrast: isHighContrast,
                        ),

                        const SizedBox(height: 18),
                        Divider(
                          height: 1,
                          color: isHighContrast
                              ? Colors.white24
                              : const Color(0xFFE2E8F0),
                        ),
                        const SizedBox(height: 12),

                        // Separated Terms Checkbox at the Bottom
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: Checkbox(
                                key: const Key('registration_agree_checkbox'),
                                value: _agreed,
                                activeColor: const Color(0xFF2563EB),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                onChanged: (val) =>
                                    setState(() => _agreed = val ?? false),
                              ),
                            ),
                            Expanded(
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 2,
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        setState(() => _agreed = !_agreed),
                                    child: Text(
                                      'ስምምነቱን አንብቤ ተስማምቻለሁ',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: isHighContrast
                                            ? Colors.white
                                            : const Color(0xFF334155),
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    key: const Key('view_terms_button'),
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () =>
                                        _showTermsSheet(isHighContrast),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 2),
                                      child: Text(
                                        'የአጠቃቀም ስምምነት',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: isHighContrast
                                              ? const Color(0xFF60A5FA)
                                              : const Color(0xFF2563EB),
                                          decoration: TextDecoration.underline,
                                          decorationColor: isHighContrast
                                              ? const Color(0xFF60A5FA)
                                              : const Color(0xFF2563EB),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.isHighContrast,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isHighContrast;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? (isHighContrast ? const Color(0xFF1565C0) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected && !isHighContrast
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? (isHighContrast ? Colors.white : const Color(0xFF1565C0))
                : (isHighContrast ? Colors.white70 : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }
}
