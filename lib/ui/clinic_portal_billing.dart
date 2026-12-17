import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'billing_plan.dart';
import 'clinic_common.dart';
import 'clinic_payment.dart';
import 'clinic_portal_views.dart';

/// Subscription & Billing and Activity & Logs pages.
///
/// Prices, totals and dates are computed by the server. Payment is never
/// confirmed here: the clinic pays outside the app and types its receipt
/// reference; only the app owner can confirm it.

/// Lets the admin pick a new seat total and shows what it costs. Adding seats
/// opens a payment; reducing is refused by the server if caregivers use them.
Future<void> showChangeSeatsDialog(BuildContext context, ClinicCtx ctx) async {
  Map<String, dynamic> billing;
  try {
    billing = asMap(await ctx.api.getJson('/api/org/admin/billing'));
  } on AccountApiException catch (e) {
    if (context.mounted) toast(context, e.message, error: true);
    return;
  }
  if (!context.mounted) return;
  final org = asMap(billing['organization']);
  final current = asInt(org['seats']);
  final cycle = (org['billing_cycle'] ?? 'monthly').toString();
  final yearly = cycle == 'yearly';
  final seatPrices = billing['pricing'] is Map && asMap(billing['pricing'])['clinic_seat'] is Map
      ? PlanPrices.fromMap(asMap(asMap(billing['pricing'])['clinic_seat']))
      : null;
  final price = seatPrices?.amount(cycle) ??
      asIntOrNull(billing['current_price_per_seat_birr']) ??
      asInt(org['price_per_seat_birr']);
  final per = yearly ? 'year' : 'month';
  final controller = TextEditingController(text: '$current');
  String? error;
  var busy = false;
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(builder: (context, setState) {
      final target = int.tryParse(controller.text.trim()) ?? current;
      final delta = target - current;
      Future<void> submit() async {
        setState(() {
          busy = true;
          error = null;
        });
        try {
          final res = asMap(await ctx.api.postJson('/api/org/admin/billing/seats', {'seats': target}));
          if (dialogContext.mounted) Navigator.pop(dialogContext, (res['outcome'] ?? '').toString());
        } on AccountApiException catch (e) {
          setState(() {
            error = e.message;
            busy = false;
          });
        }
      }

      return AlertDialog(
        title: const Text('Change seat capacity'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('You have $current seats at ${fmtBirr(price)} per seat per $per.'),
            const SizedBox(height: 12),
            Row(children: [
              IconButton.filledTonal(
                key: const Key('clinic_seats_minus'),
                onPressed: target > 1
                    ? () => setState(() => controller.text = '${target - 1}')
                    : null,
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('clinic_seats_field'),
                  controller: controller,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Total seats'),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                key: const Key('clinic_seats_plus'),
                onPressed: () => setState(() => controller.text = '${target + 1}'),
                icon: const Icon(Icons.add),
              ),
            ]),
            const SizedBox(height: 12),
            if (delta > 0)
              Text(
                  'Adding $delta seat${delta == 1 ? '' : 's'}: you pay only for the rest of your current '
                  '${yearly ? 'year' : 'month'} (up to ${fmtBirr(delta * price)}); the exact amount is shown before you pay. '
                  'New codes are created when the payment is confirmed. '
                  'Your ${yearly ? 'yearly' : 'monthly'} total becomes ${fmtBirr(target * price)}.',
                  key: const Key('clinic_seats_preview'))
            else if (delta < 0)
              Text(
                  'Removing ${-delta} seat${delta == -1 ? '' : 's'}. Your ${yearly ? 'yearly' : 'monthly'} total becomes '
                  '${fmtBirr(target * price)} at the next renewal. Seats in use cannot be removed.',
                  key: const Key('clinic_seats_preview'))
            else
              const Text('Choose a different number of seats.', key: Key('clinic_seats_preview')),
            if (error != null) ...[
              const SizedBox(height: 10),
              ClinicNotice(error!, noticeKey: const Key('clinic_seats_error')),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            key: const Key('clinic_seats_confirm'),
            onPressed: busy || delta == 0 || target < 1 ? null : submit,
            child: Text(delta > 0 ? 'Continue to payment' : 'Reduce seats'),
          ),
        ],
      );
    }),
  );
  controller.dispose();
  if (result == null || !context.mounted) return;
  if (result == 'payment_required') {
    toast(context, 'Payment started. Complete it in Subscription & Billing.');
    ctx.go('billing');
  } else {
    toast(context, 'Seat capacity updated');
  }
  await ctx.refresh();
}

// ----------------------------------------------------------------- billing --

class ClinicBillingView extends StatefulWidget {
  const ClinicBillingView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicBillingView> createState() => _ClinicBillingViewState();
}

class _ClinicBillingViewState extends State<ClinicBillingView> {
  int _reload = 0;
  bool _busy = false;

  void _changed() {
    if (!mounted) return;
    setState(() => _reload++);
    widget.ctx.refresh();
  }

  Future<void> _checkout(Map<String, dynamic> org, PlanPrices? prices) async {
    var cycle = (org['billing_cycle'] ?? 'monthly').toString();
    if (prices != null) {
      final picked = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          var value = cycle;
          return StatefulBuilder(
            builder: (context, setState) => AlertDialog(
              title: const Text('Choose your plan'),
              content: SizedBox(
                width: 440,
                child: BillingCyclePicker(
                  prices: prices,
                  value: value,
                  units: asInt(org['seats'], 1),
                  unitName: 'seat',
                  onChanged: (c) => setState(() => value = c),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
                FilledButton(
                  key: const Key('clinic_checkout_confirm'),
                  onPressed: () => Navigator.pop(dialogContext, value),
                  child: const Text('Continue to payment'),
                ),
              ],
            ),
          );
        },
      );
      if (picked == null) return;
      cycle = picked;
    }
    setState(() => _busy = true);
    try {
      await widget.ctx.api.postJson('/api/org/admin/billing/checkout', {'billing_cycle': cycle});
      _changed();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setCancel(bool cancel) async {
    if (cancel) {
      final yes = await confirmDialog(context,
          title: 'Cancel subscription?',
          message:
              'Access continues until the end of the paid period. After that caregivers cannot sign in, but nothing is deleted and you can renew at any time.',
          confirmLabel: 'Cancel at period end',
          destructive: true);
      if (!yes) return;
    }
    try {
      await widget.ctx.api.postJson('/api/org/admin/billing/cancel', {'cancel': cancel});
      if (!mounted) return;
      toast(context, cancel ? 'Cancellation scheduled' : 'Cancellation withdrawn');
      _changed();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Widget _kv(String k, String v, {Key? key}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(color: AdminColors.muted))),
          Text(v, key: key, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      reloadKey: _reload,
      load: () async => asMap(await widget.ctx.api.getJson('/api/org/admin/billing')),
      builder: (context, data) {
        final org = asMap(data['organization']);
        final status = (org['status'] ?? '').toString();
        final open = data['open_payment'] is Map ? asMap(data['open_payment']) : null;
        final payments = asMaps(data['payments']);
        final history = asMaps(data['history']);
        final seats = asInt(org['seats']);
        final price = asInt(org['price_per_seat_birr']);
        final cycle = (org['billing_cycle'] ?? 'monthly').toString();
        final yearly = cycle == 'yearly';
        final pricingMap = data['pricing'] is Map ? asMap(data['pricing']) : const <String, dynamic>{};
        final seatPrices =
            pricingMap['clinic_seat'] is Map ? PlanPrices.fromMap(asMap(pricingMap['clinic_seat'])) : null;
        final methods = asMaps(pricingMap['methods']);
        final cancelling = org['cancel_at_period_end'] == true;
        final notice = clinicAccessNotice(status);
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(
              title: 'Subscription & billing',
              subtitle: yearly
                  ? 'Billed yearly: seats × yearly price per seat.'
                  : 'Billed monthly: seats × price per seat. Pay yearly and get months free.',
            ),
            if (notice != null)
              ClinicNotice(notice,
                  isError: status != 'pending_payment' && status != 'past_due',
                  noticeKey: const Key('clinic_billing_notice')),
            if (open != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ClinicPaymentCard(
                  api: widget.ctx.api,
                  payment: open,
                  instructions: (data['payment_instructions'] ?? '').toString(),
                  methods: methods,
                  onChanged: _changed,
                  allowCancel: true,
                ),
              ),
            LayoutBuilder(builder: (context, c) {
              final plan = Panel(
                title: 'Current plan',
                trailing: OrgStatusPill(status),
                child: Column(children: [
                  _kv('Caregiver seats', '$seats', key: const Key('clinic_billing_seats')),
                  _kv(yearly ? 'Yearly price per seat' : 'Price per seat',
                      fmtBirr(seatPrices?.amount(cycle) ?? price)),
                  _kv(yearly ? 'Yearly total' : 'Monthly total',
                      fmtBirr(asInt(org['cycle_amount_birr'], asInt(org['monthly_amount_birr']))),
                      key: const Key('clinic_billing_total')),
                  _kv('Billing cycle', cycleLabel(cycle)),
                  _kv('Subscription started',
                      org['subscription_started_at'] == null ? '—' : fmtDate(asIntOrNull(org['subscription_started_at']))),
                  _kv(cancelling ? 'Ends on' : 'Next renewal',
                      org['next_billing_at'] == null ? '—' : fmtDate(asIntOrNull(org['next_billing_at']))),
                  if (cancelling)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Cancellation is scheduled. Caregiver data is kept.',
                          style: TextStyle(color: AdminColors.warn)),
                    ),
                ]),
              );
              final actions = Panel(
                title: 'Manage subscription',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (open == null && status != 'suspended')
                    ClinicButton(
                      label: status == 'pending_payment'
                          ? 'Start first payment'
                          : status == 'active'
                              ? (yearly ? 'Pay next year early' : 'Pay next month early')
                              : 'Renew subscription',
                      icon: Icons.payments_outlined,
                      busy: _busy,
                      onPressed: () => _checkout(org, seatPrices),
                    ),
                  const SizedBox(height: 10),
                  ClinicButton(
                    label: 'Change seat capacity',
                    icon: Icons.tune,
                    outlined: true,
                    onPressed: widget.ctx.hasAccess && open == null
                        ? () => showChangeSeatsDialog(context, widget.ctx)
                        : null,
                  ),
                  const SizedBox(height: 10),
                  if (widget.ctx.hasAccess)
                    ClinicButton(
                      label: cancelling ? 'Withdraw cancellation' : 'Cancel subscription',
                      icon: cancelling ? Icons.undo : Icons.cancel_outlined,
                      outlined: true,
                      onPressed: () => _setCancel(!cancelling),
                    ),
                ]),
              );
              if (c.maxWidth < 760) {
                return Column(children: [plan, const SizedBox(height: 12), actions]);
              }
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: plan),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: actions),
              ]);
            }),
            const SectionLabel('Payment history'),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: payments.isEmpty
                  ? const EmptyState('No payments yet.', icon: Icons.receipt_long_outlined)
                  : Column(children: [
                      for (final p in payments)
                        ListTile(
                          key: Key('clinic_payment_${asInt(p['id'])}'),
                          dense: true,
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(
                              '${paymentKindLabel((p['kind'] ?? '').toString())} · ${fmtBirr(asInt(p['amount_birr']))}'),
                          subtitle: Text([
                            fmtDate(asIntOrNull(p['created_at'])),
                            cycleLabel((p['cycle'] ?? 'monthly').toString()),
                            if ((p['method'] ?? '').toString().isNotEmpty) '${p['method']}',
                            if ((p['reference'] ?? '').toString().isNotEmpty) 'Ref ${p['reference']}',
                            if ((p['note'] ?? '').toString().isNotEmpty) '${p['note']}',
                          ].join(' · ')),
                          trailing: Pill(paymentStatusLabel((p['status'] ?? '').toString()),
                              color: paymentStatusColor((p['status'] ?? '').toString())),
                        ),
                    ]),
            ),
            const SectionLabel('Subscription history'),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: history.isEmpty
                  ? const EmptyState('Nothing yet.', icon: Icons.timeline)
                  : Column(children: [
                      for (final h in history)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.timeline, size: 20),
                          title: Text((h['event'] ?? '').toString().replaceAll('_', ' ')),
                          subtitle: Text(
                              '${h['seats']} seats${(h['detail'] ?? '').toString().isEmpty ? '' : ' · ${h['detail']}'}'),
                          trailing: Text(fmtDate(asIntOrNull(h['at'])),
                              style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                        ),
                    ]),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- activity --

class ClinicActivityView extends StatefulWidget {
  const ClinicActivityView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicActivityView> createState() => _ClinicActivityViewState();
}

class _ClinicActivityViewState extends State<ClinicActivityView> {
  final _search = TextEditingController();
  int _page = 1;
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(
            title: 'Activity & logs',
            subtitle: 'Every administrative action in your organization.'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              key: const Key('clinic_activity_search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => setState(() {
                _q = v.trim();
                _page = 1;
              }),
              decoration: InputDecoration(
                hintText: 'Search the log (press Enter)',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            AsyncPanel<Map<String, dynamic>>(
              reloadKey: '$_page|$_q',
              load: () async => asMap(await widget.ctx.api.getJson('/api/org/admin/activity',
                  query: {'page': '$_page', 'page_size': '20', if (_q.isNotEmpty) 'q': _q})),
              builder: (context, data) {
                final entries = asMaps(data['entries']);
                if (entries.isEmpty) {
                  return const EmptyState('No activity found.', icon: Icons.history);
                }
                return Column(children: [
                  for (final e in entries) clinicLogTile(e),
                  PagerBar(
                    page: _page,
                    pageSize: asInt(data['page_size'], 20),
                    total: asInt(data['total']),
                    onPage: (p) => setState(() => _page = p),
                  ),
                ]);
              },
            ),
          ]),
        ),
      ],
    );
  }
}
