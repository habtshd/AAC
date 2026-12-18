import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';
import 'clinic_payment.dart';
import 'clinic_views.dart';

// Subscription & Billing, Activity & Logs, Organization Settings, Admin Profile.

// ------------------------------------------------------------------ billing

class ClinicBillingView extends StatefulWidget {
  const ClinicBillingView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicBillingView> createState() => _ClinicBillingViewState();
}

class _ClinicBillingViewState extends State<ClinicBillingView> {
  final _key = GlobalKey<AsyncPanelState<Map<String, dynamic>>>();
  bool _busy = false;
  ClinicCtx get ctx => widget.ctx;

  void _reload() {
    _key.currentState?.reload();
    ctx.refresh();
  }

  Future<void> _post(
      String path, Map<String, dynamic> body, String done) async {
    setState(() => _busy = true);
    try {
      await ctx.api.postJson(path, body);
      if (mounted) toast(context, done);
      _reload();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(bool cancel, String endDate) async {
    if (cancel) {
      final yes = await confirmDialog(context,
          title: 'Cancel your subscription?',
          message:
              'Caregivers keep working until $endDate. After that sign-in is paused, but nothing is deleted and you can renew at any time.',
          confirmLabel: 'Cancel at period end',
          destructive: true);
      if (!yes) return;
    }
    await _post('/api/org/admin/billing/cancel', {'cancel': cancel},
        cancel ? 'Cancellation scheduled' : 'Cancellation withdrawn');
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      key: _key,
      load: () async => asMap(await ctx.api.getJson('/api/org/admin/billing')),
      builder: (context, d) {
        final org = asMap(d['organization']);
        final status = (org['status'] ?? '').toString();
        final open = d['open_payment'] is Map ? asMap(d['open_payment']) : null;
        final payments = asMaps(d['payments']);
        final history = asMaps(d['history']);
        final canRenew = open == null &&
            status != 'pending_payment' &&
            status != 'suspended';
        final canCancel = (status == 'active' || status == 'past_due') &&
            org['cancel_at_period_end'] != true;
        final seats = asInt(org['seats']);
        final price = asInt(org['price_per_seat_birr']);
        final current = d['current_price_per_seat_birr'];
        Widget kv(String k, Widget v) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                    child: Text(k,
                        style: const TextStyle(color: AdminColors.muted))),
                v,
              ]),
            );
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          PageHeader(
            title: 'Subscription & Billing',
            subtitle: 'Billed monthly: caregiver seats × price per seat.',
            actions: [
              if (canRenew)
                FilledButton.icon(
                  key: const Key('clinic_renew_btn'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AdminColors.brand),
                  onPressed: _busy
                      ? null
                      : () => _post('/api/org/admin/billing/checkout', {},
                          'Renewal payment created'),
                  icon: const Icon(Icons.autorenew, size: 18),
                  label: Text(status == 'active'
                      ? 'Pay next month early'
                      : 'Renew subscription'),
                ),
            ],
          ),
          if (open != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: ClinicPaymentCard(
                api: ctx.api,
                payment: open,
                instructions: (d['payment_instructions'] ?? '').toString(),
                onChanged: _reload,
                allowCancel: open['kind'] != 'initial',
              ),
            ),
          if (status == 'expired' || status == 'cancelled')
            const AttentionBanner(
              color: AdminColors.bad,
              icon: Icons.lock_outline,
              message:
                  'Caregiver sign-in is paused. All caregivers, seats and history are kept. Renew to reactivate everyone instantly.',
              actionLabel: '',
              onAction: _noop,
            ),
          Panel(
            title: 'Current subscription',
            trailing: OrgStatusPill(status),
            child: Column(children: [
              kv(
                  'Plan',
                  const Text('Monthly · per caregiver seat',
                      style: TextStyle(fontWeight: FontWeight.w600))),
              const Divider(height: 1),
              kv(
                  'Seat quantity',
                  Text('$seats',
                      key: const Key('clinic_bill_seats'),
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              const Divider(height: 1),
              kv(
                  'Price per seat',
                  Text(fmtBirr(price),
                      style: const TextStyle(fontWeight: FontWeight.w600))),
              const Divider(height: 1),
              kv(
                  'Monthly total',
                  Text(fmtBirr(asInt(org['monthly_amount_birr'])),
                      key: const Key('clinic_bill_total'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 17))),
              const Divider(height: 1),
              kv('Subscription started',
                  Text(fmtDate(asIntOrNull(org['subscription_started_at'])))),
              const Divider(height: 1),
              kv('Next renewal',
                  Text(fmtDate(asIntOrNull(org['next_billing_at'])))),
              if (org['cancel_at_period_end'] == true) ...[
                const Divider(height: 1),
                kv(
                    'Cancellation',
                    const Pill('Ends at renewal date',
                        color: AdminColors.free)),
              ],
              if (current is num && asInt(current) != price) ...[
                const Divider(height: 1),
                kv('Price at next renewal', Text(fmtBirr(asInt(current)))),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(
              key: const Key('clinic_bill_seats_btn'),
              onPressed: () => ctx.go('seats'),
              icon: const Icon(Icons.swap_vert, size: 18),
              label: const Text('Upgrade or reduce seats'),
            ),
            if (canCancel)
              OutlinedButton.icon(
                key: const Key('clinic_cancel_btn'),
                style:
                    OutlinedButton.styleFrom(foregroundColor: AdminColors.bad),
                onPressed: _busy
                    ? null
                    : () => _cancel(
                        true, fmtDate(asIntOrNull(org['next_billing_at']))),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('Cancel subscription'),
              ),
            if (org['cancel_at_period_end'] == true &&
                (status == 'active' || status == 'past_due'))
              FilledButton.tonal(
                  onPressed: _busy ? null : () => _cancel(false, ''),
                  child: const Text('Keep my subscription')),
          ]),
          const SizedBox(height: 14),
          const Panel(
            title: 'If a payment is missed',
            child: Text(
              'After the renewal date there is a 7-day grace period where caregivers keep working. '
              'After that, caregiver sign-in is paused. Nothing is deleted: renew and everyone regains access right away.',
              style: TextStyle(color: AdminColors.muted),
            ),
          ),
          const SizedBox(height: 14),
          Panel(
            title: 'Payment history',
            padding: const EdgeInsets.all(20),
            child: payments.isEmpty
                ? const EmptyState('No payments yet.')
                : Column(children: [
                    for (final p in payments) ...[
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.receipt_outlined,
                            color: AdminColors.muted),
                        title: Text(
                            '${paymentKindLabel(p['kind'].toString())} · ${fmtBirr(asInt(p['amount_birr']))}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([
                          fmtDate(asIntOrNull(p['created_at'])),
                          if ((p['reference'] ?? '').toString().isNotEmpty)
                            'Ref ${p['reference']}',
                          if ((p['note'] ?? '').toString().isNotEmpty)
                            p['note'].toString(),
                        ].join(' · ')),
                        trailing: Pill(
                            paymentStatusLabel(p['status'].toString()),
                            color: paymentStatusColor(p['status'].toString())),
                      ),
                      const Divider(height: 1),
                    ],
                  ]),
          ),
          const SizedBox(height: 14),
          Panel(
            title: 'Subscription history',
            child: history.isEmpty
                ? const EmptyState('No changes yet.')
                : Column(children: [
                    for (final h in history)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.timeline,
                            size: 19, color: AdminColors.muted),
                        title: Text(_historyText(h['event'].toString()),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            '${h['seats']} seats · ${orgStatusLabel(h['status'].toString())}'
                            '${(h['detail'] ?? '').toString().isEmpty ? '' : ' · ${h['detail']}'}'),
                        trailing: Text(fmtDate(asIntOrNull(h['at'])),
                            style: const TextStyle(
                                fontSize: 12, color: AdminColors.muted)),
                      ),
                  ]),
          ),
        ]);
      },
    );
  }
}

void _noop() {}

String _historyText(String e) => switch (e) {
      'initial_confirmed' => 'Subscription started',
      'renewal_confirmed' => 'Renewed',
      'seat_increase_confirmed' => 'Seats added',
      'seats_reduced' => 'Seats reduced',
      'payment_rejected' => 'Payment rejected',
      'became_past_due' => 'Payment overdue',
      'became_expired' => 'Subscription expired',
      'became_cancelled' => 'Subscription ended (cancelled)',
      'cancel_scheduled' => 'Cancellation scheduled',
      'cancel_withdrawn' => 'Cancellation withdrawn',
      'suspended_by_owner' => 'Suspended by the app owner',
      'reinstated_by_owner' => 'Reinstated by the app owner',
      _ => e.replaceAll('_', ' '),
    };

// ----------------------------------------------------------------- activity

class ClinicActivityView extends StatefulWidget {
  const ClinicActivityView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicActivityView> createState() => _ClinicActivityViewState();
}

class _ClinicActivityViewState extends State<ClinicActivityView> {
  int _page = 1;
  String _q = '';
  static const _size = 25;

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      const PageHeader(
        title: 'Activity & Logs',
        subtitle:
            'Everything that happened in your organization: sign-ins, invitations, seats and billing.',
      ),
      SizedBox(
        width: 320,
        height: 40,
        child: TextField(
          key: const Key('clinic_log_search'),
          onSubmitted: (v) => setState(() {
            _q = v.trim();
            _page = 1;
          }),
          decoration: InputDecoration(
            hintText: 'Search the log (press Enter)',
            prefixIcon: const Icon(Icons.search, size: 19),
            filled: true,
            fillColor: Colors.white,
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AdminColors.line)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AdminColors.line)),
          ),
        ),
      ),
      const SizedBox(height: 14),
      AsyncPanel<Map<String, dynamic>>(
        reloadKey: '$_page|$_q',
        load: () async => asMap(await ctx.api.getJson('/api/org/admin/activity',
            query: {'page': _page, 'page_size': _size, 'q': _q})),
        builder: (context, d) {
          final entries = asMaps(d['entries']);
          return Panel(
            child: entries.isEmpty
                ? const EmptyState('No activity found.')
                : Column(children: [
                    for (final e in entries) ...[
                      clinicLogTile(e),
                      const Divider(height: 1),
                    ],
                    PagerBar(
                      page: _page,
                      pageSize: _size,
                      total: asInt(d['total']),
                      onPage: (p) => setState(() => _page = p),
                    ),
                  ]),
          );
        },
      ),
    ]);
  }
}

// ----------------------------------------------------------------- settings

class ClinicSettingsView extends StatefulWidget {
  const ClinicSettingsView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicSettingsView> createState() => _ClinicSettingsViewState();
}

class _ClinicSettingsViewState extends State<ClinicSettingsView> {
  late final _name =
      TextEditingController(text: widget.ctx.org['name']?.toString());
  late final _email =
      TextEditingController(text: widget.ctx.org['email']?.toString());
  late final _phone =
      TextEditingController(text: widget.ctx.org['phone']?.toString());
  late final _address =
      TextEditingController(text: widget.ctx.org['address']?.toString());
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await widget.ctx.api.postJson('/api/org/admin/settings', {
        'name': _name.text,
        'email': _email.text,
        'phone': _phone.text,
        'address': _address.text,
      });
      await widget.ctx.refresh();
      if (mounted) setState(() => _done = 'Organization details saved.');
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      const PageHeader(
          title: 'Organization Settings',
          subtitle: 'Contact details for your clinical organization.'),
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Panel(
            padding: const EdgeInsets.all(22),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ClinicNotice(_error!),
                  if (_done != null) ClinicNotice(_done!, isError: false),
                  ClinicField(
                      controller: _name,
                      label: 'Organization name',
                      icon: Icons.local_hospital_outlined,
                      maxLength: 80),
                  ClinicField(
                      controller: _email,
                      label: 'Organization email',
                      icon: Icons.mail_outline,
                      type: TextInputType.emailAddress),
                  ClinicField(
                      controller: _phone,
                      label: 'Contact phone',
                      icon: Icons.phone_outlined,
                      type: TextInputType.phone),
                  ClinicField(
                      controller: _address,
                      label: 'Address',
                      icon: Icons.location_on_outlined,
                      maxLength: 200),
                  ClinicButton(
                      key: const Key('clinic_settings_save'),
                      label: 'Save changes',
                      busy: _busy,
                      onPressed: _save),
                ]),
          ),
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ profile

class ClinicProfileView extends StatefulWidget {
  const ClinicProfileView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicProfileView> createState() => _ClinicProfileViewState();
}

class _ClinicProfileViewState extends State<ClinicProfileView> {
  late final _name =
      TextEditingController(text: widget.ctx.account?.displayName);
  final _old = TextEditingController();
  final _new = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    for (final c in [_name, _old, _new]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await f();
      if (mounted) setState(() => _done = done);
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.ctx.account;
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      const PageHeader(
          title: 'Admin Profile',
          subtitle: 'Your Clinical Administrator account.'),
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              padding: const EdgeInsets.all(22),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ClinicNotice(_error!),
                    if (_done != null) ClinicNotice(_done!, isError: false),
                    Row(children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor:
                            AdminColors.brand.withValues(alpha: 0.12),
                        child:
                            const Icon(Icons.person, color: AdminColors.brand),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a?.displayName ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17)),
                              Text('@${a?.username ?? ''} · ${a?.email ?? ''}',
                                  style: const TextStyle(
                                      color: AdminColors.muted, fontSize: 13)),
                            ]),
                      ),
                      const Pill('Clinical Administrator',
                          color: AdminColors.brand),
                    ]),
                    const SizedBox(height: 18),
                    ClinicField(
                        controller: _name,
                        label: 'Display name',
                        icon: Icons.badge_outlined,
                        maxLength: 60),
                    ClinicButton(
                      label: 'Save name',
                      outlined: true,
                      busy: _busy,
                      onPressed: () => _run(() async {
                        await widget.ctx.api.updateName(_name.text.trim());
                        await widget.ctx.refresh();
                      }, 'Name saved.'),
                    ),
                  ]),
            ),
            const SizedBox(height: 14),
            Panel(
              title: 'Change password',
              padding: const EdgeInsets.all(22),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClinicField(
                        controller: _old,
                        label: 'Current password',
                        icon: Icons.lock_outline,
                        obscure: true),
                    ClinicField(
                        controller: _new,
                        label: 'New password (8+ characters)',
                        icon: Icons.lock_reset,
                        obscure: true),
                    ClinicButton(
                      key: const Key('clinic_change_password'),
                      label: 'Change password',
                      busy: _busy,
                      onPressed: () => _run(() async {
                        await widget.ctx.api
                            .changeOrgPassword(_old.text, _new.text);
                        _old.clear();
                        _new.clear();
                      }, 'Password changed.'),
                    ),
                  ]),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('clinic_sign_out'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: AdminColors.bad,
                  minimumSize: const Size.fromHeight(50)),
              onPressed: widget.ctx.signOut,
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
          ]),
        ),
      ),
    ]);
  }
}
