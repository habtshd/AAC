import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';

/// Owner Admin Portal: clinical organizations.
///
/// This is where clinic payments are verified (the app has no payment gateway,
/// so the owner checks the receipt against their Telebirr/bank statement) and
/// where the price per caregiver seat is set. The server only accepts these
/// calls from an active app admin.
class AdminClinicsView extends StatefulWidget {
  const AdminClinicsView({super.key, required this.api});
  final AccountApi api;

  @override
  State<AdminClinicsView> createState() => _AdminClinicsViewState();
}

class _AdminClinicsViewState extends State<AdminClinicsView> {
  final _listKey = GlobalKey<AsyncPanelState<Map<String, dynamic>>>();
  final _price = TextEditingController();
  final _instructions = TextEditingController();
  bool _settingsLoaded = false;
  bool _busy = false;
  String? _settingsMsg;
  bool _settingsErr = false;

  AccountApi get api => widget.api;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _price.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final s = asMap(await api.getJson('/api/admin/clinic-settings'));
      if (!mounted) return;
      setState(() {
        _price.text = s['seat_price_birr'] == null ? '' : '${asInt(s['seat_price_birr'])}';
        _instructions.text = (s['payment_instructions'] ?? '').toString();
        _settingsLoaded = true;
      });
    } on AccountApiException catch (e) {
      if (mounted) {
        setState(() {
          _settingsMsg = e.message;
          _settingsErr = true;
          _settingsLoaded = true;
        });
      }
    }
  }

  Future<void> _saveSettings() async {
    final price = int.tryParse(_price.text.trim());
    if (price == null || price < 1) {
      setState(() {
        _settingsMsg = 'Enter the price per seat as a whole number of birr.';
        _settingsErr = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _settingsMsg = null;
    });
    try {
      await api.postJson('/api/admin/clinic-settings', {
        'seat_price_birr': price,
        'payment_instructions': _instructions.text,
      });
      if (mounted) {
        setState(() {
          _settingsMsg = 'Saved. New registrations and renewals use this price.';
          _settingsErr = false;
        });
      }
    } on AccountApiException catch (e) {
      if (mounted) {
        setState(() {
          _settingsMsg = e.message;
          _settingsErr = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(Map<String, dynamic> org, Map<String, dynamic> pay, String action) async {
    final name = org['name'];
    String note = '';
    if (action == 'reject') {
      final c = TextEditingController();
      final reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Reject the payment from $name?'),
          content: TextField(
            controller: c,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Reason (shown to the clinic)', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AdminColors.bad),
                onPressed: () => Navigator.pop(ctx, c.text.trim()),
                child: const Text('Reject')),
          ],
        ),
      );
      c.dispose();
      if (reason == null) return;
      note = reason;
    } else {
      final yes = await confirmDialog(context,
          title: 'Confirm ${fmtBirr(asInt(pay['amount_birr']))} from $name?',
          message: 'Receipt reference "${pay['reference']}". Only confirm after you have seen this money arrive. '
              'Confirming switches on ${pay['seats']} caregiver seats and their access codes.',
          confirmLabel: 'Payment received');
      if (!yes) return;
    }
    try {
      await api.postJson('/api/admin/orgs/${org['id']}/payments/${pay['id']}', {'action': action, 'note': note});
      if (mounted) toast(context, action == 'confirm' ? 'Payment confirmed' : 'Payment rejected');
      _listKey.currentState?.reload();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> org, String action) async {
    final yes = await confirmDialog(context,
        title: action == 'suspend' ? 'Suspend ${org['name']}?' : 'Reinstate ${org['name']}?',
        message: action == 'suspend'
            ? 'All caregivers of this organization lose access until you reinstate it. Nothing is deleted.'
            : 'The organization returns to its normal billing state.',
        confirmLabel: action == 'suspend' ? 'Suspend' : 'Reinstate',
        destructive: action == 'suspend');
    if (!yes) return;
    try {
      await api.postJson('/api/admin/orgs/${org['id']}/status', {'action': action});
      _listKey.currentState?.reload();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      const PageHeader(
        title: 'Clinics',
        subtitle: 'Verify clinic payments, set the seat price and manage clinical organizations.',
      ),
      Panel(
        title: 'Seat price & payment details',
        subtitle: 'Shown to clinics when they register and renew.',
        child: !_settingsLoaded
            ? const SizedBox(height: 60, child: Center(child: CircularProgressIndicator()))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (_settingsMsg != null)
                  ClinicNotice(_settingsMsg!, isError: _settingsErr, noticeKey: const Key('clinic_settings_msg')),
                SizedBox(
                  width: 320,
                  child: ClinicField(
                    controller: _price,
                    label: 'Price per caregiver seat per month (ETB)',
                    icon: Icons.payments_outlined,
                    type: TextInputType.number,
                    maxLength: 7,
                  ),
                ),
                ClinicField(
                  controller: _instructions,
                  label: 'How clinics should pay (account number, Telebirr, name…)',
                  icon: Icons.account_balance_outlined,
                  maxLength: 600,
                ),
                FilledButton(
                  key: const Key('admin_clinic_settings_save'),
                  style: FilledButton.styleFrom(backgroundColor: AdminColors.brand),
                  onPressed: _busy ? null : _saveSettings,
                  child: const Text('Save'),
                ),
              ]),
      ),
      const SizedBox(height: 16),
      AsyncPanel<Map<String, dynamic>>(
        key: _listKey,
        load: () async => asMap(await api.getJson('/api/admin/orgs')),
        builder: (context, d) {
          final orgs = asMaps(d['organizations']);
          final waiting = asInt(d['awaiting_review']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (waiting > 0)
              AttentionBanner(
                bannerKey: const Key('admin_clinic_waiting'),
                message: '$waiting payment${waiting == 1 ? '' : 's'} waiting for your verification.',
                actionLabel: 'Refresh',
                onAction: () => _listKey.currentState?.reload(),
              ),
            Panel(
              title: 'Organizations (${orgs.length})',
              padding: EdgeInsets.zero,
              child: orgs.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: EmptyState('No clinical organizations have registered yet.', icon: Icons.local_hospital_outlined))
                  : Column(children: [
                      for (var i = 0; i < orgs.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _OrgRow(
                          org: orgs[i],
                          onConfirm: (p) => _decide(orgs[i], p, 'confirm'),
                          onReject: (p) => _decide(orgs[i], p, 'reject'),
                          onStatus: (a) => _setStatus(orgs[i], a),
                        ),
                      ],
                    ]),
            ),
          ]);
        },
      ),
    ]);
  }
}

class _OrgRow extends StatelessWidget {
  const _OrgRow({required this.org, required this.onConfirm, required this.onReject, required this.onStatus});
  final Map<String, dynamic> org;
  final void Function(Map<String, dynamic> payment) onConfirm;
  final void Function(Map<String, dynamic> payment) onReject;
  final void Function(String action) onStatus;

  @override
  Widget build(BuildContext context) {
    final status = (org['status'] ?? '').toString();
    final pay = org['open_payment'] is Map ? asMap(org['open_payment']) : null;
    final submitted = pay != null && pay['status'] == 'submitted';
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const CircleAvatar(
            radius: 19,
            backgroundColor: Color(0xFFEFF6F5),
            child: Icon(Icons.local_hospital_outlined, size: 19, color: AdminColors.brand),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((org['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                  '${org['admin_name'] ?? ''} (@${org['admin_username'] ?? ''}) · ${org['email']} · ${org['phone']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
            ]),
          ),
          OrgStatusPill(status),
          PopupMenuButton<String>(
            key: Key('admin_org_menu_${org['id']}'),
            onSelected: onStatus,
            itemBuilder: (_) => [
              if (status == 'suspended')
                const PopupMenuItem(value: 'reinstate', child: Text('Reinstate organization'))
              else
                const PopupMenuItem(value: 'suspend', child: Text('Suspend organization')),
            ],
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 18, runSpacing: 4, children: [
          Text('${asInt(org['seats'])} seats · ${asInt(org['seats_occupied'])} in use · ${asInt(org['seats_pending'])} invited',
              style: const TextStyle(fontSize: 13)),
          Text('${fmtBirr(asInt(org['monthly_amount_birr']))} / month', style: const TextStyle(fontSize: 13)),
          Text('Next billing ${fmtDate(asIntOrNull(org['next_billing_at']))}',
              style: const TextStyle(fontSize: 13, color: AdminColors.muted)),
        ]),
        if (pay != null) ...[
          const SizedBox(height: 10),
          Container(
            key: Key('admin_org_payment_${org['id']}'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (submitted ? AdminColors.warn : AdminColors.free).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(
                  '${paymentKindLabel((pay['kind'] ?? '').toString())}: ${fmtBirr(asInt(pay['amount_birr']))}'
                  '${submitted ? ' · Ref ${pay['reference']}' : ' · not paid yet'}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (submitted) ...[
                FilledButton(
                  key: Key('admin_org_confirm_${org['id']}'),
                  style: FilledButton.styleFrom(backgroundColor: AdminColors.good),
                  onPressed: () => onConfirm(pay),
                  child: const Text('Confirm payment'),
                ),
                OutlinedButton(
                  key: Key('admin_org_reject_${org['id']}'),
                  onPressed: () => onReject(pay),
                  child: const Text('Reject'),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}
