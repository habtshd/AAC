import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'billing_plan.dart';
import 'clinic_common.dart';
import 'clinic_payment.dart';
import 'clinic_portal_screen.dart';

/// "Register as Clinical Organization": organization + administrator details,
/// seat count, monthly price and payment.
///
/// Nothing here grants access. The server computes the price from its own
/// settings, creates the organization as "awaiting payment", and only an app
/// owner's confirmation of the payment turns seats and codes on.
class ClinicRegistrationScreen extends StatefulWidget {
  const ClinicRegistrationScreen({super.key, required this.api});

  final AccountApi api;

  @override
  State<ClinicRegistrationScreen> createState() => _ClinicRegistrationScreenState();
}

class _ClinicRegistrationScreenState extends State<ClinicRegistrationScreen> {
  static const _presets = [5, 10, 15, 20];

  final _orgName = TextEditingController();
  final _orgEmail = TextEditingController();
  final _orgPhone = TextEditingController();
  final _orgAddress = TextEditingController();
  final _adminName = TextEditingController();
  final _adminUser = TextEditingController();
  final _adminPass = TextEditingController();
  final _custom = TextEditingController();

  int _step = 0;
  int _seats = 5;
  bool _customSeats = false;
  bool _busy = false;
  bool _loadingPlans = true;
  String? _error;

  int? _price; // from the server
  int _minSeats = 1;
  int _maxSeats = 500;
  int _billingDays = 30;
  String _instructions = '';
  PlanPrices? _prices;
  String _cycle = 'monthly';
  List<Map<String, dynamic>> _methods = const [];

  Map<String, dynamic>? _payment;
  Map<String, dynamic>? _created;

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  @override
  void dispose() {
    for (final c in [
      _orgName, _orgEmail, _orgPhone, _orgAddress, _adminName, //
      _adminUser, _adminPass, _custom,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPlans() async {
    setState(() {
      _loadingPlans = true;
      _error = null;
    });
    try {
      final p = asMap(await widget.api.orgPlans());
      if (!mounted) return;
      setState(() {
        _price = p['seat_price_birr'] is num ? asInt(p['seat_price_birr']) : null;
        _minSeats = asInt(p['min_seats'], 1);
        _maxSeats = asInt(p['max_seats'], 500);
        _billingDays = asInt(p['billing_days'], 30);
        _instructions = (p['payment_instructions'] ?? '').toString();
        _prices = p['clinic_seat'] is Map ? PlanPrices.fromMap(asMap(p['clinic_seat'])) : null;
        _methods = asMaps(p['methods']);
        _loadingPlans = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loadingPlans = false;
      });
    }
  }

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final _userRe = RegExp(r'^[A-Za-z0-9._-]{3,30}$');

  String? _validateDetails() {
    if (_orgName.text.trim().length < 2) return 'Enter the organization name.';
    if (!_emailRe.hasMatch(_orgEmail.text.trim())) return 'Enter a valid email.';
    if (_orgPhone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 7) {
      return 'Enter a valid contact phone number.';
    }
    if (_orgAddress.text.trim().length < 3) return 'Enter the organization address.';
    if (_adminName.text.trim().length < 2) return "Enter the administrator's full name.";
    if (!_userRe.hasMatch(_adminUser.text.trim())) {
      return 'Username: 3-30 letters, numbers, dots, dashes or underscores.';
    }
    if (_adminPass.text.length < 8) return 'Password must be at least 8 characters.';
    return null;
  }

  String? _validateSeats() {
    if (_seats < _minSeats || _seats > _maxSeats) {
      return 'Choose between $_minSeats and $_maxSeats caregiver seats.';
    }
    return null;
  }

  void _next() {
    final err = switch (_step) {
      0 => _validateDetails(),
      1 => _validateSeats(),
      _ => null,
    };
    setState(() {
      _error = err;
      if (err == null) _step++;
    });
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = asMap(await widget.api.registerOrg(
        organization: {
          'name': _orgName.text.trim(),
          'email': _orgEmail.text.trim(),
          'phone': _orgPhone.text.trim(),
          'address': _orgAddress.text.trim(),
        },
        admin: {
          'full_name': _adminName.text.trim(),
          'username': _adminUser.text.trim(),
          'email': _orgEmail.text.trim(),
          'password': _adminPass.text,
        },
        seats: _seats,
        billingCycle: _cycle,
      ));
      if (!mounted) return;
      setState(() {
        _created = asMap(res['organization']);
        _payment = asMap(res['payment']);
        final ins = (res['payment_instructions'] ?? '').toString();
        if (ins.isNotEmpty) _instructions = ins;
        _step = 3;
      });
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshPayment() async {
    try {
      final res = asMap(await widget.api.orgMe());
      if (!mounted) return;
      setState(() {
        _created = asMap(res['organization']);
        final p = res['payment'];
        _payment = p is Map ? asMap(p) : null;
      });
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _openPortal() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => ClinicPortalScreen(api: widget.api)),
    );
  }

  // ----------------------------------------------------------------- build --

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1D4ED8)),
      scaffoldBackgroundColor: const Color(0xFFF3F6FB),
    );
    return Theme(
      data: theme,
      child: Scaffold(
        key: const Key('clinic_register_screen'),
        backgroundColor: const Color(0xFFF3F6FB),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Register clinic',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _Stepper(step: _step),
                  const SizedBox(height: 18),
                  if (_error != null)
                    ClinicNotice(_error!,
                        noticeKey: const Key('clinic_register_error')),
                  if (_loadingPlans)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    switch (_step) {
                      0 => _details(),
                      1 => _seatsStep(),
                      2 => _review(),
                      _ => _paymentStep(),
                    },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String title, String subtitle, List<Widget> children) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: Color(0xFF0F172A),
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      );

  Widget _details() => _card(
        'Your clinic',
        'You will manage caregivers, seats and billing.',
        [
          ClinicField(
              controller: _orgName,
              label: 'Clinic name',
              icon: Icons.local_hospital_outlined,
              maxLength: 80),
          ClinicField(
              controller: _orgPhone,
              label: 'Phone number',
              icon: Icons.phone_outlined,
              type: TextInputType.phone),
          ClinicField(
              controller: _orgAddress,
              label: 'Address',
              icon: Icons.location_on_outlined,
              maxLength: 200),
          const _Group('Your sign-in'),
          ClinicField(
              controller: _adminName,
              label: 'Your full name',
              icon: Icons.badge_outlined,
              maxLength: 60),
          ClinicField(
              controller: _orgEmail,
              label: 'Email',
              icon: Icons.mail_outline,
              type: TextInputType.emailAddress),
          ClinicField(
              controller: _adminUser,
              label: 'Username',
              icon: Icons.alternate_email,
              maxLength: 30),
          ClinicField(
              controller: _adminPass,
              label: 'Password (8+ characters)',
              icon: Icons.lock_outline,
              obscure: true),
          const SizedBox(height: 4),
          ClinicButton(label: 'Continue', icon: Icons.arrow_forward, onPressed: _next),
        ],
      );

  void _pickSeats(int n) => setState(() {
        _seats = n;
        _customSeats = false;
        _error = null;
      });

  Widget _seatsStep() {
    return _card(
      'How many caregivers do you want to manage?',
      'This is the maximum number of active caregiver accounts. You can change it later.',
      [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final n in _presets)
              ChoiceChip(
                key: Key('clinic_seats_$n'),
                label: Text('$n seats'),
                selected: !_customSeats && _seats == n,
                onSelected: (_) => _pickSeats(n),
                labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ChoiceChip(
              key: const Key('clinic_seats_custom'),
              label: const Text('Custom'),
              selected: _customSeats,
              onSelected: (_) => setState(() {
                _customSeats = true;
                _custom.text = '$_seats';
              }),
              labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        if (_customSeats) ...[
          const SizedBox(height: 16),
          TextField(
            key: const Key('clinic_seats_custom_field'),
            controller: _custom,
            keyboardType: TextInputType.number,
            maxLength: 3,
            onChanged: (v) => setState(() => _seats = int.tryParse(v) ?? 0),
            decoration: InputDecoration(
              labelText: 'Number of caregiver seats ($_minSeats-$_maxSeats)',
              counterText: '',
              filled: true,
              fillColor: const Color(0xFFF1F4F8),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (_price == null)
          const ClinicNotice(
              'Clinic pricing has not been published yet, so registration is not open. Please contact the app owner.')
        else ...[
          if (_prices != null) ...[
            BillingCyclePicker(
              prices: _prices!,
              value: _cycle,
              units: _seats > 0 ? _seats : 1,
              unitName: 'seat',
              onChanged: (c) => setState(() => _cycle = c),
            ),
            const SizedBox(height: 14),
          ],
          _PriceStrip(seats: _seats, price: _unitPrice, cycle: _cycle),
        ],
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
              child: ClinicButton(
                  label: 'Back', outlined: true, onPressed: () => setState(() => _step = 0))),
          const SizedBox(width: 12),
          Expanded(
              child: ClinicButton(
                  label: 'Continue',
                  icon: Icons.arrow_forward,
                  onPressed: _price == null ? null : _next)),
        ]),
      ],
    );
  }

  int get _unitPrice => _prices?.amount(_cycle) ?? (_price ?? 0);

  Widget _review() {
    final price = _unitPrice;
    final total = _seats * price;
    final yearly = _cycle == 'yearly';
    final days = yearly ? 365 : _billingDays;
    final next = DateTime.now().add(Duration(days: days));
    Widget row(String k, String v, {Key? key, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            Expanded(child: Text(k, style: const TextStyle(color: AdminColors.muted))),
            Flexible(
              child: Text(v,
                  key: key,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                      fontSize: bold ? 18 : 14.5)),
            ),
          ]),
        );
    return _card(
      yearly ? 'Yearly subscription' : 'Monthly subscription',
      yearly
          ? 'Total = caregiver seats × yearly price per seat. You pay once a year.'
          : 'Total = caregiver seats × price per seat. You pay once a month.',
      [
        row('Organization', _orgName.text.trim()),
        const Divider(height: 1),
        row('Caregiver seats', '$_seats', key: const Key('clinic_review_seats')),
        const Divider(height: 1),
        row(yearly ? 'Yearly price per seat' : 'Price per caregiver seat', fmtBirr(price), key: const Key('clinic_review_price')),
        const Divider(height: 1),
        row(yearly ? 'Total yearly subscription' : 'Total monthly subscription', fmtBirr(total),
            key: const Key('clinic_review_total'), bold: true),
        const Divider(height: 1),
        row('Billing cycle', cycleLabel(_cycle)),
        const Divider(height: 1),
        row('Next billing date',
            'About ${fmtDate(next.millisecondsSinceEpoch)} ($days days after your payment is confirmed)'),
        const Divider(height: 1),
        row('Subscription status', 'Awaiting payment'),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AdminColors.brand.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(children: [
            Icon(Icons.info_outline, size: 19, color: AdminColors.brand),
            SizedBox(width: 10),
            Expanded(
                child: Text(
                    'Your account is created now. Seats and caregiver access codes switch on after your payment is verified.',
                    style: TextStyle(fontSize: 13))),
          ]),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
              child: ClinicButton(
                  label: 'Back',
                  outlined: true,
                  onPressed: _busy ? null : () => setState(() => _step = 1))),
          const SizedBox(width: 12),
          Expanded(
              flex: 2,
              child: ClinicButton(
                  key: const Key('clinic_create_btn'),
                  label: 'Create account & pay',
                  icon: Icons.lock_open_outlined,
                  busy: _busy,
                  onPressed: _create)),
        ]),
      ],
    );
  }

  Widget _paymentStep() {
    final status = (_created?['status'] ?? 'pending_payment').toString();
    final active = status == 'active';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AdminColors.good.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: AdminColors.good),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_created?['name'] ?? 'Your organization'} is registered',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text('Administrator account: ${_adminUser.text.trim()}',
                    style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
              ]),
            ),
            OrgStatusPill(status),
          ]),
        ),
        const SizedBox(height: 14),
        if (_payment != null && !active)
          ClinicPaymentCard(
            api: widget.api,
            payment: _payment!,
            instructions: _instructions,
            methods: _methods,
            onChanged: _refreshPayment,
          ),
        const SizedBox(height: 16),
        ClinicButton(
          key: const Key('clinic_open_portal_btn'),
          label: active ? 'Open the Clinical Portal' : 'Go to the Clinical Portal',
          icon: Icons.dashboard_outlined,
          outlined: !active,
          onPressed: _openPortal,
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: AdminColors.muted)),
      );
}

class _PriceStrip extends StatelessWidget {
  const _PriceStrip({required this.seats, required this.price, required this.cycle});
  final int seats;
  final int price;
  final String cycle;

  @override
  Widget build(BuildContext context) {
    final valid = seats > 0;
    return Container(
      key: const Key('clinic_price_strip'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.brand.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminColors.brand.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(valid ? '$seats seats × ${fmtBirr(price)}' : 'Enter a seat count',
                style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
            const SizedBox(height: 2),
            Text(valid ? '${fmtBirr(seats * price)} / ${cycle == 'yearly' ? 'year' : 'month'}' : '—',
                key: const Key('clinic_price_total'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ]),
        ),
        const Icon(Icons.calendar_month_outlined, color: AdminColors.brand),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.step});
  final int step;

  static const _labels = ['Details', 'Seats', 'Review', 'Payment'];

  @override
  Widget build(BuildContext context) {
    final safeStep = step.clamp(0, _labels.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _labels[safeStep],
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              'Step ${safeStep + 1} of ${_labels.length}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < _labels.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= safeStep
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
