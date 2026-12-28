import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';

/// Pay-and-submit card for an open clinic payment (first payment, renewal or
/// added seats).
///
/// Payments are verified by the app owner, never by this app: the clinic pays
/// outside the app (Telebirr / bank), types the receipt reference here, and the
/// server keeps the organization on "awaiting payment" until the owner confirms.
class ClinicPaymentCard extends StatefulWidget {
  const ClinicPaymentCard({
    super.key,
    required this.api,
    required this.payment,
    required this.instructions,
    required this.onChanged,
    this.allowCancel = false,
    this.methods = const [],
    this.endpoint = '/api/org/admin/billing/payments',
    this.title,
    this.detail,
  });

  final AccountApi api;
  final Map<String, dynamic> payment;
  final String instructions;
  final VoidCallback onChanged;
  final bool allowCancel;

  /// Payment methods the server accepts ({id, label, instructions}).
  final List<Map<String, dynamic>> methods;

  /// Base path of the payments resource (clinic by default).
  final String endpoint;
  final String? title;
  final String? detail;

  @override
  State<ClinicPaymentCard> createState() => _ClinicPaymentCardState();
}

class _ClinicPaymentCardState extends State<ClinicPaymentCard> {
  final _ref = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _method;
  Uint8List? _photo;
  String? _photoType;

  /// The server refuses a data URL much longer than this many bytes make.
  static const _maxPhotoBytes = 1400000;

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final type = _imageType(bytes);
      if (!mounted) return;
      setState(() {
        if (type == null) {
          _error = 'The receipt must be a JPG, PNG or WEBP picture.';
        } else if (bytes.length > _maxPhotoBytes) {
          _error = 'The receipt picture is too large. Choose a smaller one.';
        } else {
          _photo = bytes;
          _photoType = type;
          _error = null;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'The picture could not be opened.');
    }
  }

  /// Read from the first bytes: a resized picture may not keep its file name.
  static String? _imageType(Uint8List b) {
    if (b.length < 12) return null;
    if (b[0] == 0xFF && b[1] == 0xD8) return 'jpeg';
    if (b[0] == 0x89 && b[1] == 0x50) return 'png';
    if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return 'webp';
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.methods.isNotEmpty) _method = (widget.methods.first['id'] ?? '').toString();
  }

  Map<String, dynamic>? get _selected {
    for (final m in widget.methods) {
      if ((m['id'] ?? '').toString() == _method) return m;
    }
    return null;
  }

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  int get _id => asInt(widget.payment['id']);

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      toast(context, done);
      widget.onChanged();
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() => _run(
        () => widget.api.postJson(
            '${widget.endpoint}/$_id/reference',
            {
              'reference': _ref.text.trim(),
              if (_method != null) 'method': _method,
              if (_photo != null)
                'receipt_image': 'data:image/$_photoType;base64,${base64Encode(_photo!)}',
            }),
        'Receipt reference sent for verification',
      );

  Future<void> _cancel() async {
    final yes = await confirmDialog(context,
        title: 'Cancel this payment?',
        message: 'You can start a new one at any time.',
        confirmLabel: 'Cancel payment');
    if (!yes) return;
    await _run(() => widget.api.postJson('${widget.endpoint}/$_id/cancel'),
        'Payment cancelled');
  }

  String _instructionsText() {
    final own = (_selected?['instructions'] ?? '').toString().trim();
    final general = widget.instructions.trim();
    final text = [own, general].where((t) => t.isNotEmpty).join('\n\n');
    return text.isEmpty
        ? 'Payment details have not been published yet. Contact the app owner for the account to pay into.'
        : text;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    final status = (p['status'] ?? '').toString();
    final amount = asInt(p['amount_birr']);
    final submitted = status == 'submitted';
    return Container(
      key: const Key('clinic_payment_card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminColors.warn.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.receipt_long_outlined, color: AdminColors.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Text(widget.title ?? paymentKindLabel((p['kind'] ?? '').toString()),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Pill(paymentStatusLabel(status), color: paymentStatusColor(status), dot: true),
          ]),
          const SizedBox(height: 14),
          Text(fmtBirr(amount),
              key: const Key('clinic_payment_amount'),
              style: const TextStyle(
                  fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          Text(
              widget.detail ??
                  '${asInt(p['seats'])} caregiver seats'
                      '${asInt(p['seats_delta']) > 0 && (p['kind'] == 'seat_increase') ? ' (+${asInt(p['seats_delta'])} added)' : ''}'
                      ' · ${fmtBirr(asInt(p['price_per_seat_birr']))} per seat'
                      ' · ${p['cycle'] == 'yearly' ? 'yearly' : 'monthly'}',
              style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
          const SizedBox(height: 16),
          if (submitted) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.warn.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                const Icon(Icons.hourglass_top, color: AdminColors.warn, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Receipt "${p['reference']}" was sent for verification. '
                    'Your seats and access codes are created as soon as the payment is confirmed.',
                    key: const Key('clinic_payment_waiting'),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            ClinicButton(
              label: 'Check payment status',
              icon: Icons.refresh,
              outlined: true,
              onPressed: widget.onChanged,
            ),
          ] else ...[
            const Text('How to pay',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            const SizedBox(height: 8),
            if (widget.methods.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in widget.methods)
                    ChoiceChip(
                      key: Key('pay_method_${m['id']}'),
                      label: Text((m['label'] ?? '').toString()),
                      selected: (m['id'] ?? '').toString() == _method,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _method = (m['id'] ?? '').toString()),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F4F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                _instructionsText(),
                key: const Key('clinic_payment_instructions'),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ClinicNotice(_error!, noticeKey: const Key('clinic_payment_error')),
            ClinicField(
              controller: _ref,
              label: 'Receipt / transaction reference (optional with picture)',
              icon: Icons.tag,
              maxLength: 64,
              helper: 'Type the reference from your receipt, or attach a receipt picture below.',
              onSubmitted: _busy ? null : _submit,
            ),
            if (_photo != null) ...[
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(_photo!, height: 160, fit: BoxFit.contain),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: _busy ? null : () => setState(() => _photo = null),
                  child: const Text('Remove picture'),
                ),
              ),
            ],
            ClinicButton(
              key: const Key('clinic_payment_photo'),
              label: _photo == null ? 'Attach receipt picture' : 'Change picture',
              icon: Icons.image_outlined,
              outlined: true,
              onPressed: _busy ? null : _pickPhoto,
            ),
            const SizedBox(height: 10),
            ClinicButton(
              label: 'Submit receipt',
              icon: Icons.send_outlined,
              busy: _busy,
              onPressed: _submit,
            ),
            if (widget.allowCancel)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : _cancel,
                  child: const Text('Cancel this payment'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
