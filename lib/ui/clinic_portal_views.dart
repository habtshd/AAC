import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';

/// Overview, Organization Settings and Admin Profile pages of the Clinical
/// Admin Portal. Every number comes from the server.

String clinicActionLabel(String action) => switch (action) {
      'org_registered' => 'Organization registered',
      'payment_started' => 'Payment started',
      'renewal_started' => 'Renewal started',
      'payment_reference_submitted' => 'Receipt sent for verification',
      'payment_cancelled' => 'Payment cancelled',
      'payment_confirmed' => 'Payment confirmed',
      'payment_rejected' => 'Payment rejected',
      'seats_created' => 'Seats and access codes created',
      'invitation_issued' => 'Invitation code issued',
      'invitation_revoked' => 'Invitation revoked',
      'caregiver_activated' => 'Caregiver activated their account',
      'caregiver_suspended' => 'Caregiver suspended',
      'caregiver_reactivated' => 'Caregiver reactivated',
      'caregiver_removed' => 'Caregiver removed',
      'caregiver_reset_issued' => 'Access reset code issued',
      'caregiver_reset_used' => 'Caregiver set a new password',
      'seat_increase_requested' => 'Seat increase requested',
      'seats_reduced' => 'Seats reduced',
      'subscription_cancel_scheduled' => 'Cancellation scheduled',
      'subscription_cancel_withdrawn' => 'Cancellation withdrawn',
      'org_settings_updated' => 'Organization details updated',
      'password_changed' => 'Password changed',
      'org_suspended' => 'Suspended by the app owner',
      'org_reinstated' => 'Reinstated by the app owner',
      _ => action.replaceAll('_', ' '),
    };

/// Message that explains why an organization has no access right now.
String? clinicAccessNotice(String status) => switch (status) {
      'pending_payment' =>
        'Your organization is waiting for its first payment. Seats and caregiver access codes are created once the payment is confirmed.',
      'expired' =>
        'Your subscription has expired. Caregivers cannot sign in, but nothing has been deleted. Renew to restore access.',
      'cancelled' =>
        'Your subscription was cancelled. Caregiver data is kept. Renew to restore access.',
      'suspended' => 'This organization is suspended. Contact the app owner.',
      'past_due' =>
        'Your monthly payment is overdue. Access continues for a short grace period; renew now to avoid interruption.',
      _ => null,
    };

// ---------------------------------------------------------------- overview --

class ClinicOverviewView extends StatelessWidget {
  const ClinicOverviewView({super.key, required this.ctx});
  final ClinicCtx ctx;

  List<double> _series(List<Map<String, dynamic>> rows, int today, int days) {
    final byDay = {for (final r in rows) asInt(r['day']): asInt(r['count']).toDouble()};
    return [for (var d = today - days + 1; d <= today; d++) byDay[d] ?? 0];
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      load: () async => asMap(await ctx.api.getJson('/api/org/admin/overview')),
      builder: (context, data) {
        final org = asMap(data['organization']);
        final seats = asMap(data['seats']);
        final today = asInt(data['today']);
        final status = (org['status'] ?? '').toString();
        final notice = clinicAccessNotice(status);
        final open = data['open_payment'] is Map ? asMap(data['open_payment']) : null;
        final purchased = asInt(seats['purchased']);
        final active = asInt(seats['active_caregivers']);
        final suspended = asInt(seats['suspended_caregivers']);
        final pending = asInt(seats['pending_invitations']);
        final unissued = asInt(seats['unissued']);
        final joins = _series(asMaps(data['joins_by_day']), today, 30);
        final usage = _series(asMaps(data['activity_by_day']), today, 14);
        final recent = asMaps(data['recent']);

        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(
              title: (org['name'] ?? 'Overview').toString(),
              subtitle: 'Clinical organization overview · ${(org['billing_cycle'] ?? 'monthly')} billing',
              actions: [
                FilledButton.icon(
                  key: const Key('clinic_overview_invite'),
                  onPressed: ctx.hasAccess ? () => ctx.go('codes') : null,
                  icon: const Icon(Icons.vpn_key_outlined, size: 18),
                  label: const Text('Access codes'),
                ),
              ],
            ),
            if (notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: ClinicNotice(notice, noticeKey: const Key('clinic_status_notice')),
              ),
            if (open != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ClinicNotice(
                  '${paymentKindLabel((open['kind'] ?? '').toString())} of '
                  '${fmtBirr(asInt(open['amount_birr']))}: '
                  '${paymentStatusLabel((open['status'] ?? '').toString())}. '
                  'Open Subscription & Billing to pay or check its status.',
                  isError: false,
                  noticeKey: const Key('clinic_open_payment_notice'),
                ),
              ),
            CardGrid(children: [
              StatCard(
                  label: 'Purchased seats',
                  value: '$purchased',
                  icon: Icons.event_seat_outlined,
                  hint: 'Caregiver accounts allowed',
                  onTap: () => ctx.go('seats')),
              StatCard(
                  label: 'Active caregivers',
                  value: '$active',
                  icon: Icons.verified_user_outlined,
                  color: AdminColors.good,
                  hint: suspended > 0 ? '$suspended suspended' : 'Using a seat',
                  onTap: () => ctx.go('caregivers')),
              StatCard(
                  label: 'Available seats',
                  value: '${asInt(seats['available'])}',
                  icon: Icons.add_circle_outline,
                  color: AdminColors.pro,
                  hint: 'Not yet taken by a caregiver'),
              StatCard(
                  label: 'Pending invitations',
                  value: '$pending',
                  icon: Icons.mark_email_unread_outlined,
                  color: AdminColors.warn,
                  hint: 'Codes waiting to be used',
                  onTap: () => ctx.go('codes')),
              StatCard(
                  label: 'Monthly subscription',
                  value: fmtBirr(asInt(org['monthly_amount_birr'])),
                  icon: Icons.payments_outlined,
                  hint: '$purchased × ${fmtBirr(asInt(org['price_per_seat_birr']))}',
                  onTap: () => ctx.go('billing')),
              StatCard(
                  label: 'Next billing date',
                  value: org['next_billing_at'] == null
                      ? '—'
                      : fmtDate(asIntOrNull(org['next_billing_at'])),
                  icon: Icons.event_outlined,
                  color: AdminColors.free,
                  hint: orgStatusLabel(status)),
            ]),
            const SectionLabel('Trends'),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 860;
              final joinPanel = Panel(
                title: 'Caregivers joined',
                subtitle: 'Last 30 days',
                child: AdminChart(
                  labels: [for (var d = today - 29; d <= today; d++) fmtDay(d)],
                  series: [ChartSeries('Joined', AdminColors.brand, joins)],
                  kind: ChartKind.bar,
                  height: 200,
                ),
              );
              final usagePanel = Panel(
                title: 'Caregivers active per day',
                subtitle: 'Last 14 days',
                child: AdminChart(
                  labels: [for (var d = today - 13; d <= today; d++) fmtDay(d)],
                  series: [ChartSeries('Active caregivers', AdminColors.pro, usage)],
                  height: 200,
                ),
              );
              final donut = Panel(
                title: 'Seat usage',
                subtitle: '$purchased seats purchased',
                child: purchased == 0
                    ? const EmptyState('No seats yet.')
                    : AdminDonut(unit: 'seats', slices: [
                        DonutSlice('Active', active, AdminColors.good),
                        DonutSlice('Suspended', suspended, AdminColors.bad),
                        DonutSlice('Pending', pending, AdminColors.warn),
                        DonutSlice('Open', unissued, AdminColors.free),
                      ]),
              );
              if (!wide) {
                return Column(children: [
                  joinPanel,
                  const SizedBox(height: 12),
                  usagePanel,
                  const SizedBox(height: 12),
                  donut,
                ]);
              }
              return Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: joinPanel),
                  const SizedBox(width: 12),
                  Expanded(child: usagePanel),
                ]),
                const SizedBox(height: 12),
                donut,
              ]);
            }),
            const SectionLabel('Recent activity'),
            Panel(
              child: recent.isEmpty
                  ? const EmptyState('Nothing has happened yet.', icon: Icons.history)
                  : Column(children: [
                      for (final r in recent) _LogTile(entry: r),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => ctx.go('activity'),
                          child: const Text('See all activity'),
                        ),
                      ),
                    ]),
            ),
          ],
        );
      },
    );
  }
}

/// One row of an activity list (also used by the Activity & Logs page).
class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry});
  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    final detail = (entry['detail'] ?? '').toString();
    final who = (entry['actor_name'] ?? '').toString();
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const CircleAvatar(
        radius: 16,
        backgroundColor: Color(0xFFEEF1F5),
        child: Icon(Icons.history, size: 17, color: AdminColors.muted),
      ),
      title: Text(clinicActionLabel((entry['action'] ?? '').toString())),
      subtitle: Text([if (who.isNotEmpty) who, if (detail.isNotEmpty) detail].join(' · ')),
      trailing: Text(ago(asIntOrNull(entry['at'])),
          style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
    );
  }
}

/// Public wrapper so the activity page can reuse the same row.
Widget clinicLogTile(Map<String, dynamic> entry) => _LogTile(entry: entry);

// ---------------------------------------------------------------- settings --

class ClinicSettingsView extends StatefulWidget {
  const ClinicSettingsView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicSettingsView> createState() => _ClinicSettingsViewState();
}

class _ClinicSettingsViewState extends State<ClinicSettingsView> {
  late final _name = TextEditingController(text: widget.ctx.org['name']?.toString());
  late final _email = TextEditingController(text: widget.ctx.org['email']?.toString());
  late final _phone = TextEditingController(text: widget.ctx.org['phone']?.toString());
  late final _address = TextEditingController(text: widget.ctx.org['address']?.toString());
  bool _busy = false;
  String? _error;
  String? _saved;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _saved = null;
    });
    try {
      await widget.ctx.api.postJson('/api/org/admin/settings', {
        'name': _name.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'address': _address.text.trim(),
      });
      if (!mounted) return;
      setState(() => _saved = 'Organization details saved.');
      await widget.ctx.refresh();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(
            title: 'Organization settings',
            subtitle: 'Contact details shown on invoices and receipts.'),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Panel(
              child: Column(children: [
                if (_error != null) ClinicNotice(_error!, noticeKey: const Key('clinic_settings_error')),
                if (_saved != null)
                  ClinicNotice(_saved!, isError: false, noticeKey: const Key('clinic_settings_saved')),
                ClinicField(
                    controller: _name, label: 'Organization name', icon: Icons.apartment_outlined),
                ClinicField(
                    controller: _email,
                    label: 'Organization email',
                    icon: Icons.mail_outline,
                    type: TextInputType.emailAddress),
                ClinicField(
                    controller: _phone,
                    label: 'Contact phone number',
                    icon: Icons.phone_outlined,
                    type: TextInputType.phone),
                ClinicField(
                    controller: _address,
                    label: 'Organization address',
                    icon: Icons.place_outlined),
                ClinicButton(
                    label: 'Save changes',
                    icon: Icons.check,
                    busy: _busy,
                    onPressed: _save),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- profile --

class ClinicProfileView extends StatefulWidget {
  const ClinicProfileView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicProfileView> createState() => _ClinicProfileViewState();
}

class _ClinicProfileViewState extends State<ClinicProfileView> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _new2 = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _new2.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_new.text != _new2.text) {
      setState(() {
        _error = 'The new passwords do not match.';
        _done = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await widget.ctx.api.changeOrgPassword(_old.text, _new.text);
      if (!mounted) return;
      _old.clear();
      _new.clear();
      _new2.clear();
      setState(() => _done = 'Password changed.');
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.ctx.account;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            SizedBox(
                width: 120,
                child: Text(k, style: const TextStyle(color: AdminColors.muted))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const PageHeader(
            title: 'Admin profile', subtitle: 'Your Clinical Administrator account.'),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(children: [
              Panel(
                title: 'Account',
                child: Column(children: [
                  row('Full name', a?.displayName ?? '—'),
                  row('Username', a?.username ?? '—'),
                  row('Email', a?.email ?? '—'),
                  row('Role', 'Clinical Administrator'),
                  row('Organization', widget.ctx.name),
                  row('Signed in', a?.lastLoginAt == null ? '—' : fmtDateTime(a!.lastLoginAt)),
                ]),
              ),
              const SizedBox(height: 14),
              Panel(
                title: 'Change password',
                child: Column(children: [
                  if (_error != null) ClinicNotice(_error!, noticeKey: const Key('clinic_pw_error')),
                  if (_done != null)
                    ClinicNotice(_done!, isError: false, noticeKey: const Key('clinic_pw_done')),
                  ClinicField(
                      controller: _old,
                      label: 'Current password',
                      icon: Icons.lock_outline,
                      obscure: true),
                  ClinicField(
                      controller: _new,
                      label: 'New password',
                      icon: Icons.lock_reset,
                      obscure: true,
                      helper: '8–64 characters'),
                  ClinicField(
                      controller: _new2,
                      label: 'Repeat new password',
                      icon: Icons.lock_reset,
                      obscure: true),
                  ClinicButton(
                      label: 'Change password', busy: _busy, onPressed: _change),
                ]),
              ),
              const SizedBox(height: 14),
              ClinicButton(
                  label: 'Sign out',
                  icon: Icons.logout,
                  outlined: true,
                  onPressed: widget.ctx.signOut),
            ]),
          ),
        ),
      ],
    );
  }
}
