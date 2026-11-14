import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/trial_service.dart';

/// First-launch registration screen for the 3-month (90-day) free trial.
/// Works 100% offline by saving to local storage first.
class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({super.key});

  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final ScrollController _agreementScrollController = ScrollController();

  bool _agreed = false;
  bool _isSubmitting = false;

  bool get _isNameValid => TrialService.isValidName(_nameController.text);

  bool get _isPhoneValid =>
      TrialService.isValidEthiopianPhone(_phoneController.text);

  bool get _canSubmit =>
      _isNameValid && _isPhoneValid && _agreed && !_isSubmitting;

  String? get _phoneErrorText {
    final text = _phoneController.text.trim();
    if (text.isEmpty) return null;
    if (!TrialService.isValidEthiopianPhone(text)) {
      return 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ (09xxxxxxxx ወይም 07xxxxxxxx)';
    }
    return null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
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
          );
      // Mark onboarding completed so the user goes straight to the existing home screen.
      await ref.read(settingsProvider.notifier).setOnboardingCompleted(true);
      // Trigger non-blocking sync attempt (safe when offline).
      ref.read(syncServiceProvider).syncIfNeeded();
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
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0288D1), Color(0xFF7B1FA2)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'አ',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'አማርኛ AAC - ምዝገባ',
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
                                  'የ3 ወር ነፃ የሙከራ ጊዜ ለመጀመር ይመዝገቡ',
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
                      const SizedBox(height: 20),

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
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: InputDecoration(
                          labelText: 'ስልክ ቁጥር',
                          hintText: '09xxxxxxxx ወይም 07xxxxxxxx',
                          errorText: _phoneErrorText,
                          prefixIcon: const Icon(Icons.phone_android),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 20),

                      // 3. Scrollable Amharic agreement text box (large readable font)
                      Container(
                        height: 210,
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

                      // 4. Agreement Checkbox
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

                      // 5. Submit button ("ተመዝገብ")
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
                        child: const Text(
                          'ተመዝገብ',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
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

