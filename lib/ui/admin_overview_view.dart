import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_activity_view.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

class AdminOverviewView extends StatefulWidget {
  const AdminOverviewView({
    super.key,
    required this.api,
    required this.live,
    required this.onNavigate,
  });

  final AccountApi api;
  final AdminLive live;
  final ValueChanged<String> onNavigate;

  @override
  State<AdminOverviewView> createState() => _AdminOverviewViewState();
}

class _AdminOverviewViewState extends State<AdminOverviewView> {
  final _overview = GlobalKey<AsyncPanelState<Map<dynamic, dynamic>>>();
  final _recent = GlobalKey<AsyncPanelState<Map<dynamic, dynamic>>>();
  int _usersTick = 0;
  int _auditTick = 0;

  @override
  void initState() {
    super.initState();
    _usersTick = widget.live.usersTick;
    _auditTick = widget.live.auditTick;
    widget.live.addListener(_onLive);
  }

  @override
  void dispose() {
    widget.live.removeListener(_onLive);
    super.dispose();
  }

  void _onLive() {
    final l = widget.live;
    if (l.usersTick != _usersTick) {
      _usersTick = l.usersTick;
      _overview.currentState?.reload();
    }
    if (l.auditTick != _auditTick) {
      _auditTick = l.auditTick;
      _recent.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: AsyncPanel<Map<dynamic, dynamic>>(
        key: _overview,
        minHeight: 360,
        load: () => widget.api.adminGet('/api/admin/overview'),
        builder: (context, data) => AnimatedBuilder(
          animation: widget.live,
          builder: (context, _) => _body(asMap(data)),
        ),
      ),
    );
  }

  Widget _body(Map<String, dynamic> data) {
    // Live counts (refreshed every few seconds) win over the page-load copy.
    final c = widget.live.counts ?? AdminCounts(asMap(data['counts']));
    final series = asMaps(data['registrations_30d']);
    final devices = asInt(data['anonymous_devices']);
    final last30 = series.fold<int>(0, (s, e) => s + asInt(e['count']));
    void go(String s) => widget.onNavigate(s);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Overview',
          subtitle: 'A live view of everyone using the app.',
          actions: [
            if (widget.live.lastOkAt != null)
              Text('Updated ${ago(widget.live.lastOkAt)}',
                  style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
            SquareIconButton(
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onPressed: () {
                _overview.currentState?.reload();
                _recent.currentState?.reload();
                widget.live.poll();
              },
            ),
          ],
        ),
        if (c.pending > 0)
          AttentionBanner(
            message: '${c.pending} account(s) are waiting for your approval.',
            actionLabel: 'Review',
            onAction: () => go('users'),
          ),
        CardGrid(minWidth: 230, children: [
          StatCard(
              label: 'Registered users',
              value: '${c.total}',
              icon: Icons.groups_outlined,
              hint: '${c.activeAccounts} with active status',
              onTap: () => go('users')),
          StatCard(
              label: 'Active users (30 days)',
              value: '${c.active30d}',
              icon: Icons.bolt_outlined,
              color: AdminColors.good,
              hint: 'Signed in or seen in 30 days'),
          StatCard(
              label: 'Online now',
              value: '${c.online}',
              icon: Icons.sensors,
              color: AdminColors.good,
              hint: 'Seen in the last 5 minutes'),
          StatCard(
              label: 'New today',
              value: '${c.newToday}',
              icon: Icons.person_add_alt_1_outlined,
              color: AdminColors.brand,
              hint: '${c.newWeek} this week · ${c.newMonth} this month'),
        ]),
        const SectionLabel('Subscriptions'),
        CardGrid(minWidth: 230, children: [
          StatCard(
              label: 'PRO users',
              value: '${c.pro}',
              color: AdminColors.pro,
              icon: Icons.workspace_premium_outlined,
              hint: 'Active paid subscriptions',
              onTap: () => go('pro')),
          StatCard(
              label: 'Trial users',
              value: '${c.trial}',
              color: AdminColors.trial,
              icon: Icons.hourglass_bottom,
              hint: 'On a free trial',
              onTap: () => go('trial')),
          StatCard(
              label: 'Free users',
              value: '${c.free}',
              color: AdminColors.free,
              icon: Icons.person_outline,
              hint: 'No active plan',
              onTap: () => go('free')),
          StatCard(
              label: 'Suspended',
              value: '${c.suspended}',
              color: c.suspended > 0 ? AdminColors.bad : AdminColors.free,
              icon: Icons.block,
              hint: c.locked > 0 ? '${c.locked} temporarily locked' : 'None locked out',
              onTap: () => go('users')),
        ]),
        const SectionLabel('Growth'),
        LayoutBuilder(builder: (context, box) {
          final registrations = Panel(
            title: 'Registrations',
            subtitle: '$last30 new accounts in the last 30 days',
            child: AdminChart(
              kind: ChartKind.bar,
              labels: [for (final e in series) fmtDay(asInt(e['day']))],
              series: [
                ChartSeries('Registrations', AdminColors.brand,
                    [for (final e in series) asInt(e['count']).toDouble()]),
              ],
            ),
          );
          final plans = Panel(
            title: 'Plan distribution',
            subtitle: devices > 0 ? 'Plus $devices device(s) using the app without an account' : 'All registered accounts',
            child: AdminDonut(slices: [
              DonutSlice('PRO', c.pro, AdminColors.pro),
              DonutSlice('Trial', c.trial, AdminColors.trial),
              DonutSlice('Free', c.free, AdminColors.free),
            ]),
          );
          if (box.maxWidth < 860) {
            return Column(children: [registrations, const SizedBox(height: 14), plans]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: registrations),
            const SizedBox(width: 14),
            Expanded(flex: 2, child: plans),
          ]);
        }),
        const SectionLabel('Latest'),
        Panel(
          title: 'Recent activity',
          subtitle: 'Registrations, sign-ins, subscriptions and admin changes',
          trailing: TextButton(onPressed: () => go('activity'), child: const Text('View all')),
          padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
          child: AsyncPanel<Map<dynamic, dynamic>>(
            key: _recent,
            minHeight: 120,
            load: () => widget.api.adminGet('/api/admin/activity', query: {'page_size': 8}),
            builder: (context, r) {
              final entries = asMaps(r['entries']);
              if (entries.isEmpty) return const EmptyState('No activity yet.');
              return Column(children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60),
                  ActivityTile(entries[i]),
                ],
              ]);
            },
          ),
        ),
      ],
    );
  }
}
