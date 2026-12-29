import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';

/// Shared bits of the Clinical Organization screens (registration, sign-in and
/// the Clinical Admin portal). Money is always Ethiopian Birr (ETB) and every
/// number shown comes from the server.

/// What every section of the Clinical Portal needs: the API, the organization
/// summary the server last returned, and hooks to refresh or navigate.
class ClinicCtx {
  const ClinicCtx({
    required this.api,
    required this.org,
    required this.refresh,
    required this.go,
    required this.account,
    required this.signOut,
  });

  final AccountApi api;
  final Map<String, dynamic> org;
  final Future<void> Function() refresh;
  final void Function(String section) go;
  final AccountInfo? account;
  final VoidCallback signOut;

  String get status => (org['status'] ?? '').toString();
  bool get hasAccess => org['has_access'] == true;
  int get seats => asInt(org['seats']);
  String get name => (org['name'] ?? '').toString();
}

String fmtBirr(num n) {
  final digits = n.round().toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
  return '$digits ETB';
}

String orgStatusLabel(String status) => switch (status) {
      'pending_payment' => 'Awaiting payment',
      'active' => 'Active',
      'past_due' => 'Payment overdue',
      'expired' => 'Expired',
      'cancelled' => 'Cancelled',
      'suspended' => 'Suspended',
      _ => status,
    };

Color orgStatusColor(String status) => switch (status) {
      'active' => AdminColors.good,
      'pending_payment' || 'past_due' => AdminColors.warn,
      'cancelled' => AdminColors.free,
      _ => AdminColors.bad,
    };

class OrgStatusPill extends StatelessWidget {
  const OrgStatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) =>
      Pill(orgStatusLabel(status), color: orgStatusColor(status), dot: true);
}

String paymentKindLabel(String kind) => switch (kind) {
      'initial' => 'First subscription payment',
      'renewal' => 'Monthly renewal',
      'seat_increase' => 'Added seats',
      _ => kind,
    };

String paymentStatusLabel(String status) => switch (status) {
      'awaiting_payment' => 'Awaiting payment',
      'submitted' => 'Waiting for verification',
      'confirmed' => 'Confirmed',
      'rejected' => 'Rejected',
      _ => status,
    };

Color paymentStatusColor(String status) => switch (status) {
      'confirmed' => AdminColors.good,
      'rejected' => AdminColors.bad,
      _ => AdminColors.warn,
    };

/// Copies [text] and tells the user. Used for invitation and reset codes.
Future<void> copyToClipboard(BuildContext context, String text,
    {String what = 'Copied'}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, what);
}

/// Shows a one-time secret (new invitation code, reset code) with a copy button.
Future<void> showSecretDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String code,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: AdminColors.brand.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AdminColors.brand.withValues(alpha: 0.25)),
            ),
            child: SelectableText(code,
                key: const Key('clinic_secret_code'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    fontFamily: 'monospace')),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () => copyToClipboard(ctx, code, what: 'Code copied'),
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
      ],
    ),
  );
}

/// Rounded text field used by the clinical forms.
class ClinicField extends StatefulWidget {
  const ClinicField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.type,
    this.maxLength,
    this.helper,
    this.onSubmitted,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final TextInputType? type;
  final int? maxLength;
  final String? helper;
  final VoidCallback? onSubmitted;
  final Iterable<String>? autofillHints;

  @override
  State<ClinicField> createState() => _ClinicFieldState();
}

class _ClinicFieldState extends State<ClinicField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final onSubmitted = widget.onSubmitted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: widget.controller,
        obscureText: widget.obscure && !_show,
        keyboardType: widget.type,
        maxLength: widget.maxLength,
        autofillHints: widget.autofillHints,
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          prefixIcon: Icon(widget.icon, size: 21),
          suffixIcon: widget.obscure
              ? IconButton(
                  tooltip: _show ? 'Hide password' : 'Show password',
                  icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 21),
                  onPressed: () => setState(() => _show = !_show),
                )
              : null,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          counterText: '',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF1D4ED8), width: 1.8),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }
}

/// Wide primary button with a busy spinner.
class ClinicButton extends StatelessWidget {
  const ClinicButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2.5, color: outlined ? AdminColors.brand : Colors.white),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const text = TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700);
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: outlined
          ? OutlinedButton(
              onPressed: busy ? null : onPressed,
              style: OutlinedButton.styleFrom(
                shape: shape,
                textStyle: text,
                foregroundColor: AdminColors.brand,
                side: const BorderSide(color: AdminColors.brand),
              ),
              child: child,
            )
          : FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                shape: shape,
                textStyle: text,
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
              ),
              child: child,
            ),
    );
  }
}

/// Inline error / info banner for forms.
class ClinicNotice extends StatelessWidget {
  const ClinicNotice(this.message,
      {super.key, this.isError = true, this.noticeKey});
  final String message;
  final bool isError;
  final Key? noticeKey;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AdminColors.bad : AdminColors.good;
    return Container(
      key: noticeKey,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Icon(isError ? Icons.error_outline : Icons.check_circle_outline,
            color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
            child: Text(message,
                style: TextStyle(color: color, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
