import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

/// Owner analytics. Every figure comes from `/api/admin/analytics`; metrics
/// the data cannot support yet are shown as "not enough data" instead of 0.
class AdminAnalyticsView extends StatefulWidget {
  const AdminAnalyticsView({super.key, required this.api, required this.live});

  final AccountApi api;
  final AdminLive live;

  @override
  State<AdminAnalyticsView> createState() => _AdminAnalyticsViewState();
}

class _AdminAnalyticsViewState extends State<AdminAnalyticsView> {
  int _days = 30;
  DateTimeRange? _custom;
  int _reload = 0;

  Map<String, dynamic> get _query {
    if (_custom != null) {
      return {
        'from': _custom!.start.millisecondsSinceEpoch,
        'to': _custom!.end.millisecondsSinceEpoch,
      };
    }
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: _days - 1));
    return {'from': start.millisecondsSinceEpoch, 'to': now.millisecondsSinceEpoch};
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now,
      initialDateRange: _custom,
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _reload++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Analytics',
            subtitle: 'Growth, activity, retention and conversion.',
            actions: [
              SegmentTabs(
                selected: _custom == null ? '$_days' : null,
                onSelected: (id) => setState(() {
                  _custom = null;
                  _days = int.parse(id);
                  _reload++;
                }),
                items: const [
                  SegmentItem('7', '7 days'),
                  SegmentItem('30', '30 days'),
                  SegmentItem('90', '90 days'),
                  SegmentItem('365', '1 year'),
                ],
              ),
              ToolbarButton(
                icon: Icons.date_range,
                active: _custom != null,
                label: _custom == null
                    ? 'Custom range'
                    : '${fmtDate(_custom!.start.millisecondsSinceEpoch)} – ${fmtDate(_custom!.end.millisecondsSinceEpoch)}',
                onPressed: _pick,
              ),
              SquareIconButton(
                icon: Icons.refresh,
                tooltip: 'Refresh',
                onPressed: () => setState(() => _reload++),
              ),
            ],
          ),
          AsyncPanel<Map<dynamic, dynamic>>(
            reloadKey: _reload,
            minHeight: 320,
            load: () => widget.api.adminGet('/api/admin/analytics', query: _query),
            builder: (context, data) => _body(asMap(data)),
          ),
        ],
      ),
    );
  }

  Widget _body(Map<String, dynamic> d) {
    final counts = AdminCounts(asMap(d['counts']));
    final daily = asMaps(d['daily']);
    final labels = [for (final e in daily) fmtDay(asInt(e['day']))];
    List<double> col(String k) => [for (final e in daily) asInt(e[k]).toDouble()];
    final active = asMap(d['active_now']);
    final conv = asMap(d['conversion']);
    final ret = d['retention'] is Map ? asMap(d['retention']) : null;
    final tracking = asIntOrNull(d['activity_tracking_since']);
    final histSince = asIntOrNull(conv['history_since']);
    final totalAccounts = asInt(conv['total_accounts']);
    final everPaid = asInt(conv['ever_paid']);
    final everTrial = asInt(conv['ever_trial']);
    final trialToPaid = asInt(conv['trial_to_paid']);
    final weekly = asMaps(d['weekly_active']);
    final monthly = asMaps(d['monthly_active']);
    final cohorts = asMaps(d['retention_cohorts']);
    final plans = asMaps(d['pro_plans']);

    String retText(String k) {
      final r = ret == null ? null : asMap(ret[k]);
      if (r == null || asInt(r['eligible']) == 0) return 'Not enough data';
      return fmtPercent(asInt(r['retained']), asInt(r['eligible']));
    }

    String retHint(String k, String label) {
      final r = ret == null ? null : asMap(ret[k]);
      if (r == null || asInt(r['eligible']) == 0) {
        return 'Needs accounts older than $label that registered after tracking began';
      }
      return '${asInt(r['retained'])} of ${asInt(r['eligible'])} returned ≥ $label after signup';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardGrid(minWidth: 200, height: 136, children: [
          StatCard(
              label: 'Daily active users',
              value: tracking == null ? '—' : '${asInt(active['dau'])}',
              hint: 'Active today',
              icon: Icons.today_outlined),
          StatCard(
              label: 'Weekly active users',
              value: tracking == null ? '—' : '${asInt(active['wau'])}',
              hint: 'Last 7 days',
              icon: Icons.date_range_outlined),
          StatCard(
              label: 'Monthly active users',
              value: tracking == null ? '—' : '${asInt(active['mau'])}',
              hint: 'Last 30 days',
              icon: Icons.calendar_month_outlined),
          StatCard(
              label: 'Subscription conversion',
              value: fmtPercent(everPaid, totalAccounts),
              hint: '$everPaid of $totalAccounts accounts have paid',
              color: AdminColors.pro,
              icon: Icons.workspace_premium_outlined),
          StatCard(
              label: 'Trial → PRO conversion',
              value: everTrial == 0 ? 'No trials yet' : fmtPercent(trialToPaid, everTrial),
              hint: everTrial == 0 ? 'No trial recorded on the server' : '$trialToPaid of $everTrial trial users upgraded',
              color: AdminColors.trial,
              icon: Icons.trending_up),
        ]),
        if (tracking == null || histSince != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              [
                if (tracking == null)
                  'Activity tracking has not recorded any activity yet; it starts when accounts sign in or use the app after this update.'
                else
                  'Activity tracked since ${fmtDate(tracking)}.',
                if (histSince != null)
                  'Subscription changes tracked since ${fmtDate(histSince)}; earlier trial → PRO upgrades cannot be reconstructed.',
              ].join(' '),
              style: const TextStyle(fontSize: 12, color: AdminColors.muted),
            ),
          ),
        const SizedBox(height: 16),
        _twoCol(
          Panel(
            title: 'New registrations',
            subtitle: 'Accounts created per day',
            child: AdminChart(
              labels: labels,
              kind: ChartKind.bar,
              series: [ChartSeries('Registrations', AdminColors.brand, col('registrations'))],
            ),
          ),
          Panel(
            title: 'Account growth',
            subtitle: 'Total registered accounts over time',
            child: AdminChart(
              labels: labels,
              series: [ChartSeries('Total accounts', AdminColors.brand, col('total_accounts'))],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _twoCol(
          Panel(
            title: 'Daily active users',
            subtitle: 'Distinct accounts active each day, and sign-ins',
            child: AdminChart(
              labels: labels,
              series: [
                ChartSeries('Active users', AdminColors.pro, col('active_users')),
                ChartSeries('Sign-ins', AdminColors.trial, col('logins')),
              ],
            ),
          ),
          Panel(
            title: 'Plan distribution',
            subtitle: 'All accounts right now',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminDonut(slices: [
                  DonutSlice('PRO', counts.pro, AdminColors.pro),
                  DonutSlice('Trial', counts.trial, AdminColors.trial),
                  DonutSlice('Free', counts.free, AdminColors.free),
                ]),
                if (plans.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'PRO plans: ${[for (final p in plans) '${asInt(p['count'])} × ${p['plan'] == 'pro_yearly' ? 'yearly' : 'monthly'}'].join(', ')}',
                    style: const TextStyle(fontSize: 12, color: AdminColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _twoCol(
          Panel(
            title: 'Weekly active users',
            subtitle: 'Distinct accounts per week in range',
            child: AdminChart(
              height: 190,
              kind: ChartKind.bar,
              labels: [for (final w in weekly) fmtDay(asInt(w['week_start_day']))],
              series: [
                ChartSeries('Active users', AdminColors.pro,
                    [for (final w in weekly) asInt(w['users']).toDouble()]),
              ],
            ),
          ),
          Panel(
            title: 'Monthly active users',
            subtitle: 'Distinct accounts per calendar month in range',
            child: AdminChart(
              height: 190,
              kind: ChartKind.bar,
              labels: [for (final m in monthly) '${m['month']}'],
              series: [
                ChartSeries('Active users', AdminColors.pro,
                    [for (final m in monthly) asInt(m['users']).toDouble()]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          title: 'Retention',
          subtitle:
              'Share of new accounts that came back at least N days after signing up (accounts registered in range, after tracking began).',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardGrid(minWidth: 220, height: 136, children: [
                StatCard(label: 'Day 1', value: retText('d1'), hint: retHint('d1', '1 day')),
                StatCard(label: 'Day 7', value: retText('d7'), hint: retHint('d7', '7 days')),
                StatCard(label: 'Day 30', value: retText('d30'), hint: retHint('d30', '30 days')),
              ]),
              const SizedBox(height: 14),
              const Text('Day-7 retention by signup week',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              cohorts.isEmpty
                  ? const SizedBox(
                      height: 120,
                      child: EmptyState('No signup week is old enough to measure yet.'),
                    )
                  : AdminChart(
                      height: 180,
                      kind: ChartKind.bar,
                      percent: true,
                      labels: [for (final c in cohorts) fmtDay(asInt(c['week_start_day']))],
                      series: [
                        ChartSeries('Retained', AdminColors.good, [
                          for (final c in cohorts)
                            asInt(c['size']) == 0
                                ? 0.0
                                : asInt(c['retained_d7']) * 100 / asInt(c['size']),
                        ]),
                      ],
                    ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _twoCol(Widget a, Widget b) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 760) {
          return Column(children: [a, const SizedBox(height: 12), b]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ]);
      });
}
