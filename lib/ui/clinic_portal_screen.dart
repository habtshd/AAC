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
  PortalSection('team', 'Team & Seats', Icons.groups_outlined),
  PortalSection('billing', 'Billing', Icons.credit_card_outlined),
  PortalSection('settings', 'Settings', Icons.tune_outlined),
];

class _ClinicPortalScreenState extends State<ClinicPortalScreen> {
  String _section = 'overview';
  int _teamTab = 0;
  int _settingsTab = 0;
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
    setState(() {
      switch (id) {
        case 'caregivers':
          _section = 'team';
          _teamTab = 0;
          break;
        case 'codes':
          _section = 'team';
          _teamTab = 1;
          break;
        case 'seats':
          _section = 'team';
          _teamTab = 2;
          break;
        case 'team':
          _section = 'team';
          break;
        case 'settings':
          _section = 'settings';
          _settingsTab = 0;
          break;
        case 'profile':
          _section = 'settings';
          _settingsTab = 1;
          break;
        case 'activity':
          _section = 'settings';
          _settingsTab = 2;
          break;
        case 'feedback':
          _section = 'settings';
          _settingsTab = 3;
          break;
        default:
          _section = id;
      }
    });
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
    final key = ValueKey('$_section-$_teamTab-$_settingsTab-$_epoch');
    return switch (_section) {
      'overview' => ClinicOverviewView(key: key, ctx: ctx),
      'team' => _ClinicTabbedSection(
          key: key,
          initialIndex: _teamTab,
          tabs: const ['Caregivers', 'Access Codes', 'Seats'],
          views: [
            ClinicCaregiversView(ctx: ctx),
            ClinicCodesView(ctx: ctx),
            ClinicSeatsView(ctx: ctx),
          ],
        ),
      'billing' => ClinicBillingView(key: key, ctx: ctx),
      _ => _ClinicTabbedSection(
          key: key,
          initialIndex: _settingsTab,
          tabs: const ['Organization', 'Profile', 'Activity', 'Feedback'],
          views: [
            ClinicSettingsView(ctx: ctx),
            ClinicProfileView(ctx: ctx),
            ClinicActivityView(ctx: ctx),
            FeedbackView(api: widget.api),
          ],
        ),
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

class _ClinicTabbedSection extends StatelessWidget {
  const _ClinicTabbedSection({
    super.key,
    required this.initialIndex,
    required this.tabs,
    required this.views,
  });

  final int initialIndex;
  final List<String> tabs;
  final List<Widget> views;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialIndex.clamp(0, tabs.length - 1),
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final t in tabs) Tab(text: t)],
            ),
          ),
          Expanded(
            child: TabBarView(children: views),
          ),
        ],
      ),
    );
  }
}
