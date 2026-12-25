import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'billing_plan.dart';
import 'clinic_common.dart';

/// Owner side of payments. Nothing is charged by the app: people pay outside
/// (Telebirr / bank) and send the receipt reference. The owner checks it
/// against the real receipt and confirms or rejects here.
class AdminPaymentsView extends StatefulWidget {
  const AdminPaymentsView({super.key, required this.api});
  final AccountApi api;

  @override
  State<AdminPaymentsView> createState() => _AdminPaymentsViewState();
}

class _AdminPaymentsViewState extends State<AdminPaymentsView> {
  int _reload = 0;

  Future<Map<String, dynamic>> _load() async {
    final people = asMap(await widget.api.getJson('/api/admin/billing/payments'));
    final orgs = asMap(await widget.api.getJson('/api/admin/orgs'));
    return {'people': people, 'orgs': orgs};
  }

  Future<void> _decide(String path, String action, String who) async {
    String note = '';
    if (action == 'reject') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Reject payment from $who?'),
          content: TextField(
              key: const Key('admin_pay_reject_note'),
              controller: c,
              decoration: const InputDecoration(labelText: 'Reason (shown to them)')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reject')),
          ],
        ),
      );
      note = c.text.trim();
      if (ok != true) return;
    } else {
      final yes = await confirmDialog(context,
          title: 'Confirm payment from $who?',
          message: 'Only confirm after you checked the receipt in your Telebirr / bank records. '
              'Confirming starts or extends their subscription.',
          confirmLabel: 'Confirm payment');
      if (!yes) return;
    }
    try {
      await widget.api.postJson(path, {'action': action, if (note.isNotEmpty) 'note': note});
      if (!mounted) return;
      toast(context, action == 'confirm' ? 'Payment confirmed' : 'Payment rejected');
      setState(() => _reload++);
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _showPicture(String kind, int paymentId) async {
    try {
      final res = await widget.api.getJson('/api/admin/billing/receipts/$kind/$paymentId');
      final bytes = base64Decode((res['image'] as String).split(',').last);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Receipt picture'),
          content: InteractiveViewer(maxScale: 5, child: Image.memory(bytes, fit: BoxFit.contain)),
          actions: [
            FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          ],
        ),
      );
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Widget _row({
    required String id,
    required String title,
    required String subtitle,
    required String amount,
    required String status,
    VoidCallback? onConfirm,
    VoidCallback? onReject,
    VoidCallback? onPicture,
  }) {
    return Padding(
      key: Key(id),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
          Text(amount, style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 2),
        Text(subtitle, style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Pill(paymentStatusLabel(status), color: paymentStatusColor(status), dot: true),
          if (onPicture != null)
            OutlinedButton.icon(
                key: Key('${id}_picture'),
                onPressed: onPicture,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Picture')),
          if (onConfirm != null)
            FilledButton.icon(
                key: Key('${id}_confirm'),
                onPressed: onConfirm,
                icon: const Icon(Icons.check),
                label: const Text('Confirm')),
          if (onReject != null)
            OutlinedButton(
                key: Key('${id}_reject'),
                onPressed: onReject,
                child: const Text('Reject')),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncPanel<Map<String, dynamic>>(
      reloadKey: _reload,
      load: _load,
      builder: (context, data) {
        final people = asMaps(asMap(data['people'])['payments']);
        final orgs = asMaps(asMap(data['orgs'])['organizations'])
            .where((o) => o['open_payment'] is Map)
            .toList();
        final waiting = people.where((p) => p['status'] == 'submitted').length +
            orgs.where((o) => asMap(o['open_payment'])['status'] == 'submitted').length;
        return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          PageHeader(
            title: 'Payments',
            subtitle: waiting == 0
                ? 'No receipts are waiting for review.'
                : '$waiting receipt${waiting == 1 ? '' : 's'} waiting for your review.',
          ),
          const SectionLabel('Clinical organizations'),
          Panel(
            child: orgs.isEmpty
                ? const EmptyState('No open clinic payments.', icon: Icons.business_outlined)
                : Column(children: [
                    for (final o in orgs)
                      Builder(builder: (context) {
                        final p = asMap(o['open_payment']);
                        final submitted = p['status'] == 'submitted';
                        final path = '/api/admin/orgs/${o['id']}/payments/${p['id']}';
                        return _row(
                          id: 'admin_org_pay_${p['id']}',
                          title: (o['name'] ?? '').toString(),
                          subtitle: [
                            paymentKindLabel((p['kind'] ?? '').toString()),
                            cycleLabel((p['cycle'] ?? 'monthly').toString()),
                            '${asInt(p['seats'])} seats',
                            if ((p['method'] ?? '').toString().isNotEmpty) '${p['method']}',
                            if ((p['reference'] ?? '').toString().isNotEmpty) 'Ref ${p['reference']}',
                          ].join(' · '),
                          amount: fmtBirr(asInt(p['amount_birr'])),
                          status: (p['status'] ?? '').toString(),
                          onPicture: submitted ? () => _showPicture('org', asInt(p['id'])) : null,
                          onConfirm: submitted
                              ? () => _decide(path, 'confirm', (o['name'] ?? '').toString())
                              : null,
                          onReject: submitted
                              ? () => _decide(path, 'reject', (o['name'] ?? '').toString())
                              : null,
                        );
                      }),
                  ]),
          ),
          const SectionLabel('Independent caregivers'),
          Panel(
            child: people.isEmpty
                ? const EmptyState('No caregiver payments yet.', icon: Icons.person_outline)
                : Column(children: [
                    for (final p in people)
                      Builder(builder: (context) {
                        final submitted = p['status'] == 'submitted';
                        final path = '/api/admin/billing/payments/${p['id']}';
                        final who = (p['name'] ?? '').toString().isEmpty
                            ? (p['phone'] ?? 'caregiver').toString()
                            : (p['name']).toString();
                        return _row(
                          id: 'admin_user_pay_${p['id']}',
                          title: who,
                          subtitle: [
                            cycleLabel((p['cycle'] ?? 'monthly').toString()),
                            if ((p['phone'] ?? '').toString().isNotEmpty) '${p['phone']}',
                            if ((p['method'] ?? '').toString().isNotEmpty) '${p['method']}',
                            if ((p['reference'] ?? '').toString().isNotEmpty) 'Ref ${p['reference']}',
                          ].join(' · '),
                          amount: fmtBirr(asInt(p['amount_birr'])),
                          status: (p['status'] ?? '').toString(),
                          onPicture: (p['reference'] ?? '').toString().isNotEmpty
                              ? () => _showPicture('user', asInt(p['id']))
                              : null,
                          onConfirm: submitted ? () => _decide(path, 'confirm', who) : null,
                          onReject: submitted ? () => _decide(path, 'reject', who) : null,
                        );
                      }),
                  ]),
          ),
        ]);
      },
    );
  }
}

/// Prices, yearly discount and payment methods. The server stores them; no
/// price is hard-coded in the app.
class AdminPricingView extends StatefulWidget {
  const AdminPricingView({super.key, required this.api});
  final AccountApi api;

  @override
  State<AdminPricingView> createState() => _AdminPricingViewState();
}

class _AdminPricingViewState extends State<AdminPricingView> {
  final _personal = TextEditingController();
  final _seat = TextEditingController();
  final _months = TextEditingController();
  final _info = TextEditingController();
  final Map<String, TextEditingController> _instr = {};
  final Map<String, bool> _enabled = {};
  List<Map<String, dynamic>> _methods = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_personal, _seat, _months, _info, ..._instr.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = asMap(await widget.api.getJson('/api/admin/clinic-settings'));
      if (!mounted) return;
      setState(() {
        _personal.text = '${asInt(s['personal_price_birr'])}';
        _seat.text = '${asInt(s['seat_price_birr'])}';
        _months.text = '${asInt(s['yearly_months_charged'], 10)}';
        _info.text = (s['payment_instructions'] ?? '').toString();
        _methods = asMaps(s['methods']);
        for (final m in _methods) {
          final id = (m['id'] ?? '').toString();
          _instr[id] = TextEditingController(text: (m['instructions'] ?? '').toString());
          _enabled[id] = m['enabled'] != false;
        }
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.postJson('/api/admin/clinic-settings', {
        'personal_price_birr': int.tryParse(_personal.text.trim()),
        'seat_price_birr': int.tryParse(_seat.text.trim()),
        'yearly_months_charged': int.tryParse(_months.text.trim()),
        'payment_instructions': _info.text.trim(),
        'payment_methods': [
          for (final m in _methods)
            {
              'id': m['id'],
              'label': m['label'],
              'enabled': _enabled[m['id']] ?? true,
              'instructions': _instr[m['id']]?.text.trim() ?? '',
            },
        ],
      });
      if (mounted) toast(context, 'Pricing saved');
      await _load();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final months = int.tryParse(_months.text.trim()) ?? 10;
    final personal = int.tryParse(_personal.text.trim()) ?? 0;
    return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
      const PageHeader(
        title: 'Pricing & payment methods',
        subtitle: 'Standard price is 1,200 Birr a month. Yearly charges fewer months.',
      ),
      if (_error != null) ClinicNotice(_error!, noticeKey: const Key('admin_pricing_error')),
      Panel(
        title: 'Prices (Birr)',
        child: Column(children: [
          ClinicField(
              key: const Key('admin_price_personal'),
              controller: _personal,
              label: 'Independent caregiver, per month',
              icon: Icons.person_outline,
              type: TextInputType.number),
          ClinicField(
              key: const Key('admin_price_seat'),
              controller: _seat,
              label: 'Clinic, per caregiver seat per month',
              icon: Icons.business_outlined,
              type: TextInputType.number),
          ClinicField(
              key: const Key('admin_yearly_months'),
              controller: _months,
              label: 'Months charged for a full year (1-12)',
              icon: Icons.calendar_month_outlined,
              type: TextInputType.number,
              helper: personal > 0 && months >= 1 && months <= 12
                  ? 'Yearly = ${fmtBirr(personal * months)} for a caregiver '
                      '(${12 - months} months free).'
                  : null),
        ]),
      ),
      const SizedBox(height: 14),
      Panel(
        title: 'Payment methods',
        subtitle: 'People pay outside the app and send the receipt reference. '
            'Add the account number or phone for each method you accept.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final m in _methods) ...[
            Row(children: [
              Expanded(
                  child: Text((m['label'] ?? '').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              Switch(
                key: Key('admin_method_${m['id']}'),
                value: _enabled[m['id']] ?? true,
                onChanged: (v) => setState(() => _enabled['${m['id']}'] = v),
              ),
            ]),
            ClinicField(
                controller: _instr['${m['id']}']!,
                label: 'How to pay with ${m['label']}',
                icon: Icons.account_balance_wallet_outlined,
                maxLength: 400),
          ],
          ClinicField(
              controller: _info,
              label: 'General note shown to everyone',
              icon: Icons.info_outline,
              maxLength: 600),
        ]),
      ),
      const SizedBox(height: 14),
      ClinicButton(
          key: const Key('admin_pricing_save'),
          label: 'Save pricing',
          icon: Icons.save_outlined,
          busy: _busy,
          onPressed: _save),
    ]);
  }
}
