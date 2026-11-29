import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/subscription_service.dart';

/// Professional PRO Subscription management & upgrade screen for caregivers.
/// Clearly presents Free vs PRO benefits, configurable Monthly/Yearly plans,
/// server-validated Subscribe, and Restore Purchase.
class ProSubscriptionPage extends ConsumerStatefulWidget {
  const ProSubscriptionPage({super.key, this.requestedFeature});

  final String? requestedFeature;

  @override
  ConsumerState<ProSubscriptionPage> createState() =>
      _ProSubscriptionPageState();
}

class _ProSubscriptionPageState extends ConsumerState<ProSubscriptionPage> {
  SubscriptionPlan _selectedPlan = SubscriptionPlan.yearly;
  final TextEditingController _receiptController = TextEditingController();
  bool _isBusy = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _receiptController.dispose();
    super.dispose();
  }

  Future<void> _handleStartTrial() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await ref.read(subscriptionProvider.notifier).startFreeTrial();
      if (!mounted) return;
      setState(() {
        _statusMessage =
            '1-Month Free PRO Trial activated (30 days)! All PRO features are now unlocked.';
        _isError = false;
      });
    } on SubscriptionValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleSubscribe() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await ref.read(subscriptionProvider.notifier).subscribe(
            plan: _selectedPlan,
            paymentReference: _receiptController.text,
          );
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'PRO subscription activated (${_selectedPlan == SubscriptionPlan.yearly ? 'Yearly' : 'Monthly'})!';
        _isError = false;
      });
    } on SubscriptionValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.message;
        _isError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Could not verify purchase right now. Please check internet connection and try again.';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleRestore() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final restored =
          await ref.read(subscriptionProvider.notifier).restorePurchase();
      if (!mounted) return;
      final sub = ref.read(subscriptionProvider);
      if (restored) {
        setState(() {
          _statusMessage =
              'PRO purchase restored (${sub.daysRemaining} days remaining).';
          _isError = false;
        });
      } else if (sub.isExpired) {
        setState(() {
          _statusMessage =
              'Previous PRO subscription has expired. Renew below to continue PRO features.';
          _isError = true;
        });
      } else {
        setState(() {
          _statusMessage = 'No active PRO purchase found for this account.';
          _isError = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Unable to reach server to restore purchase. Try again when online.';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  int get _yearlySavePercent =>
      ((1 - kProYearlyPriceBirr / (kProMonthlyPriceBirr * 12)) * 100)
          .round()
          .clamp(0, 99);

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
                          : 'Try PRO free for 30 days. Amharic & English stay Free.',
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
                    subtitle: 'Forever free',
                    accentColor: const Color(0xFF2E7D32),
                    badgeText: !sub.isPro ? 'CURRENT' : 'INCLUDED',
                    icon: Icons.favorite_rounded,
                    features: const [
                      'Amharic & English boards',
                      'Natural voice audio',
                      'Basic sentence builder',
                      'Search & Amharic keyboard',
                      'Emergency & Kiosk mode',
                      '100% offline & accessible',
                    ],
                    excludedFeatures: const [
                      'Afaan Oromoo + audio',
                      'Tigrigna + audio',
                      'Custom words, photos & phrases',
                      'Cloud sync & restore',
                    ],
                  );
                  final proCard = _DetailedPlanCard(
                    key: const Key('pro_paid_card'),
                    title: 'PRO',
                    priceLabel: '$kProMonthlyPriceBirr ETB / mo',
                    subtitle:
                        'Or $kProYearlyPriceBirr ETB / yr (Save $_yearlySavePercent%)',
                    accentColor: const Color(0xFF7B1FA2),
                    backgroundColor: hc ? null : const Color(0xFFFAF5FF),
                    elevation: 3,
                    badgeText: sub.isPro ? 'ACTIVE' : '30D FREE',
                    icon: Icons.workspace_premium_rounded,
                    features: const [
                      'Everything in Free',
                      '1-Month Free Trial (30 days)',
                      'Afaan Oromoo boards + audio',
                      'Tigrigna (ትግርኛ) boards + audio',
                      'Add custom words & photos',
                      'Record your own voice clips',
                      'Saved phrases & quick sentences',
                      'Custom layouts, themes & sizes',
                      'Extra vocabulary packs',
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

              // Modern Unified Plan & Checkout Card
              Card(
                elevation: 0,
                color: hc ? const Color(0xFF141414) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: hc ? Colors.white38 : const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Segmented Plan Selector
                      Row(
                        children: [
                          Expanded(
                            child: _PlanTile(
                              key: const Key('pro_plan_monthly'),
                              title: 'Monthly',
                              price: '$kProMonthlyPriceBirr ETB',
                              subtitle: '30 days',
                              selected:
                                  _selectedPlan == SubscriptionPlan.monthly,
                              onTap: () => setState(() =>
                                  _selectedPlan = SubscriptionPlan.monthly),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PlanTile(
                              key: const Key('pro_plan_yearly'),
                              title: 'Yearly',
                              price: '$kProYearlyPriceBirr ETB',
                              subtitle: '365 days',
                              badge: 'SAVE $_yearlySavePercent%',
                              selected:
                                  _selectedPlan == SubscriptionPlan.yearly,
                              onTap: () => setState(() =>
                                  _selectedPlan = SubscriptionPlan.yearly),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Clean Filled Receipt Input
                      TextField(
                        key: const Key('pro_receipt_input'),
                        controller: _receiptController,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: hc
                              ? const Color(0xFF1F1F1F)
                              : const Color(0xFFF8FAFC),
                          hintText: 'Receipt / Transaction ID',
                          prefixIcon: const Icon(Icons.receipt_long_rounded,
                              size: 20),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: hc
                                  ? Colors.white24
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF1565C0),
                              width: 1.8,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                        ),
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _isError
                                ? Colors.red.shade50
                                : Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              color: _isError
                                  ? Colors.red.shade900
                                  : Colors.green.shade900,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),

                      if (!sub.isPro && !sub.hasUsedTrial) ...[
                        FilledButton.icon(
                          key: const Key('pro_start_trial_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 50),
                            backgroundColor: const Color(0xFF2E7D32),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.card_giftcard_rounded,
                              size: 20),
                          label: const Text(
                            'Start 1-Month Free Trial',
                            style: TextStyle(
                                fontSize: 15.5, fontWeight: FontWeight.bold),
                          ),
                          onPressed: _isBusy ? null : _handleStartTrial,
                        ),
                        const SizedBox(height: 10),
                      ],

                      FilledButton.icon(
                        key: const Key('pro_subscribe_button'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 50),
                          backgroundColor: const Color(0xFF1565C0),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.workspace_premium_rounded,
                                size: 20),
                        label: Text(
                          sub.isPro ? 'Extend PRO' : 'Subscribe to PRO',
                          style: const TextStyle(
                              fontSize: 15.5, fontWeight: FontWeight.bold),
                        ),
                        onPressed: _isBusy ? null : _handleSubscribe,
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: TextButton.icon(
                          key: const Key('pro_restore_button'),
                          icon: const Icon(Icons.restore_rounded, size: 18),
                          label: const Text('Restore Purchase'),
                          onPressed: _isBusy ? null : _handleRestore,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    super.key,
    required this.title,
    required this.price,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String price;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? const Color(0xFF1565C0)
                : Colors.grey.shade300,
            width: selected ? 2.2 : 1.2,
          ),
          color: selected
              ? const Color(0xFF1565C0).withValues(alpha: 0.06)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
                if (badge != null) ...[
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB300),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge!,
                      style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              price,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1565C0),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
