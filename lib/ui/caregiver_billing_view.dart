import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../services/account_api.dart';
import 'account_profile_screen.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'billing_plan.dart';
import 'clinic_common.dart';
import 'clinic_payment.dart';
import 'communicator_widgets.dart';

/// Subscription & billing for an independent caregiver.
///
/// Plan -> pay outside the app (Telebirr / bank) -> type the receipt reference
/// -> the app owner verifies it -> the subscription starts. Nothing here can
/// activate PRO by itself: the server answers with the state it confirmed.
class CaregiverPlanView extends ConsumerStatefulWidget {
  const CaregiverPlanView({super.key, required this.api, required this.account});

  final AccountApi api;
  final AccountInfo? account;

  @override
  ConsumerState<CaregiverPlanView> createState() => _CaregiverPlanViewState();
}

class _CaregiverPlanViewState extends ConsumerState<CaregiverPlanView> {
  int _reload = 0;
  String _cycle = 'yearly';
  bool _busy = false;
  int? _syncedExpiry;

  @override
  void initState() {
    super.initState();
    // Signed out, go straight to sign-in instead of asking them to find it.
    if (!widget.api.hasToken) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _signIn());
    }
  }

  Future<void> _signIn() async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AccountProfileScreen(
            lang: kUiLanguage, popWhenSignedIn: true),
      ),
    );
    _changed();
  }

  void _changed() {
    if (mounted) setState(() => _reload++);
  }

  Future<void> _checkout() async {
    setState(() => _busy = true);
    try {
      await widget.api.postJson('/api/auth/billing/checkout', {'cycle': _cycle});
      _changed();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Mirrors a server-confirmed subscription into the local feature gate.
  void _syncLocal(Map<String, dynamic> sub, String reference) {
    final expiry = asInt(sub['expires_at']);
    if (sub['active'] != true || expiry == _syncedExpiry) return;
    _syncedExpiry = expiry;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ref.read(subscriptionProvider.notifier).applyServerSubscription(
              yearly: sub['cycle'] == 'yearly',
              startedAt: DateTime.fromMillisecondsSinceEpoch(asInt(sub['started_at']), isUtc: true),
              expiresAt: DateTime.fromMillisecondsSinceEpoch(expiry, isUtc: true),
              reference: reference,
            );
      } catch (_) {
        // The local copy is only a cache; the server stays the source of truth.
        _syncedExpiry = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.api.hasToken) {
      // Only seen by someone who came back from sign-in without signing in.
      return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const PageHeader(title: 'Subscription & billing', subtitle: 'Your PRO plan.'),
        ClinicButton(
          key: const Key('caregiver_plan_signin'),
          label: 'Sign in to subscribe',
          icon: Icons.login,
          onPressed: _signIn,
        ),
      ]);
    }
    return AsyncPanel<Map<String, dynamic>>(
      reloadKey: _reload,
      load: () async => asMap(await widget.api.getJson('/api/auth/billing/me')),
      builder: (context, data) {
        final sub = asMap(data['subscription']);
        final open = data['open_payment'] is Map ? asMap(data['open_payment']) : null;
        final payments = asMaps(data['payments']);
        final pricing = asMap(data['pricing']);
        final prices = pricing['personal'] is Map ? PlanPrices.fromMap(asMap(pricing['personal'])) : null;
        final methods = asMaps(pricing['methods']);
        final active = sub['active'] == true;
        final confirmed = payments.where((p) => p['status'] == 'confirmed');
        // Paid, but in use on the allowed number of other devices.
        final blocked = data['device_blocked'] == true;
        if (!blocked) _syncLocal(sub, confirmed.isEmpty ? 'server' : (confirmed.first['reference'] ?? 'server').toString());
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            const PageHeader(
              title: 'Subscription & billing',
              subtitle: 'Pay monthly, or yearly and get months free.',
            ),
            Panel(
              title: active ? 'PRO' : 'Free plan',
              trailing: Pill(active ? 'Active' : 'Free',
                  color: active ? AdminColors.good : AdminColors.free, dot: true),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  active
                      ? '${cycleLabel((sub['cycle'] ?? 'monthly').toString())} plan · '
                          '${asInt(sub['days_left'])} days left · renews on ${fmtDate(asIntOrNull(sub['expires_at']))}'
                      : 'Upgrade to unlock every caregiver tool.',
                  key: const Key('caregiver_plan_status'),
                ),
                if (blocked)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'This plan is already used on the maximum number of devices, so PRO is off here. '
                      'Open Account > My devices to remove one.',
                      key: Key('caregiver_device_blocked'),
                      style: TextStyle(color: AdminColors.bad),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            if (open != null)
              ClinicPaymentCard(
                api: widget.api,
                payment: open,
                instructions: (pricing['payment_instructions'] ?? '').toString(),
                methods: methods,
                endpoint: '/api/auth/billing/payments',
                title: '${cycleLabel((open['cycle'] ?? 'monthly').toString())} subscription',
                detail: '${asInt(open['period_days'])} days of PRO',
                allowCancel: true,
                onChanged: _changed,
              )
            else if (prices != null)
              Panel(
                title: active ? 'Extend your plan' : 'Choose a plan',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  BillingCyclePicker(
                    prices: prices,
                    value: _cycle,
                    onChanged: (c) => setState(() => _cycle = c),
                  ),
                  if (active)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text('The new period is added after your current one, so paying early loses nothing.',
                          style: TextStyle(color: AdminColors.muted, fontSize: 13)),
                    ),
                  const SizedBox(height: 14),
                  ClinicButton(
                    key: const Key('caregiver_plan_continue'),
                    label: 'Continue to payment',
                    icon: Icons.payments_outlined,
                    busy: _busy,
                    onPressed: _checkout,
                  ),
                ]),
              ),
            const SectionLabel('Payment history'),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: payments.isEmpty
                  ? const EmptyState('No payments yet.', icon: Icons.receipt_long_outlined)
                  : Column(children: [
                      for (final p in payments)
                        ListTile(
                          key: Key('caregiver_payment_${asInt(p['id'])}'),
                          dense: true,
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(
                              '${cycleLabel((p['cycle'] ?? 'monthly').toString())} · ${fmtBirr(asInt(p['amount_birr']))}'),
                          subtitle: Text([
                            fmtDate(asIntOrNull(p['created_at'])),
                            if ((p['method'] ?? '').toString().isNotEmpty) '${p['method']}',
                            if ((p['reference'] ?? '').toString().isNotEmpty) 'Ref ${p['reference']}',
                            if ((p['note'] ?? '').toString().isNotEmpty) '${p['note']}',
                          ].join(' · ')),
                          trailing: Pill(paymentStatusLabel((p['status'] ?? '').toString()),
                              color: paymentStatusColor((p['status'] ?? '').toString())),
                        ),
                    ]),
            ),
          ],
        );
      },
    );
  }
}
