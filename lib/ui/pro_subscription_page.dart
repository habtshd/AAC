import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/subscription_service.dart';
import 'caregiver_dashboard_screen.dart';

/// Professional PRO Subscription management & upgrade screen for caregivers.
/// Clearly presents Free vs PRO benefits, configurable Monthly/Yearly plans,
/// server-validated Subscribe, and Restore Purchase.
/// Navigates directly to the PRO upgrade screen for [requestedFeature].
Future<void> openProUpgradePage(
  BuildContext context, {
  String? requestedFeature,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => ProSubscriptionPage(requestedFeature: requestedFeature),
    ),
  );
}

class ProSubscriptionPage extends ConsumerStatefulWidget {
  const ProSubscriptionPage({super.key, this.requestedFeature});

  final String? requestedFeature;

  @override
  ConsumerState<ProSubscriptionPage> createState() =>
      _ProSubscriptionPageState();
}

class _ProSubscriptionPageState extends ConsumerState<ProSubscriptionPage> {
  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);
    final hc = ref.watch(settingsProvider.select((s) => s.highContrast));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ethio AAC PRO'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            key: const Key('pro_page_list'),
            padding: const EdgeInsets.all(20),
            children: [
              // Hero Status Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: hc
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF1565C0), Color(0xFF6A1B9A)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: hc ? const Color(0xFF1A1A1A) : null,
                  borderRadius: BorderRadius.circular(20),
                  border: hc ? Border.all(color: Colors.white54) : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: sub.isPro
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFFFB300),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            sub.isTrial
                                ? '1-MONTH FREE TRIAL'
                                : sub.isPro
                                    ? 'PRO ACTIVE'
                                    : sub.isExpired
                                        ? 'EXPIRED'
                                        : 'FREE PLAN',
                            key: const Key('pro_status_badge'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: sub.isPro ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.workspace_premium_rounded,
                            color: Colors.amber, size: 30),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      sub.isTrial
                          ? '1-Month Free Trial Active'
                          : sub.isPro
                              ? 'Ethio AAC PRO'
                              : 'Unlock All Languages',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      sub.isPro
                          ? '${sub.plan == SubscriptionPlan.yearly ? "Yearly" : sub.isTrial ? "Free Trial" : "Monthly"} • ${sub.daysRemaining} days left'
                          : sub.freeDaysLeft == null
                              ? 'The free trial lasts 30 days.'
                              : sub.freeDaysLeft == 0
                                  ? 'Your free trial is over. You are on the free plan: Amharic, female voice.'
                                  : 'Free trial: ${sub.freeDaysLeft} days left.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    ),
                    if (widget.requestedFeature != null && !sub.isPro) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${widget.requestedFeature} is included in PRO.',
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Two Clean, Modern Plan Cards: Free vs PRO
              LayoutBuilder(
                builder: (context, constraints) {
                  final freeCard = _DetailedPlanCard(
                    key: const Key('pro_free_card'),
                    title: 'Free',
                    priceLabel: '0 ETB',
                    subtitle: 'After the 30-day trial',
                    accentColor: const Color(0xFF2E7D32),
                    badgeText: !sub.hasAllVoices ? 'CURRENT' : 'INCLUDED',
                    icon: Icons.favorite_rounded,
                    features: const [
                      'Amharic, female voice',
                      'Up to 3 of your own tiles or images',
                      '1 folder and 1 category',
                      'Basic sentence builder',
                      'Talking works offline',
                    ],
                    excludedFeatures: const [
                      'English, Afaan Oromoo, Tigrigna',
                      'Male voice',
                      'Unlimited words and photos',
                      'Shared Community Library',
                    ],
                  );
                  final proCard = _DetailedPlanCard(
                    key: const Key('pro_paid_card'),
                    title: 'PRO',
                    priceLabel: '1,200 ETB / month',
                    subtitle: 'Yearly: 12,000 ETB (2 months free)',
                    accentColor: const Color(0xFF7B1FA2),
                    backgroundColor: hc ? null : const Color(0xFFFAF5FF),
                    elevation: 3,
                    badgeText: sub.isPro ? 'ACTIVE' : 'UPGRADE',
                    icon: Icons.workspace_premium_rounded,
                    features: const [
                      'Everything in Free',
                      'English boards + audio, male voice',
                      'Afaan Oromoo boards + audio',
                      'Tigrigna (ትግርኛ) boards + audio',
                      'Add custom words & photos',
                      'Record your own voice clips',
                      'Saved phrases & quick sentences',
                      'Custom layouts, themes & sizes',
                      'Extra vocabulary packs',
                      'Shared Community Library',
                      'Cloud sync & device restore',
                    ],
                  );

                  if (constraints.maxWidth >= 560) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: freeCard),
                        const SizedBox(width: 12),
                        Expanded(child: proCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      freeCard,
                      const SizedBox(height: 12),
                      proCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // Payment happens in Billing, where an administrator confirms it.
              FilledButton.icon(
                key: const Key('pro_open_billing_button'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 56)),
                icon: const Icon(Icons.workspace_premium_rounded),
                label: Text(sub.isPro ? 'Extend PRO' : 'Pay for PRO'),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const CaregiverDashboardScreen(
                            initialSection: 'plan'))),
              ),
              const SizedBox(height: 8),
              const Text(
                  'Pay by Telebirr or bank and enter the receipt number. PRO '
                  'starts after an administrator confirms it.',
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailedPlanCard extends StatelessWidget {
  const _DetailedPlanCard({
    super.key,
    required this.title,
    required this.priceLabel,
    required this.subtitle,
    required this.accentColor,
    required this.badgeText,
    required this.icon,
    required this.features,
    this.excludedFeatures = const [],
    this.backgroundColor,
    this.elevation = 1,
  });

  final String title;
  final String priceLabel;
  final String subtitle;
  final Color accentColor;
  final String badgeText;
  final IconData icon;
  final List<String> features;
  final List<String> excludedFeatures;
  final Color? backgroundColor;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: elevation,
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accentColor.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              priceLabel,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
            const Divider(height: 18),
            for (final item in features)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle_rounded,
                        size: 16, color: accentColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(fontSize: 13, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            for (final item in excludedFeatures)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.close_rounded,
                        size: 16, color: Colors.red.shade400),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
