import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';
import 'clinic_portal_billing.dart';

/// Caregivers, Invitations & Access Codes and Seat Management pages.
///
/// All three read the same `/api/org/admin/seats` list. The server decides
/// which seats exist, who holds them and which codes can still be shown; this
/// file only displays them and sends the admin's actions back.

Future<Map<String, dynamic>> _loadSeats(ClinicCtx ctx) async =>
    asMap(await ctx.api.getJson('/api/org/admin/seats'));

String _seatStatusLabel(Map<String, dynamic> s) {
  final m = s['member'] is Map ? asMap(s['member']) : null;
  if (m != null) return m['status'] == 'suspended' ? 'Suspended' : 'Assigned';
  return switch (s['status']) {
    'pending' => 'Reserved',
    _ => 'Available',
  };
}

Color _seatColor(Map<String, dynamic> s) {
  final m = s['member'] is Map ? asMap(s['member']) : null;
  if (m != null) return m['status'] == 'suspended' ? AdminColors.bad : AdminColors.good;
  return s['status'] == 'pending' ? AdminColors.warn : AdminColors.free;
}

// -------------------------------------------------------------- caregivers --

class ClinicCaregiversView extends StatefulWidget {
  const ClinicCaregiversView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicCaregiversView> createState() => _ClinicCaregiversViewState();
}

class _ClinicCaregiversViewState extends State<ClinicCaregiversView> {
  final _search = TextEditingController();
  String _filter = 'all';
  int _reload = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _act(Map<String, dynamic> member, String action) async {
    final name = (member['full_name'] ?? '').toString();
    if (action == 'remove') {
      final yes = await confirmDialog(context,
          title: 'Remove $name?',
          message:
              'They lose access and their seat becomes available. Their history is kept. You will need to issue a new code for that seat.',
          confirmLabel: 'Remove caregiver',
          destructive: true);
      if (!yes) return;
    } else if (action == 'suspend') {
      final yes = await confirmDialog(context,
          title: 'Suspend $name?',
          message: 'They cannot sign in while suspended. Their account and history are kept and the seat stays reserved.',
          confirmLabel: 'Suspend');
      if (!yes) return;
    } else if (action == 'reset_access') {
      final yes = await confirmDialog(context,
          title: 'Reset access for $name?',
          message: 'You will get a one-time code to give them. They use it to choose a new password. It expires in 48 hours.',
          confirmLabel: 'Create reset code');
      if (!yes) return;
    }
    try {
      final res = asMap(await widget.ctx.api
          .postJson('/api/org/admin/members/${asInt(member['id'])}', {'action': action}));
      if (!mounted) return;
      if (action == 'reset_access') {
        await showSecretDialog(context,
            title: 'Reset code for $name',
            message:
                'Give this code to the caregiver. It works once and expires in 48 hours. They open Clinical → Caregiver → "Forgot password".',
            code: (res['code'] ?? '').toString());
      } else {
        toast(context, switch (action) {
          'suspend' => '$name suspended',
          'activate' => '$name reactivated',
          _ => '$name removed',
        });
      }
      setState(() => _reload++);
      await widget.ctx.refresh();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  bool _matches(Map<String, dynamic> s) {
    final m = s['member'] is Map ? asMap(s['member']) : null;
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay =
          '${m?['full_name'] ?? ''} ${m?['username'] ?? ''} ${s['label'] ?? ''}'.toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return switch (_filter) {
      'active' => m != null && m['status'] == 'active',
      'suspended' => m != null && m['status'] == 'suspended',
      'pending' => m == null && s['status'] == 'pending',
      'available' => m == null && s['status'] != 'pending',
      _ => true,
    };
  }

  Widget _chip(String id, String label) => ChoiceChip(
        key: Key('clinic_filter_$id'),
        label: Text(label),
        selected: _filter == id,
        onSelected: (_) => setState(() => _filter = id),
      );

  Widget _menu(Map<String, dynamic> m) => PopupMenuButton<String>(
        key: Key('clinic_member_menu_${asInt(m['id'])}'),
        tooltip: 'Manage caregiver',
        onSelected: (a) => _act(m, a),
        itemBuilder: (_) => [
          if (m['status'] == 'active')
            const PopupMenuItem(value: 'suspend', child: Text('Suspend access')),
          if (m['status'] == 'suspended')
            const PopupMenuItem(value: 'activate', child: Text('Reactivate access')),
          if (m['status'] == 'active')
            const PopupMenuItem(value: 'reset_access', child: Text('Reset password access')),
          const PopupMenuItem(value: 'remove', child: Text('Remove & release seat')),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      reloadKey: _reload,
      load: () => _loadSeats(widget.ctx),
      builder: (context, data) {
        final all = asMaps(data['seats']);
        final rows = all.where(_matches).toList();
        final joined = all.where((s) => s['member'] is Map).length;
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(
              title: 'Caregivers',
              subtitle: '$joined of ${all.length} seats are held by a caregiver.',
              actions: [
                FilledButton.icon(
                  key: const Key('clinic_invite_button'),
                  onPressed: () => widget.ctx.go('codes'),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('Invite caregiver'),
                ),
              ],
            ),
            Panel(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  key: const Key('clinic_caregiver_search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search name or username',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  _chip('all', 'All'),
                  _chip('active', 'Active'),
                  _chip('suspended', 'Suspended'),
                  _chip('pending', 'Pending invitation'),
                  _chip('available', 'Available'),
                ]),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  const EmptyState('No caregivers match.', icon: Icons.groups_outlined)
                else
                  LayoutBuilder(builder: (context, c) {
                    if (c.maxWidth < 1100) {
                      return Column(children: [for (final s in rows) _card(s)]);
                    }
                    return _table(rows, c.maxWidth);
                  }),
              ]),
            ),
          ],
        );
      },
    );
  }

  Widget _table(List<Map<String, dynamic>> rows, double width) {
    const head = TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AdminColors.muted);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: width),
        child: DataTable(
          columnSpacing: 16,
          horizontalMargin: 8,
          key: const Key('clinic_caregiver_table'),
          headingRowHeight: 40,
          dataRowMinHeight: 52,
          dataRowMaxHeight: 60,
          columns: const [
            DataColumn(label: Text('', style: head)),
            DataColumn(label: Text('Name', style: head)),
            DataColumn(label: Text('Username', style: head)),
            DataColumn(label: Text('Access', style: head)),
            DataColumn(label: Text('Invitation', style: head)),
            DataColumn(label: Text('Joined', style: head)),
            DataColumn(label: Text('Last active', style: head)),
            DataColumn(label: Text('Seat', style: head)),
          ],
          rows: [
            for (final s in rows)
              () {
                final m = s['member'] is Map ? asMap(s['member']) : null;
                final pending = m == null && s['status'] == 'pending';
                return DataRow(cells: [
                  DataCell(m == null ? const SizedBox(width: 40) : _menu(m)),
                  DataCell(Text(
                      m?['full_name']?.toString() ??
                          ((s['label'] ?? '').toString().isEmpty
                              ? 'Seat ${asInt(s['seat_no'])}'
                              : s['label'].toString()),
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(m?['username']?.toString() ?? '—')),
                  DataCell(m == null
                      ? const Text('—')
                      : Pill(m['status'] == 'suspended' ? 'Suspended' : 'Active',
                          color: m['status'] == 'suspended' ? AdminColors.bad : AdminColors.good,
                          dot: true)),
                  DataCell(m != null
                      ? const Pill('Activated', color: AdminColors.good)
                      : pending
                          ? const Pill('Pending', color: AdminColors.warn)
                          : const Text('—')),
                  DataCell(Text(m == null ? '—' : fmtDate(asIntOrNull(m['joined_at'])))),
                  DataCell(Text(m == null ? '—' : ago(asIntOrNull(m['last_active_at'])))),
                  DataCell(Pill(_seatStatusLabel(s), color: _seatColor(s))),
                ]);
              }(),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> s) {
    final m = s['member'] is Map ? asMap(s['member']) : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AdminColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m?['full_name']?.toString() ?? 'Seat ${asInt(s['seat_no'])}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            if (m != null)
              Text('@${m['username']} · joined ${fmtDate(asIntOrNull(m['joined_at']))}',
                  style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
            if (m != null)
              Text('Last active ${ago(asIntOrNull(m['last_active_at']))}',
                  style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
            const SizedBox(height: 6),
            Pill(_seatStatusLabel(s), color: _seatColor(s)),
          ]),
        ),
        if (m != null) _menu(m),
      ]),
    );
  }
}

// ------------------------------------------------------------------- codes --

class ClinicCodesView extends StatefulWidget {
  const ClinicCodesView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  State<ClinicCodesView> createState() => _ClinicCodesViewState();
}

class _ClinicCodesViewState extends State<ClinicCodesView> {
  int _reload = 0;

  Future<void> _revoke(Map<String, dynamic> s) async {
    final yes = await confirmDialog(context,
        title: 'Revoke this invitation?',
        message:
            'Code ${s['code']} stops working immediately. The seat becomes available and you can issue a new code for it.',
        confirmLabel: 'Revoke code',
        destructive: true);
    if (!yes) return;
    try {
      await widget.ctx.api.postJson('/api/org/admin/seats/${asInt(s['id'])}/revoke');
      if (!mounted) return;
      toast(context, 'Invitation revoked');
      setState(() => _reload++);
      await widget.ctx.refresh();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _issue(Map<String, dynamic> s) async {
    final label = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New code for seat ${asInt(s['seat_no'])}'),
        content: TextField(
          key: const Key('clinic_issue_label'),
          controller: label,
          decoration: const InputDecoration(
              labelText: 'Who is it for? (optional)', hintText: 'e.g. Night shift nurse'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create code')),
        ],
      ),
    );
    final text = label.text.trim();
    label.dispose();
    if (go != true || !mounted) return;
    try {
      final res = asMap(await widget.ctx.api
          .postJson('/api/org/admin/seats/${asInt(s['id'])}/issue', {'label': text}));
      if (!mounted) return;
      setState(() => _reload++);
      await widget.ctx.refresh();
      if (!mounted) return;
      await showSecretDialog(context,
          title: 'Code for seat ${asInt(res['seat_no'])}',
          message: 'Give this code to one caregiver. It works once.',
          code: (res['code'] ?? '').toString());
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      reloadKey: _reload,
      load: () => _loadSeats(widget.ctx),
      builder: (context, data) {
        final seats = asMaps(data['seats']);
        final unused = [
          for (final s in seats)
            if (s['status'] == 'pending' && s['code'] != null) s
        ];
        final used = seats.where((s) => s['status'] == 'active').length;
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(
              title: 'Invitations & access codes',
              subtitle:
                  '${unused.length} unused · $used activated · ${seats.length} seats. Each code works for one caregiver, once.',
              actions: [
                OutlinedButton.icon(
                  key: const Key('clinic_copy_all'),
                  onPressed: unused.isEmpty
                      ? null
                      : () => copyToClipboard(
                            context,
                            [
                              for (final s in unused)
                                '${s['label'] != '' && s['label'] != null ? '${s['label']}: ' : ''}${s['code']}'
                            ].join('\n'),
                            what: '${unused.length} codes copied',
                          ),
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const Text('Copy all unused'),
                ),
              ],
            ),
            ClinicNotice(
              widget.ctx.hasAccess
                  ? 'Share a code only with the caregiver it is for. Caregivers choose Login as Clinical → Caregiver, then enter their name, a username and the code.'
                  : 'Your subscription is not active, so caregivers cannot activate codes right now.',
              isError: !widget.ctx.hasAccess,
              noticeKey: const Key('clinic_codes_notice'),
            ),
            if (seats.isEmpty)
              const Panel(
                child: EmptyState(
                    'Access codes are created automatically once your first payment is confirmed.',
                    icon: Icons.vpn_key_outlined),
              )
            else
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(children: [
                  for (final s in seats) _codeRow(s),
                ]),
              ),
          ],
        );
      },
    );
  }

  Widget _codeRow(Map<String, dynamic> s) {
    final m = s['member'] is Map ? asMap(s['member']) : null;
    final code = s['code']?.toString();
    final label = (s['label'] ?? '').toString();
    final seatNo = asInt(s['seat_no']).toString().padLeft(3, '0');
    return ListTile(
      key: Key('clinic_code_row_${asInt(s['seat_no'])}'),
      leading: CircleAvatar(
        backgroundColor: _seatColor(s).withValues(alpha: 0.13),
        child: Text(seatNo,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _seatColor(s))),
      ),
      title: m != null
          ? Text('${m['full_name']} (@${m['username']})')
          : code != null
              ? SelectableText(code,
                  style: const TextStyle(
                      fontFamily: 'monospace', fontWeight: FontWeight.w700, letterSpacing: 1))
              : const Text('No active code'),
      subtitle: Text(m != null
          ? 'Activated ${fmtDate(asIntOrNull(s['activated_at']))} · code used and cleared'
          : code != null
              ? 'Unused${label.isEmpty ? '' : ' · $label'} · issued ${fmtDate(asIntOrNull(s['issued_at']))}'
              : 'Seat is open. Create a code to invite someone.'),
      trailing: Wrap(spacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (code != null) ...[
          IconButton(
            key: Key('clinic_copy_code_${asInt(s['seat_no'])}'),
            tooltip: 'Copy code',
            icon: const Icon(Icons.copy, size: 19),
            onPressed: () => copyToClipboard(context, code, what: 'Code copied'),
          ),
          IconButton(
            key: Key('clinic_revoke_${asInt(s['seat_no'])}'),
            tooltip: 'Revoke invitation',
            icon: const Icon(Icons.block, size: 19, color: AdminColors.bad),
            onPressed: () => _revoke(s),
          ),
        ] else if (m == null)
          FilledButton.tonal(
            key: Key('clinic_issue_${asInt(s['seat_no'])}'),
            onPressed: widget.ctx.hasAccess ? () => _issue(s) : null,
            child: const Text('New code'),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------- seats --

class ClinicSeatsView extends StatelessWidget {
  const ClinicSeatsView({super.key, required this.ctx});
  final ClinicCtx ctx;

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      load: () => _loadSeats(ctx),
      builder: (context, data) {
        final seats = asMaps(data['seats']);
        final org = asMap(data['organization']);
        final active = seats.where((s) => s['member'] is Map && asMap(s['member'])['status'] == 'active').length;
        final suspended = seats.where((s) => s['member'] is Map && asMap(s['member'])['status'] == 'suspended').length;
        final pending = seats.where((s) => s['status'] == 'pending').length;
        final open = seats.length - active - suspended - pending;
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            PageHeader(
              title: 'Seat management',
              subtitle:
                  'One seat allows one caregiver account. You, the administrator, do not use a seat.',
              actions: [
                FilledButton.icon(
                  key: const Key('clinic_change_seats'),
                  onPressed: () => showChangeSeatsDialog(context, ctx),
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Change seat capacity'),
                ),
              ],
            ),
            CardGrid(height: 120, children: [
              StatCard(
                  label: 'Purchased',
                  value: '${asInt(org['seats'])}',
                  icon: Icons.event_seat_outlined),
              StatCard(
                  label: 'In use',
                  value: '${active + suspended}',
                  icon: Icons.person_outline,
                  color: AdminColors.good,
                  hint: suspended > 0 ? '$suspended suspended' : null),
              StatCard(
                  label: 'Reserved by a code',
                  value: '$pending',
                  icon: Icons.vpn_key_outlined,
                  color: AdminColors.warn),
              StatCard(
                  label: 'Open',
                  value: '$open',
                  icon: Icons.add_circle_outline,
                  color: AdminColors.free),
            ]),
            const SectionLabel('All seats'),
            Panel(
              child: seats.isEmpty
                  ? const EmptyState(
                      'Seats are created when your first payment is confirmed.',
                      icon: Icons.event_seat_outlined)
                  : Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final s in seats) _SeatTile(seat: s),
                    ]),
            ),
            const SizedBox(height: 10),
            const Text(
              'Rules: removing a caregiver frees their seat. Suspending keeps the seat and the account. '
              'You cannot reduce capacity below the seats in use. Adding seats needs a payment.',
              style: TextStyle(color: AdminColors.muted, fontSize: 12.5),
            ),
          ],
        );
      },
    );
  }
}

class _SeatTile extends StatelessWidget {
  const _SeatTile({required this.seat});
  final Map<String, dynamic> seat;

  @override
  Widget build(BuildContext context) {
    final m = seat['member'] is Map ? asMap(seat['member']) : null;
    final color = _seatColor(seat);
    return Container(
      key: Key('clinic_seat_${asInt(seat['seat_no'])}'),
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Seat ${asInt(seat['seat_no']).toString().padLeft(3, '0')}',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(m?['full_name']?.toString() ?? _seatStatusLabel(seat),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        Text(m != null ? '@${m['username']}' : (seat['status'] == 'pending' ? 'Code not used yet' : 'No code'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
      ]),
    );
  }
}
