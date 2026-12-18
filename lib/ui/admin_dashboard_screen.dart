import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_activity_view.dart';
import 'admin_analytics_view.dart';
import 'admin_devices_view.dart';
import 'admin_feedback_view.dart';
import 'admin_info_view.dart';
import 'admin_overview_view.dart';
import 'admin_payments_view.dart';
import 'admin_users_view.dart';
import 'admin_widgets.dart';

/// Owner Admin Portal: dashboard, user management, analytics, activity logs,
/// application information and settings.
///
/// This screen is only a client. Every request goes to `/api/admin/*`, where
/// the server re-reads the caller's role from the database and rejects anyone
/// who is not an active admin, whatever this UI shows.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, required this.api});

  final AccountApi api;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _Section {
  const _Section(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

class _Group {
  const _Group(this.title, this.items);
  final String? title;
  final List<_Section> items;
}

const _groups = [
  _Group(null, [_Section('overview', 'Overview', Icons.space_dashboard_outlined)]),
  _Group('Users', [
    _Section('users', 'Users', Icons.groups_outlined),
    _Section('pro', 'Pro Users', Icons.workspace_premium_outlined),
    _Section('trial', 'Trial Users', Icons.hourglass_bottom),
    _Section('free', 'Free Users', Icons.person_outline),
    _Section('devices', 'No-Account Devices', Icons.devices_other),
  ]),
  _Group('Billing', [
    _Section('payments', 'Payments', Icons.receipt_long_outlined),
    _Section('pricing', 'Pricing & Methods', Icons.sell_outlined),
  ]),
  _Group('Insights', [
    _Section('analytics', 'Analytics', Icons.insights_outlined),
    _Section('activity', 'Activity Logs', Icons.history),
  ]),
  _Group('Support', [
    _Section('feedback', 'Feedback', Icons.forum_outlined),
  ]),
  _Group('System', [
    _Section('info', 'Application Information', Icons.info_outline),
    _Section('settings', 'Settings', Icons.settings_outlined),
  ]),
];

final _allSections = [for (final g in _groups) ...g.items];

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late final AdminLive _live;
  String _section = 'overview';
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _live = AdminLive(widget.api)
      ..onNewUser = _announce
      ..start();
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  void _announce(PortalUser u) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 460,
        duration: const Duration(seconds: 7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
            'New user registered: ${u.displayName} · ${u.phone} · ${fmtTime(u.createdAt)}',
            key: const Key('admin_new_user_toast')),
        action: SnackBarAction(label: 'View', onPressed: () => _go('users')),
      ));
  }

  void _go(String id) {
    if (_scaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
    setState(() => _section = id);
  }

  Widget _content() {
    final key = ValueKey(_section);
    return switch (_section) {
      'overview' =>
        AdminOverviewView(key: key, api: widget.api, live: _live, onNavigate: _go),
      'users' || 'pro' || 'trial' || 'free' => AdminUsersView(
          key: key,
          api: widget.api,
          live: _live,
          tab: _section == 'users' ? 'all' : _section,
          onNavigate: _go,
        ),
      'devices' => AdminDevicesView(key: key, api: widget.api),
      'analytics' => AdminAnalyticsView(key: key, api: widget.api, live: _live),
      'activity' => AdminActivityView(key: key, api: widget.api, live: _live),
      'payments' => AdminPaymentsView(key: key, api: widget.api),
      'feedback' => AdminFeedbackView(key: key, api: widget.api, live: _live),
      'pricing' => AdminPricingView(key: key, api: widget.api),
      'info' => AdminInfoView(key: key, api: widget.api),
      _ => AdminSettingsView(key: key, api: widget.api, live: _live),
    };
  }

  Widget _count(_Section s, bool active) {
    final c = _live.counts;
    final n = switch (s.id) {
      'users' => c?.total,
      'pro' => c?.pro,
      'trial' => c?.trial,
      'free' => c?.free,
      'feedback' => _live.feedbackNew == 0 ? null : _live.feedbackNew,
      _ => null,
    };
    if (n == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: active ? AdminColors.brand.withValues(alpha: 0.14) : const Color(0xFFEEF1F5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text('$n',
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: active ? AdminColors.brand : AdminColors.muted)),
    );
  }

  Widget _navItem(_Section s, bool compact) {
    final active = _section == s.id;
    final fg = active ? AdminColors.brand : AdminColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Tooltip(
        message: compact ? s.label : '',
        child: Material(
          color: active ? AdminColors.brand.withValues(alpha: 0.09) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: Key('admin_nav_${s.id}'),
            borderRadius: BorderRadius.circular(10),
            hoverColor: AdminColors.brand.withValues(alpha: 0.05),
            onTap: () => _go(s.id),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12, vertical: 10),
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
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? AdminColors.brand : AdminColors.ink)),
                      ),
                      _count(s, active),
                    ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _brand(bool compact) {
    final logo = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14B8A6), AdminColors.brand],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.forum_rounded, color: Colors.white, size: 19),
    );
    if (compact) return Padding(padding: const EdgeInsets.fromLTRB(0, 14, 0, 10), child: Center(child: logo));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(children: [
        logo,
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ethiopian AAC',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
              Text('Admin console',
                  style: TextStyle(fontSize: 12, color: AdminColors.muted)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _nav({required bool compact}) {
    return AnimatedBuilder(
      animation: _live,
      builder: (context, _) => Column(
        children: [
          _brand(compact),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final g in _groups) ...[
                  if (g.title != null && !compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 18, 12, 6),
                      child: Text(g.title!.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: AdminColors.muted)),
                    )
                  else if (g.title != null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      child: Divider(height: 1),
                    ),
                  for (final s in g.items) _navItem(s, compact),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Tooltip(
              message: compact ? 'Back to app' : '',
              child: InkWell(
                key: const Key('admin_back_to_app'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.of(context).maybePop(),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 12, vertical: 10),
                  child: compact
                      ? const Center(child: Icon(Icons.logout, size: 20, color: AdminColors.muted))
                      : const Row(children: [
                          Icon(Icons.arrow_back, size: 19, color: AdminColors.muted),
                          SizedBox(width: 12),
                          Text('Back to app',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: AdminColors.muted)),
                        ]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bell() {
    return AnimatedBuilder(
      animation: _live,
      builder: (context, _) => PopupMenuButton<int>(
        key: const Key('admin_notifications'),
        tooltip: 'New registrations',
        offset: const Offset(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onOpened: _live.markRead,
        itemBuilder: (_) {
          if (_live.notices.isEmpty) {
            return const [
              PopupMenuItem<int>(
                enabled: false,
                child: Text('No new registrations since you opened the portal.'),
              ),
            ];
          }
          return [
            for (var i = 0; i < _live.notices.length; i++)
              PopupMenuItem<int>(
                value: i,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Avatar(_live.notices[i].user),
                  title: Text(_live.notices[i].user.displayName),
                  subtitle: Text(
                      '${_live.notices[i].user.phone} · ${fmtDateTime(_live.notices[i].at)}'),
                ),
              ),
          ];
        },
        onSelected: (_) => _go('users'),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AdminColors.line),
          ),
          child: Center(
            child: Badge(
              isLabelVisible: _live.unread > 0,
              label: Text('${_live.unread}'),
              child: const Icon(Icons.notifications_none, size: 22, color: AdminColors.muted),
            ),
          ),
        ),
      ),
    );
  }

  Widget _liveDot() {
    return AnimatedBuilder(
      animation: _live,
      builder: (context, _) {
        final bad = _live.error != null;
        final off = !_live.enabled;
        final color = bad ? AdminColors.bad : off ? AdminColors.muted : AdminColors.good;
        final text = bad ? 'Offline' : off ? 'Paused' : 'Live';
        return Tooltip(
          message: bad
              ? _live.error!
              : off
                  ? 'Automatic updates are off (Settings)'
                  : 'Updating every ${_live.interval.inSeconds}s',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 8, color: color),
              const SizedBox(width: 7),
              Text(text,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final theme = base.copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: AdminColors.brand),
      scaffoldBackgroundColor: AdminColors.surface,
      cardColor: Colors.white,
      dividerColor: AdminColors.line,
      visualDensity: VisualDensity.compact,
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
    return Theme(
      data: theme,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final mode = w >= 1000 ? 2 : w >= 700 ? 1 : 0; // full, rail, drawer
        final current = _allSections.firstWhere((s) => s.id == _section);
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
                const Text('Admin',
                    style: TextStyle(fontSize: 14, color: AdminColors.muted)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.chevron_right, size: 18, color: AdminColors.muted),
                ),
              ],
              Text(current.label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: -0.2)),
            ]),
            actions: [
              _liveDot(),
              const SizedBox(width: 10),
              _bell(),
              if (mode == 0)
                IconButton(
                  tooltip: 'Back to app',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              SizedBox(width: mode == 0 ? 4 : 24),
            ],
          ),
          body: Row(
            children: [
              if (mode >= 1)
                Container(
                  width: mode == 2 ? 256 : 68,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(right: BorderSide(color: AdminColors.line)),
                  ),
                  child: _nav(compact: mode == 1),
                ),
              Expanded(
                child: AnimatedBuilder(
                  animation: _live,
                  builder: (context, child) {
                    if (_live.counts == null && _live.error != null) {
                      return ErrorState(_live.error!, onRetry: _live.poll);
                    }
                    return child!;
                  },
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        mode == 0 ? 14 : 28, mode == 0 ? 16 : 28, mode == 0 ? 14 : 28, 0),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1320),
                        child: _content(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
