import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// Displays a simplified, modern developer profile and contact card.
class AboutDeveloperPage extends ConsumerWidget {
  const AboutDeveloperPage({super.key});

  static const String _nameAm = 'ሀብተማርያም ደለለው';
  static const String _nameEn = 'Habtemariam Delelew';
  static const String _team = 'brake.net';
  static const String _github = 'github.com/habtshd';
  static const String _telegram = '@habtemariamD';
  static const String _phone1 = '0962411927';
  static const String _phone2 = '0714176920';
  static const String _email = 'habtshdelelew@gmail.com';

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('$label copied: $value'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hc = ref.watch(settingsProvider).highContrast;
    final bg = hc ? Colors.black : const Color(0xFFF8FAFC);
    final surface = hc ? const Color(0xFF161616) : Colors.white;
    final border = hc ? Colors.white24 : const Color(0xFFE2E8F0);
    final primaryText = hc ? Colors.white : const Color(0xFF0F172A);
    final mutedText = hc ? Colors.white70 : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: bg,
        foregroundColor: primaryText,
        title: const Text(
          'About Developer',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: border),
                  boxShadow: hc
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Minimal Avatar
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F172A), Color(0xFF334155)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'HD',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Name & Team
                    Text(
                      _nameEn,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: primaryText,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _nameAm,
                      style: TextStyle(
                        fontSize: 15,
                        color: mutedText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: hc
                            ? const Color(0xFF262626)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _team,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: hc ? Colors.white : const Color(0xFF334155),
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),
                    Divider(height: 1, color: border),
                    const SizedBox(height: 14),

                    // Clean Contact Rows
                    _SimpleRow(
                      icon: Icons.code_rounded,
                      label: 'GitHub',
                      value: _github,
                      hc: hc,
                      primaryText: primaryText,
                      mutedText: mutedText,
                      onTap: () => _copy(context, 'GitHub', 'https://$_github'),
                    ),
                    _SimpleRow(
                      icon: Icons.send_rounded,
                      label: 'Telegram',
                      value: _telegram,
                      hc: hc,
                      primaryText: primaryText,
                      mutedText: mutedText,
                      onTap: () => _copy(context, 'Telegram', _telegram),
                    ),
                    _SimpleRow(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: _email,
                      hc: hc,
                      primaryText: primaryText,
                      mutedText: mutedText,
                      onTap: () => _copy(context, 'Email', _email),
                    ),

                    // Phone Numbers Row
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Icon(Icons.phone_outlined, size: 19, color: mutedText),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _PhoneChip(
                                  number: _phone1,
                                  hc: hc,
                                  border: border,
                                  primaryText: primaryText,
                                  onTap: () => _copy(context, 'Phone', _phone1),
                                ),
                                _PhoneChip(
                                  number: _phone2,
                                  hc: hc,
                                  border: border,
                                  primaryText: primaryText,
                                  onTap: () => _copy(context, 'Phone', _phone2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SimpleRow extends StatelessWidget {
  const _SimpleRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.hc,
    required this.primaryText,
    required this.mutedText,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool hc;
  final Color primaryText;
  final Color mutedText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 19, color: mutedText),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: primaryText,
                ),
              ),
            ),
            Icon(Icons.copy_rounded, size: 16, color: mutedText),
          ],
        ),
      ),
    );
  }
}

class _PhoneChip extends StatelessWidget {
  const _PhoneChip({
    required this.number,
    required this.hc,
    required this.border,
    required this.primaryText,
    required this.onTap,
  });

  final String number;
  final bool hc;
  final Color border;
  final Color primaryText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: hc ? const Color(0xFF262626) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              number,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: primaryText,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.copy_rounded,
              size: 13,
              color: hc ? Colors.white70 : const Color(0xFF64748B),
            ),
          ],
        ),
      ),
    );
  }
}
