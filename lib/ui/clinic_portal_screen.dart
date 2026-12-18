import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_widgets.dart';
import 'clinic_billing_views.dart';
import 'clinic_common.dart';
import 'clinic_views.dart';

/// Clinical Admin Portal for one organization.
///
/// This screen is only a client. The server takes the organization from the
/// signed-in account and rejects anyone who is not that organization's Clinical
/// Administrator, whatever this UI shows. Clinical caregivers never see it.
class ClinicPortalScreen extends StatefulWidget {
  const ClinicPortalScreen({super.key, required this.api});

  final AccountApi api;

  @override
  State<ClinicPortalScreen> createState() => _ClinicPortalScreenState();
}

class _Section {
  const _Section(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

const _sections = [
  _Section('overview', 'Overview', Icons.space_dashboard_outlined),
  _Section('caregivers', 'Caregivers', Icons.groups_outlined),
  _Section('invitations', 'Invitations & Access Codes', Icons.vpn_key_outlined),
  _Section('seats', 'Seat Management', Icons.event_seat_outlined),
  _Section('billing', 'Subscription & Billing', Icons.receipt_long_outlined),
  _Section('activity', 'Activity & Logs', Icons.history),
  _Section('settings', 'Organization Settings', Icons.settings_outlined),
  _Section('profile', 'Admin Profile', Icons.account_circle_outlined),
];

class _ClinicPortalScreenState extends State<ClinicPortalScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  String _section = 'overview';
  Map<String, dynamic>? _org;
  AccountInfo? _account;
  String? _error;
  bool _loading = true;
  int _rev = 0; // bumps whenever data may have changed so views reload

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = asMap(await widget.api.orgMe());
      if (!mounted) return;
      setState(() {
        _org = asMap(res['organization']);
        _account = AccountInfo.fromJson(res['account'] as Map);
        _error = null;
        _loading = false;
        _rev++;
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
    if (_scaffold.currentState?.isDrawerOpen ?? false)
      Navigator.of(context).pop();
    setState(() => _section = id);
  }

  void _signOut() {
    widget.api.signOut();
    Navigator.of(context).maybePop();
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
    final key = ValueKey('$_section-$_rev');
    final ctx = _ctx;
    return switch (_section) {
      'overview' => ClinicOverviewView(key: key, ctx: ctx),
      'caregivers' => ClinicCaregiversView(key: key, ctx: ctx),
      'invitations' => ClinicInvitationsView(key: key, ctx: ctx),
      'seats' => ClinicSeatsView(key: key, ctx: ctx),
      'billing' => ClinicBillingView(key: key, ctx: ctx),
      'activity' => ClinicActivityView(key: key, ctx: ctx),
      'settings' => ClinicSettingsView(key: key, ctx: ctx),
      _ => ClinicProfileView(key: key, ctx: ctx),
    };
  }

  Widget _navItem(_Section s, bool compact) {
    final active = _section == s.id;
    final fg = active ? AdminColors.brand : AdminColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Tooltip(
        message: compact ? s.label : '',
        child: Material(
          color: active
              ? AdminColors.brand.withValues(alpha: 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: Key('clinic_nav_${s.id}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _go(s.id),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: compact ? 0 : 12, vertical: 11),
              child: compact
                  ? Center(child: Icon(s.icon, size: 22, color: fg))
                  : Row(children: [
                      Icon(s.icon, size: 20, color: fg),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(s.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                                color: active
                                    ? AdminColors.brand
                                    : AdminColors.ink)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nav({required bool compact}) {
    final org = _org;
    final logo = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14B8A6), AdminColors.brand],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: const Icon(Icons.local_hospital_rounded,
          color: Colors.white, size: 20),
    );
    return Column(children: [
      if (compact)
        Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 10),
            child: Center(child: logo))
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(children: [
            logo,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((org?['name'] ?? 'Clinical Portal').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2)),
                    const Text('Clinical portal',
                        style:
                            TextStyle(fontSize: 12, color: AdminColors.muted)),
                  ]),
            ),
          ]),
        ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          children: [for (final s in _sections) _navItem(s, compact)],
        ),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(10),
        child: Tooltip(
          message: compact ? 'Back to app' : '',
          child: InkWell(
            key: const Key('clinic_back_to_app'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: compact ? 0 : 12, vertical: 10),
              child: compact
                  ? const Center(
                      child: Icon(Icons.logout,
                          size: 20, color: AdminColors.muted))
                  : const Row(children: [
                      Icon(Icons.arrow_back,
                          size: 19, color: AdminColors.muted),
                      SizedBox(width: 12),
                      Text('Back to app',
                          style: TextStyle(
                              fontSize: 14, color: AdminColors.muted)),
                    ]),
            ),
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: AdminColors.brand),
      scaffoldBackgroundColor: AdminColors.surface,
      dividerColor: AdminColors.line,
      visualDensity: VisualDensity.compact,
      dialogTheme: DialogThemeData(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    );
    return Theme(
      data: theme,
      child: LayoutBuilder(builder: (context, box) {
        final mode = box.maxWidth >= 1000
            ? 2
            : box.maxWidth >= 700
                ? 1
                : 0;
        final current = _sections.firstWhere((s) => s.id == _section);
        return Scaffold(
          key: _scaffold,
          drawer: mode == 0
              ? Drawer(child: SafeArea(child: _nav(compact: false)))
              : null,
          appBar: AppBar(
            toolbarHeight: 64,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: const Border(bottom: BorderSide(color: AdminColors.line)),
            automaticallyImplyLeading: mode == 0,
            titleSpacing: mode == 0 ? 0 : 24,
            title: Row(children: [
              if (mode != 0) ...[
                Text((_org?['name'] ?? 'Clinic').toString(),
                    style: const TextStyle(
                        fontSize: 14, color: AdminColors.muted)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.chevron_right,
                      size: 18, color: AdminColors.muted),
                ),
              ],
              Flexible(
                child: Text(current.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ]),
            actions: [
              if (_org != null) OrgStatusPill(_org!['status'].toString()),
              IconButton(
                key: const Key('clinic_refresh'),
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: _load,
              ),
              SizedBox(width: mode == 0 ? 4 : 20),
            ],
          ),
          body: Row(children: [
            if (mode >= 1)
              Container(
                width: mode == 2 ? 270 : 68,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(right: BorderSide(color: AdminColors.line)),
                ),
                child: _nav(compact: mode == 1),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _org == null
                      ? ErrorState(
                          _error ?? 'Could not load your organization.',
                          onRetry: _load)
                      : Padding(
                          padding: EdgeInsets.fromLTRB(mode == 0 ? 14 : 28,
                              mode == 0 ? 16 : 28, mode == 0 ? 14 : 28, 0),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1200),
                              child: _content(),
                            ),
                          ),
                        ),
            ),
          ]),
        );
      }),
    );
  }
}
