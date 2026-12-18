import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';
import 'clinic_payment.dart';

// Overview, Caregivers, Invitations & Access Codes and Seat Management.
// Every number is read from the server; nothing here is sample data.

String _actionText(String a) => switch (a) {
      'org_registered' => 'Organization registered',
      'caregiver_activated' => 'Caregiver joined',
      'caregiver_login' => 'Caregiver signed in',
      'admin_login' => 'Administrator signed in',
      'caregiver_suspended' => 'Caregiver suspended',
      'caregiver_reactivated' => 'Caregiver reactivated',
      'caregiver_removed' => 'Caregiver removed',
      'caregiver_reset_issued' => 'Access reset issued',
      'caregiver_password_reset' => 'Caregiver reset their password',
      'invitation_issued' => 'Invitation created',
      'invitation_revoked' => 'Invitation revoked',
      'payment_started' => 'Payment started',
      'renewal_started' => 'Renewal started',
      'payment_reference_submitted' => 'Receipt submitted',
      'payment_confirmed' => 'Payment confirmed',
      'payment_rejected' => 'Payment rejected',
      'payment_cancelled' => 'Payment cancelled',
      'seat_increase_requested' => 'Seat increase requested',
      'seats_reduced' => 'Seats reduced',
      'subscription_cancel_scheduled' => 'Cancellation scheduled',
      'subscription_cancel_withdrawn' => 'Cancellation withdrawn',
      'org_settings_updated' => 'Settings updated',
      'password_changed' => 'Password changed',
      'org_suspended' => 'Suspended by the app owner',
      'org_reinstated' => 'Reinstated by the app owner',
      _ => a.replaceAll('_', ' '),
    };

String clinicActionText(String a) => _actionText(a);

Widget _logTile(Map<String, dynamic> e) {
  final who = (e['actor_name'] ?? '').toString();
  final detail = (e['detail'] ?? '').toString();
  return ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: const CircleAvatar(
      radius: 16,
      backgroundColor: Color(0xFFEFF6F5),
      child: Icon(Icons.bolt, size: 16, color: AdminColors.brand),
    ),
    title: Text(_actionText((e['action'] ?? '').toString()),
        style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(
        [if (who.isNotEmpty) who, if (detail.isNotEmpty) detail].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis),
    trailing: Text(ago(asIntOrNull(e['at'])),
        style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
  );
}

Widget clinicLogTile(Map<String, dynamic> e) => _logTile(e);

// ----------------------------------------------------------------- overview

class ClinicOverviewView extends StatelessWidget {
  const ClinicOverviewView({super.key, required this.ctx});
  final ClinicCtx ctx;

  Future<void> _startCheckout(BuildContext context) async {
    try {
      await ctx.api.postJson('/api/org/admin/billing/checkout', {});
      await ctx.refresh();
    } on AccountApiException catch (e) {
      if (context.mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      load: () async => asMap(await ctx.api.getJson('/api/org/admin/overview')),
      builder: (context, d) {
        final org = asMap(d['organization']);
        final seats = asMap(d['seats']);
        final status = (org['status'] ?? '').toString();
        final open = d['open_payment'] is Map ? asMap(d['open_payment']) : null;
        final today = asInt(d['today']);

        List<double> series(List<Map<String, dynamic>> rows, int days) {
          final by = {
            for (final r in rows) asInt(r['day']): asInt(r['count']).toDouble()
          };
          return [for (var i = days - 1; i >= 0; i--) by[today - i] ?? 0];
        }

        List<String> labels(int days) =>
            [for (var i = days - 1; i >= 0; i--) fmtDay(today - i)];

        final joins = series(asMaps(d['joins_by_day']), 30);
        final active = series(asMaps(d['activity_by_day']), 14);
        final occupied = asInt(seats['occupied']);
        final pending = asInt(seats['pending_invitations']);
        final unissued = asInt(seats['unissued']);

        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            PageHeader(
              title: (org['name'] ?? '').toString(),
              subtitle:
                  'Welcome back, ${ctx.account?.displayName ?? 'administrator'}. '
                  'Here is your organization at a glance.',
            ),
            _statusBanner(context, org, open),
            if (open != null && status != 'pending_payment')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _PaymentWithInstructions(
                    ctx: ctx, payment: open, allowCancel: true),
              ),
            if (status == 'pending_payment')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: open == null
                    ? Panel(
                        title: 'Payment needed',
                        subtitle:
                            'Your organization is created but not yet paid for.',
                        child: ClinicButton(
                          key: const Key('clinic_start_payment'),
                          label: 'Start payment',
                          icon: Icons.payments_outlined,
                          onPressed: () => _startCheckout(context),
                        ),
                      )
                    : _PaymentWithInstructions(ctx: ctx, payment: open),
              ),
            CardGrid(minWidth: 200, height: 148, children: [
              StatCard(
                  label: 'Purchased seats',
                  value: '${asInt(seats['purchased'])}',
                  hint: 'Caregiver capacity',
                  icon: Icons.event_seat_outlined),
              StatCard(
                  label: 'Active caregivers',
                  value: '${asInt(seats['active_caregivers'])}',
                  hint: asInt(seats['suspended_caregivers']) > 0
                      ? '${asInt(seats['suspended_caregivers'])} suspended'
                      : 'Signed up and working',
                  color: AdminColors.good,
                  icon: Icons.groups_outlined,
                  onTap: () => ctx.go('caregivers')),
              StatCard(
                  label: 'Available seats',
                  value: '${asInt(seats['available'])}',
                  hint: 'Not occupied by a caregiver',
                  color: AdminColors.pro,
                  icon: Icons.chair_alt_outlined,
                  onTap: () => ctx.go('seats')),
              StatCard(
                  label: 'Pending invitations',
                  value: '$pending',
                  hint: 'Codes not used yet',
                  color: AdminColors.warn,
                  icon: Icons.mark_email_unread_outlined,
                  onTap: () => ctx.go('invitations')),
              StatCard(
                  label: 'Monthly subscription',
                  value: fmtBirr(asInt(org['monthly_amount_birr'])),
                  hint:
                      '${asInt(org['seats'])} × ${fmtBirr(asInt(org['price_per_seat_birr']))} · Monthly',
                  icon: Icons.payments_outlined,
                  onTap: () => ctx.go('billing')),
              StatCard(
                  label: 'Next billing date',
                  value: fmtDate(asIntOrNull(org['next_billing_at'])),
                  hint: orgStatusLabel(status),
                  color: orgStatusColor(status),
                  icon: Icons.event_outlined,
                  onTap: () => ctx.go('billing')),
            ]),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth > 820;
              final usage = Panel(
                title: 'Seat usage',
                subtitle: 'How your purchased seats are being used',
                child: (occupied + pending + unissued) == 0
                    ? const SizedBox(
                        height: 120,
                        child: EmptyState(
                            'Seats appear once your payment is confirmed.'))
                    : AdminDonut(centerLabel: 'seats', slices: [
                        DonutSlice('In use', occupied, AdminColors.good),
                        DonutSlice('Invited', pending, AdminColors.warn),
                        DonutSlice('Unassigned', unissued, AdminColors.free),
                      ]),
              );
              final joinChart = Panel(
                title: 'Caregivers joined',
                subtitle: 'Last 30 days',
                child: AdminChart(
                    labels: labels(30),
                    kind: ChartKind.bar,
                    height: 190,
                    series: [ChartSeries('Joined', AdminColors.brand, joins)]),
              );
              final activity = Panel(
                title: 'Caregiver activity',
                subtitle: 'Caregivers active per day, last 14 days',
                child: AdminChart(labels: labels(14), height: 190, series: [
                  ChartSeries('Active caregivers', AdminColors.pro, active)
                ]),
              );
              if (!wide) {
                return Column(children: [
                  usage,
                  const SizedBox(height: 14),
                  joinChart,
                  const SizedBox(height: 14),
                  activity,
                ]);
              }
              return Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: usage),
                  const SizedBox(width: 14),
                  Expanded(child: joinChart),
                ]),
                const SizedBox(height: 14),
                activity,
              ]);
            }),
            const SizedBox(height: 14),
            Panel(
              title: 'Recent activity',
              trailing: TextButton(
                  onPressed: () => ctx.go('activity'),
                  child: const Text('View all')),
              child: asMaps(d['recent']).isEmpty
                  ? const EmptyState('No activity yet.')
                  : Column(children: [
                      for (final e in asMaps(d['recent'])) _logTile(e)
                    ]),
            ),
          ],
        );
      },
    );
  }

  Widget _statusBanner(BuildContext context, Map<String, dynamic> org,
      Map<String, dynamic>? open) {
    final status = (org['status'] ?? '').toString();
    final grace = fmtDate(asIntOrNull(org['grace_ends_at']));
    switch (status) {
      case 'past_due':
        return AttentionBanner(
          bannerKey: const Key('clinic_banner_past_due'),
          message:
              'Your monthly payment is overdue. Caregivers keep working until $grace, then sign-in is paused. Nothing is deleted.',
          actionLabel: 'Renew',
          onAction: () => ctx.go('billing'),
        );
      case 'expired':
      case 'cancelled':
        return AttentionBanner(
          bannerKey: const Key('clinic_banner_expired'),
          color: AdminColors.bad,
          icon: Icons.lock_outline,
          message: status == 'cancelled'
              ? 'Your subscription was cancelled. Caregiver sign-in is paused; all data is kept. Renew to restore access.'
              : 'Your subscription expired. Caregiver sign-in is paused; all data is kept. Renew to restore access.',
          actionLabel: 'Renew',
          onAction: () => ctx.go('billing'),
        );
      case 'suspended':
        return const AttentionBanner(
          color: AdminColors.bad,
          icon: Icons.block,
          message:
              'This organization is suspended by the app owner. Contact support.',
          actionLabel: '',
          onAction: _noop,
        );
    }
    if (org['cancel_at_period_end'] == true) {
      return AttentionBanner(
        color: AdminColors.free,
        icon: Icons.event_busy_outlined,
        message:
            'Your subscription ends on ${fmtDate(asIntOrNull(org['next_billing_at']))}.',
        actionLabel: 'Keep it',
        onAction: () => ctx.go('billing'),
      );
    }
    return const SizedBox.shrink();
  }
}

void _noop() {}

/// Loads the payment instructions for the first-payment card.
class _PaymentWithInstructions extends StatelessWidget {
  const _PaymentWithInstructions(
      {required this.ctx, required this.payment, this.allowCancel = false});
  final ClinicCtx ctx;
  final Map<String, dynamic> payment;
  final bool allowCancel;

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<String>(
      minHeight: 80,
      load: () async => (asMap(await ctx.api.getJson('/api/org/admin/billing'))[
                  'payment_instructions'] ??
              '')
          .toString(),
      builder: (context, text) => ClinicPaymentCard(
        api: ctx.api,
        payment: payment,
        instructions: text,
        onChanged: ctx.refresh,
        allowCancel: allowCancel,
      ),
    );
  }
}

// ---------------------------------------------------------- shared seat data

Future<Map<String, dynamic>> _loadSeats(ClinicCtx ctx) async =>
    asMap(await ctx.api.getJson('/api/org/admin/seats'));

/// Asks for an optional label, creates a code for a free seat and shows it once.
Future<bool> issueCodeFlow(
    BuildContext context, ClinicCtx ctx, Map<String, dynamic> seat) async {
  final label = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx2) => AlertDialog(
      title: Text('Invite a caregiver to seat ${seat['seat_no']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(
            'A one-time access code is created for this seat. Share it only with the caregiver you invite.'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('clinic_invite_label'),
          controller: label,
          maxLength: 60,
          decoration: const InputDecoration(
              labelText: 'Who is it for? (optional)',
              border: OutlineInputBorder()),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx2, false),
            child: const Text('Cancel')),
        FilledButton(
            key: const Key('clinic_invite_confirm'),
            onPressed: () => Navigator.pop(ctx2, true),
            child: const Text('Create code')),
      ],
    ),
  );
  final text = label.text.trim();
  label.dispose();
  if (go != true || !context.mounted) return false;
  try {
    final r = asMap(await ctx.api
        .postJson('/api/org/admin/seats/${seat['id']}/issue', {'label': text}));
    if (!context.mounted) return true;
    await showSecretDialog(context,
        title: 'Invitation code for seat ${r['seat_no']}',
        message:
            'Give this code to the caregiver. They choose Login as Clinical → Caregiver and enter it once.',
        code: (r['code'] ?? '').toString());
    return true;
  } on AccountApiException catch (e) {
    if (context.mounted) toast(context, e.message, error: true);
    return false;
  }
}

// --------------------------------------------------------------- caregivers

class ClinicCaregiversView extends StatefulWidget {
  const ClinicCaregiversView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicCaregiversView> createState() => _ClinicCaregiversViewState();
}

class _ClinicCaregiversViewState extends State<ClinicCaregiversView> {
  final _key = GlobalKey<AsyncPanelState<Map<String, dynamic>>>();
  String _query = '';
  String _filter = 'all';

  ClinicCtx get ctx => widget.ctx;

  Future<void> _act(Map<String, dynamic> m, String action) async {
    final name = (m['full_name'] ?? '').toString();
    if (action == 'remove') {
      final yes = await confirmDialog(context,
          title: 'Remove $name?',
          message:
              'They lose access immediately and their seat becomes free. Their history is kept in the activity log. This cannot be undone.',
          confirmLabel: 'Remove caregiver',
          destructive: true);
      if (!yes) return;
    } else if (action == 'suspend') {
      final yes = await confirmDialog(context,
          title: 'Suspend $name?',
          message:
              'They cannot sign in until you reactivate them. Their account and history are kept, and the seat stays reserved.',
          confirmLabel: 'Suspend');
      if (!yes) return;
    }
    try {
      final r = asMap(await ctx.api
          .postJson('/api/org/admin/members/${m['id']}', {'action': action}));
      if (!mounted) return;
      if (action == 'reset_access') {
        await showSecretDialog(context,
            title: 'Reset code for $name',
            message:
                'Valid for 48 hours and works once. $name enters their username, this code and a new password under Login as Clinical → Caregiver → "Forgot password".',
            code: (r['code'] ?? '').toString());
      } else {
        toast(
            context,
            switch (action) {
              'suspend' => '$name suspended',
              'activate' => '$name reactivated',
              _ => '$name removed',
            });
      }
      _key.currentState?.reload();
      ctx.refresh();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _invite(List<Map<String, dynamic>> seats) async {
    final free = seats.where((s) => s['status'] == 'available').toList();
    if (free.isEmpty) {
      final pending = seats.any((s) => s['status'] == 'pending');
      toast(
          context,
          pending
              ? 'Every free seat already has an invitation. See Invitations & Access Codes.'
              : 'All seats are in use. Add seats in Seat Management.');
      return;
    }
    if (await issueCodeFlow(context, ctx, free.first)) {
      _key.currentState?.reload();
      ctx.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      key: _key,
      load: () => _loadSeats(ctx),
      builder: (context, d) {
        final seats = asMaps(d['seats']);
        final members = [
          for (final s in seats)
            if (s['member'] is Map)
              {...asMap(s['member']), 'seat_no': s['seat_no']}
        ];
        final shown = members.where((m) {
          if (_filter == 'active' && m['status'] != 'active') return false;
          if (_filter == 'suspended' && m['status'] != 'suspended')
            return false;
          final q = _query.toLowerCase();
          return q.isEmpty ||
              (m['full_name'] ?? '').toString().toLowerCase().contains(q) ||
              (m['username'] ?? '').toString().toLowerCase().contains(q);
        }).toList();
        final pending = seats.where((s) => s['status'] == 'pending').length;
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          PageHeader(
            title: 'Caregivers',
            subtitle:
                '${members.length} of ${seats.length} seats in use · $pending pending invitations',
            actions: [
              FilledButton.icon(
                key: const Key('clinic_invite_btn'),
                style:
                    FilledButton.styleFrom(backgroundColor: AdminColors.brand),
                onPressed: () => _invite(seats),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Invite caregiver'),
              ),
            ],
          ),
          Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  height: 40,
                  child: TextField(
                    key: const Key('clinic_caregiver_search'),
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search name or username',
                      prefixIcon: const Icon(Icons.search, size: 19),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AdminColors.line)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AdminColors.line)),
                    ),
                  ),
                ),
                FilterMenu<String>(
                  label: 'Access',
                  value: _filter,
                  defaultValue: 'all',
                  options: const {
                    'all': 'All',
                    'active': 'Active',
                    'suspended': 'Suspended'
                  },
                  onChanged: (v) => setState(() => _filter = v),
                ),
              ]),
          const SizedBox(height: 14),
          Panel(
            padding: EdgeInsets.zero,
            child: shown.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: EmptyState(
                      members.isEmpty
                          ? 'No caregivers have joined yet. Share an invitation code from Invitations & Access Codes.'
                          : 'No caregivers match your filters.',
                      icon: Icons.groups_outlined,
                    ),
                  )
                : Column(children: [
                    for (var i = 0; i < shown.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _CaregiverRow(
                          member: shown[i], onAction: (a) => _act(shown[i], a)),
                    ],
                  ]),
          ),
        ]);
      },
    );
  }
}

class _CaregiverRow extends StatelessWidget {
  const _CaregiverRow({required this.member, required this.onAction});
  final Map<String, dynamic> member;
  final void Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final name = (member['full_name'] ?? '').toString();
    final suspended = member['status'] == 'suspended';
    final initials = name.trim().isEmpty
        ? '?'
        : name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((p) => p[0])
            .join()
            .toUpperCase();
    final menu = PopupMenuButton<String>(
      key: Key('clinic_member_menu_${member['id']}'),
      tooltip: 'Manage caregiver',
      onSelected: onAction,
      itemBuilder: (_) => [
        if (suspended)
          const PopupMenuItem(
              value: 'activate', child: Text('Reactivate access'))
        else
          const PopupMenuItem(value: 'suspend', child: Text('Suspend access')),
        const PopupMenuItem(
            value: 'reset_access',
            child: Text('Reset password / recover access')),
        const PopupMenuItem(
            value: 'remove', child: Text('Remove from organization')),
      ],
    );
    final pills = Wrap(spacing: 6, runSpacing: 6, children: [
      Pill(suspended ? 'Suspended' : 'Active',
          color: suspended ? AdminColors.bad : AdminColors.good, dot: true),
      const Pill('Activated', color: AdminColors.brand, icon: Icons.check),
      Pill('Seat ${member['seat_no']} · Assigned', color: AdminColors.free),
      if (member['reset_pending'] == true)
        const Pill('Reset pending', color: AdminColors.warn),
    ]);
    return LayoutBuilder(builder: (context, c) {
      final who = Row(children: [
        CircleAvatar(
          radius: 19,
          backgroundColor: AdminColors.brand.withValues(alpha: 0.12),
          child: Text(initials,
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AdminColors.brand,
                  fontSize: 13)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('@${member['username']}',
                style:
                    const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
          ]),
        ),
      ]);
      final dates =
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Joined ${fmtDate(asIntOrNull(member['joined_at']))}',
            style: const TextStyle(fontSize: 12.5)),
        Text('Last active ${ago(asIntOrNull(member['last_active_at']))}',
            style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
      ]);
      if (c.maxWidth < 760) {
        return Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: who), menu]),
            const SizedBox(height: 10),
            pills,
            const SizedBox(height: 8),
            dates,
          ]),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(flex: 3, child: who),
          Expanded(flex: 4, child: pills),
          Expanded(flex: 2, child: dates),
          menu,
        ]),
      );
    });
  }
}

// -------------------------------------------------------------- invitations

class ClinicInvitationsView extends StatefulWidget {
  const ClinicInvitationsView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicInvitationsView> createState() => _ClinicInvitationsViewState();
}

class _ClinicInvitationsViewState extends State<ClinicInvitationsView> {
  final _key = GlobalKey<AsyncPanelState<Map<String, dynamic>>>();
  String _filter = 'all';
  ClinicCtx get ctx => widget.ctx;

  void _reload() {
    _key.currentState?.reload();
    ctx.refresh();
  }

  Future<void> _revoke(Map<String, dynamic> seat) async {
    final yes = await confirmDialog(context,
        title: 'Revoke the code for seat ${seat['seat_no']}?',
        message:
            'The code stops working immediately. You can create a new one for this seat afterwards.',
        confirmLabel: 'Revoke code',
        destructive: true);
    if (!yes) return;
    try {
      await ctx.api.postJson('/api/org/admin/seats/${seat['id']}/revoke');
      if (mounted) toast(context, 'Invitation revoked');
      _reload();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      key: _key,
      load: () => _loadSeats(ctx),
      builder: (context, d) {
        final seats = asMaps(d['seats']);
        final pending = seats.where((s) => s['status'] == 'pending').toList();
        final used = seats.where((s) => s['status'] == 'active').length;
        final free = seats.where((s) => s['status'] == 'available').length;
        final shown = seats.where((s) {
          return switch (_filter) {
            'unused' => s['status'] == 'pending',
            'used' => s['status'] == 'active',
            'free' => s['status'] == 'available',
            _ => true,
          };
        }).toList();
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          PageHeader(
            title: 'Invitations & Access Codes',
            subtitle:
                'Each seat has one single-use code. A caregiver enters it once to join; they sign in with their own password afterwards.',
            actions: [
              OutlinedButton.icon(
                key: const Key('clinic_copy_all'),
                onPressed: pending.isEmpty
                    ? null
                    : () => copyToClipboard(
                        context,
                        pending
                            .map((s) =>
                                'Seat ${s['seat_no']}${(s['label'] ?? '').toString().isEmpty ? '' : ' (${s['label']})'}: ${s['code']}')
                            .join('\n'),
                        what: '${pending.length} codes copied'),
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: const Text('Copy all unused codes'),
              ),
            ],
          ),
          CardGrid(minWidth: 180, height: 100, children: [
            StatCard(
                label: 'Unused codes',
                value: '${pending.length}',
                color: AdminColors.warn,
                icon: Icons.vpn_key_outlined),
            StatCard(
                label: 'Activated',
                value: '$used',
                color: AdminColors.good,
                icon: Icons.verified_outlined),
            StatCard(
                label: 'Seats without a code',
                value: '$free',
                color: AdminColors.free,
                icon: Icons.event_seat_outlined),
          ]),
          const SizedBox(height: 14),
          SegmentTabs(
            items: [
              SegmentItem('all', 'All', count: seats.length),
              SegmentItem('unused', 'Unused', count: pending.length),
              SegmentItem('used', 'Activated', count: used),
              SegmentItem('free', 'No code', count: free),
            ],
            selected: _filter,
            onSelected: (v) => setState(() => _filter = v),
          ),
          const SizedBox(height: 14),
          if (!ctx.hasAccess && ctx.status != 'pending_payment')
            const AttentionBanner(
                message:
                    'Your subscription is not active, so new codes cannot be created.',
                actionLabel: '',
                onAction: _noop,
                color: AdminColors.bad,
                icon: Icons.lock_outline),
          Panel(
            padding: EdgeInsets.zero,
            child: shown.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: EmptyState(
                      seats.isEmpty
                          ? 'Your codes are generated automatically once your first payment is confirmed.'
                          : 'Nothing to show for this filter.',
                      icon: Icons.vpn_key_outlined,
                    ),
                  )
                : Column(children: [
                    for (var i = 0; i < shown.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _InviteRow(
                        seat: shown[i],
                        onCopy: () => copyToClipboard(
                            context, (shown[i]['code'] ?? '').toString(),
                            what: 'Code copied'),
                        onRevoke: () => _revoke(shown[i]),
                        onIssue: () async {
                          if (await issueCodeFlow(context, ctx, shown[i]))
                            _reload();
                        },
                      ),
                    ],
                  ]),
          ),
        ]);
      },
    );
  }
}

class _InviteRow extends StatelessWidget {
  const _InviteRow(
      {required this.seat,
      required this.onCopy,
      required this.onRevoke,
      required this.onIssue});
  final Map<String, dynamic> seat;
  final VoidCallback onCopy;
  final VoidCallback onRevoke;
  final VoidCallback onIssue;

  @override
  Widget build(BuildContext context) {
    final status = (seat['status'] ?? '').toString();
    final member = seat['member'] is Map ? asMap(seat['member']) : null;
    final label = (seat['label'] ?? '').toString();
    final (text, color) = switch (status) {
      'pending' => ('Unused', AdminColors.warn),
      'active' => ('Activated', AdminColors.good),
      _ => ('No code', AdminColors.free),
    };
    final main =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Seat ${seat['seat_no']}${label.isEmpty ? '' : ' · $label'}',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 3),
      if (status == 'pending')
        SelectableText((seat['code'] ?? '').toString(),
            key: Key('clinic_code_${seat['seat_no']}'),
            style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 15,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w600))
      else if (status == 'active' && member != null)
        Text(
            'Used by ${member['full_name']} (@${member['username']}) · ${fmtDate(asIntOrNull(seat['activated_at']))}',
            style: const TextStyle(color: AdminColors.muted, fontSize: 13))
      else
        const Text('This seat is free. Create a code to invite someone.',
            style: TextStyle(color: AdminColors.muted, fontSize: 13)),
    ]);
    final actions = Wrap(spacing: 4, children: [
      if (status == 'pending') ...[
        IconButton(
            key: Key('clinic_copy_${seat['seat_no']}'),
            tooltip: 'Copy code',
            onPressed: onCopy,
            icon: const Icon(Icons.copy, size: 19)),
        IconButton(
            key: Key('clinic_revoke_${seat['seat_no']}'),
            tooltip: 'Revoke code',
            onPressed: onRevoke,
            icon: const Icon(Icons.block, size: 19, color: AdminColors.bad)),
      ],
      if (status == 'available')
        FilledButton.tonal(
            key: Key('clinic_issue_${seat['seat_no']}'),
            onPressed: onIssue,
            child: const Text('Create code')),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Expanded(child: main),
        const SizedBox(width: 8),
        Pill(text, color: color, dot: true),
        const SizedBox(width: 6),
        actions,
      ]),
    );
  }
}

// -------------------------------------------------------------------- seats

class ClinicSeatsView extends StatefulWidget {
  const ClinicSeatsView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicSeatsView> createState() => _ClinicSeatsViewState();
}

class _ClinicSeatsViewState extends State<ClinicSeatsView> {
  final _key = GlobalKey<AsyncPanelState<Map<String, dynamic>>>();
  final _target = TextEditingController();
  bool _busy = false;
  String? _error;
  ClinicCtx get ctx => widget.ctx;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _apply(int current, int price) async {
    final n = int.tryParse(_target.text.trim());
    if (n == null || n < 1 || n > 500) {
      setState(() => _error = 'Enter a seat count between 1 and 500.');
      return;
    }
    if (n == current) {
      setState(() => _error = 'That is already your seat count.');
      return;
    }
    final up = n > current;
    final yes = await confirmDialog(context,
        title: up ? 'Add ${n - current} seats?' : 'Reduce to $n seats?',
        message: up
            ? 'You will pay ${fmtBirr((n - current) * price)} for the added seats. New seats and their codes are created after the payment is confirmed. From the next renewal you pay ${fmtBirr(n * price)} per month.'
            : 'Free seats and unused invitations are removed. Caregivers are never removed by this. From the next renewal you pay ${fmtBirr(n * price)} per month.',
        confirmLabel: up ? 'Continue to payment' : 'Reduce seats');
    if (!yes) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ctx.api.postJson('/api/org/admin/billing/seats', {'seats': n});
      if (!mounted) return;
      toast(
          context,
          up
              ? 'Payment created. Submit your receipt in Subscription & Billing.'
              : 'Seats reduced');
      _target.clear();
      await ctx.refresh();
      if (up) ctx.go('billing');
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = ctx.org;
    final price = asInt(org['price_per_seat_birr']);
    return AsyncPanel<Map<String, dynamic>>(
      key: _key,
      load: () => _loadSeats(ctx),
      builder: (context, d) {
        final seats = asMaps(d['seats']);
        final occupied = seats.where((s) => s['status'] == 'active').length;
        final purchased = ctx.seats;
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          const PageHeader(
            title: 'Seat Management',
            subtitle:
                'One seat allows one active caregiver account. You do not use a seat yourself.',
          ),
          CardGrid(minWidth: 180, height: 100, children: [
            StatCard(
                label: 'Purchased',
                value: '$purchased',
                icon: Icons.event_seat_outlined),
            StatCard(
                label: 'In use',
                value: '$occupied',
                color: AdminColors.good,
                icon: Icons.groups_outlined),
            StatCard(
                label: 'Available',
                value: '${(purchased - occupied).clamp(0, purchased)}',
                color: AdminColors.pro,
                icon: Icons.chair_alt_outlined),
          ]),
          const SizedBox(height: 14),
          Panel(
            title: 'Your seats',
            subtitle:
                'Removing a caregiver frees their seat. Suspending keeps it reserved.',
            child: seats.isEmpty
                ? const EmptyState(
                    'Seats appear once your payment is confirmed.',
                    icon: Icons.event_seat_outlined)
                : Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final s in seats)
                      _SeatChip(
                          seat: s,
                          onFree: () async {
                            if (await issueCodeFlow(context, ctx, s)) {
                              _key.currentState?.reload();
                              ctx.refresh();
                            }
                          }),
                  ]),
          ),
          const SizedBox(height: 14),
          Panel(
            title: 'Change capacity',
            subtitle: 'Current price: ${fmtBirr(price)} per seat per month',
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_error != null)
                ClinicNotice(_error!,
                    noticeKey: const Key('clinic_seats_error')),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: ClinicField(
                    controller: _target,
                    label: 'New total number of seats',
                    icon: Icons.event_seat_outlined,
                    type: TextInputType.number,
                    maxLength: 3,
                    helper:
                        'Now $purchased · cannot go below the $occupied in use',
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 170,
                  child: ClinicButton(
                    key: const Key('clinic_seats_apply'),
                    label: 'Update seats',
                    busy: _busy,
                    onPressed: () => _apply(purchased, price),
                  ),
                ),
              ]),
              const Text(
                'Adding seats is paid first, then the new seats and invitation codes appear. Reducing takes effect immediately and lowers your next renewal.',
                style: TextStyle(color: AdminColors.muted, fontSize: 13),
              ),
            ]),
          ),
        ]);
      },
    );
  }
}

class _SeatChip extends StatelessWidget {
  const _SeatChip({required this.seat, required this.onFree});
  final Map<String, dynamic> seat;
  final VoidCallback onFree;

  @override
  Widget build(BuildContext context) {
    final status = (seat['status'] ?? '').toString();
    final member = seat['member'] is Map ? asMap(seat['member']) : null;
    final (color, text) = switch (status) {
      'active' => (
          member?['status'] == 'suspended' ? AdminColors.bad : AdminColors.good,
          (member?['full_name'] ?? 'Assigned').toString()
        ),
      'pending' => (AdminColors.warn, 'Invited'),
      _ => (AdminColors.free, 'Free'),
    };
    return InkWell(
      onTap: status == 'available' ? onFree : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 132,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Seat ${seat['seat_no']}',
              style: TextStyle(fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 4),
          Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13)),
          if (status == 'available')
            const Text('Tap to invite',
                style: TextStyle(fontSize: 11, color: AdminColors.muted)),
        ]),
      ),
    );
  }
}
