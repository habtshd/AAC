import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'clinic_common.dart';
import 'clinic_portal_billing.dart';
import 'clinic_portal_people.dart';
import 'clinic_portal_views.dart';
import 'feedback_view.dart';
import 'portal_shell.dart';

/// Clinical Admin Portal.
///
/// Only a client: every request goes to `/api/org/admin/*`, where the server
/// takes the organization from the signed-in account and refuses anyone who is
/// not that organization's active Clinical Administrator.
class ClinicPortalScreen extends StatefulWidget {
  const ClinicPortalScreen({super.key, required this.api});

  final AccountApi api;

  @override
  State<ClinicPortalScreen> createState() => _ClinicPortalScreenState();
}

const _sections = [
  PortalSection('overview', 'Overview', Icons.space_dashboard_outlined),
  PortalSection('caregivers', 'Caregivers', Icons.groups_outlined),
  PortalSection('codes', 'Invitations & Access Codes', Icons.vpn_key_outlined),
  PortalSection('seats', 'Seat Management', Icons.event_seat_outlined),
  PortalSection('billing', 'Subscription & Billing', Icons.credit_card_outlined),
  PortalSection('activity', 'Activity & Logs', Icons.history),
  PortalSection('settings', 'Organization Settings', Icons.apartment_outlined),
  PortalSection('feedback', 'Send Feedback', Icons.feedback_outlined),
  PortalSection('profile', 'Admin Profile', Icons.person_outline),
];

class _ClinicPortalScreenState extends State<ClinicPortalScreen> {
  String _section = 'overview';
  Map<String, dynamic>? _org;
  AccountInfo? _account;
  String? _error;
  bool _loading = true;
  int _epoch = 0; // bumped on every refresh so open sections reload

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = asMap(await widget.api.orgMe());
      final acct = asMap(res['account']);
      if (!mounted) return;
      setState(() {
        _org = asMap(res['organization']);
        _account = AccountInfo.fromJson(acct);
        _error = null;
        _loading = false;
        _epoch++;
      });
    } on AccountApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _go(String id) {
    setState(() => _section = id);
  }

  void _signOut() {
    widget.api.signOut();
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  ClinicCtx get _ctx => ClinicCtx(
        api: widget.api,
        org: _org ?? const {},
        refresh: _load,
        go: _go,
        account: _account,
        signOut: _signOut,
      );

  Widget _content() {
    final ctx = _ctx;
    final key = ValueKey('$_section-$_epoch');
    return switch (_section) {
      'overview' => ClinicOverviewView(key: key, ctx: ctx),
      'caregivers' => ClinicCaregiversView(key: key, ctx: ctx),
      'codes' => ClinicCodesView(key: key, ctx: ctx),
      'seats' => ClinicSeatsView(key: key, ctx: ctx),
      'billing' => ClinicBillingView(key: key, ctx: ctx),
      'activity' => ClinicActivityView(key: key, ctx: ctx),
      'settings' => ClinicSettingsView(key: key, ctx: ctx),
      'feedback' => FeedbackView(key: key, api: widget.api),
      _ => ClinicProfileView(key: key, ctx: ctx),
    };
  }

  @override
  Widget build(BuildContext context) {
    return PortalShell(
      keyPrefix: 'clinic',
      sections: _sections,
      current: _section,
      onSelect: _go,
      content: _org == null ? const SizedBox.shrink() : _content(),
      brandTitle: _ctx.name.isEmpty ? 'Clinical portal' : _ctx.name,
      brandSubtitle: 'Clinical Administrator',
      brandIcon: Icons.local_hospital_rounded,
      footerLabel: 'Sign out',
      footerIcon: Icons.logout,
      onFooter: _signOut,
      loading: _loading,
      error: _org == null && !_loading ? (_error ?? 'Could not load your organization.') : null,
      onRetry: _load,
      appBarActions: [
        if (_org != null) OrgStatusPill(_ctx.status),
        IconButton(
          key: const Key('clinic_refresh'),
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: _load,
        ),
      ],
    );
  }
}
