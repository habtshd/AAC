import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/account_api.dart';
import 'admin_activity_view.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

Future<String> _appVersion() async {
  try {
    final i = await PackageInfo.fromPlatform();
    return i.buildNumber.isEmpty ? i.version : '${i.version} (build ${i.buildNumber})';
  } catch (_) {
    return 'Unknown';
  }
}

class AdminInfoView extends StatelessWidget {
  const AdminInfoView({super.key, required this.api});
  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Application information',
            subtitle: 'The app, its accounts and the services behind it.',
          ),
          AsyncPanel<List<dynamic>>(
            minHeight: 320,
            load: () async => [
              await api.adminGet('/api/admin/app-info'),
              await _appVersion(),
            ],
            builder: (context, r) => _body(asMap(r[0]), r[1] as String),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 170,
                child: Text(k, style: const TextStyle(color: AdminColors.muted, fontSize: 13))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      );

  Widget _body(Map<String, dynamic> d, String version) {
    final app = asMap(d['app']);
    final c = AdminCounts(asMap(d['counts']));
    final health = asMaps(d['health']);
    final events = asMaps(d['system_events']);
    final tracking = asIntOrNull(d['activity_tracking_since']);
    final devices = asIntOrNull(d['anonymous_devices']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Panel(
          title: '${app['name'] ?? 'Application'}',
          child: Column(children: [
            _kv('Description', '${app['description'] ?? ''}'),
            _kv('Version (this build)', version),
            _kv('Total registered accounts', '${c.total}'),
            _kv('Active accounts', '${c.activeAccounts} (status active) · ${c.active30d} seen in 30 days'),
            if (devices != null) _kv('No-Account Devices', '$devices (not converted to an account yet)'),
            _kv('Subscription records', '${asInt(d['subscription_records'])}'),
            _kv('Activity tracking since', tracking == null ? 'No activity recorded yet' : fmtDate(tracking)),
          ]),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, box) {
          final dist = Panel(
            title: 'Subscription distribution',
            child: AdminDonut(slices: [
              DonutSlice('PRO', c.pro, AdminColors.pro),
              DonutSlice('Trial', c.trial, AdminColors.trial),
              DonutSlice('Free', c.free, AdminColors.free),
            ]),
          );
          final reg = Panel(
            title: 'Registration statistics',
            child: Column(children: [
              _kv('First registration', fmtDateTime(asIntOrNull(d['first_registration_at']))),
              _kv('Latest registration', fmtDateTime(asIntOrNull(d['latest_registration_at']))),
              _kv('Today', '${c.newToday}'),
              _kv('This week', '${c.newWeek}'),
              _kv('This month', '${c.newMonth}'),
              _kv('Suspended', '${c.suspended}'),
            ]),
          );
          if (box.maxWidth < 760) return Column(children: [dist, const SizedBox(height: 14), reg]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: dist),
            const SizedBox(width: 12),
            Expanded(child: reg),
          ]);
        }),
        const SizedBox(height: 14),
        Panel(
          title: 'System health',
          subtitle: 'Checked when this page opened.',
          child: Column(children: [
            for (final h in health)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: (h['ok'] == true ? AdminColors.good : AdminColors.warn)
                      .withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  Icon(
                    h['ok'] == true ? Icons.check_circle : Icons.error_outline,
                    color: h['ok'] == true ? AdminColors.good : AdminColors.warn,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${h['name']}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text('${h['detail']}',
                            style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
                      ],
                    ),
                  ),
                  Pill(h['ok'] == true ? 'Healthy' : 'Check',
                      color: h['ok'] == true ? AdminColors.good : AdminColors.warn, dot: true),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        Panel(
          title: 'Recent system events',
          subtitle: 'Security-relevant activity: blocked access, lockouts, deletions, role changes.',
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: events.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('No security events recorded.', style: TextStyle(color: AdminColors.muted)),
                )
              : Column(children: [for (final e in events) ActivityTile(e)]),
        ),
      ],
    );
  }
}

class AdminSettingsView extends StatefulWidget {
  const AdminSettingsView({super.key, required this.api, required this.live});

  final AccountApi api;
  final AdminLive live;

  @override
  State<AdminSettingsView> createState() => _AdminSettingsViewState();
}

class _AdminSettingsViewState extends State<AdminSettingsView> {
  @override
  Widget build(BuildContext context) {
    final live = widget.live;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Settings',
            subtitle: 'Live updates, administrators and security.',
          ),
          AnimatedBuilder(
            animation: live,
            builder: (context, _) => Panel(
              title: 'Live updates',
              subtitle:
                  'The portal checks the server for new registrations and activity while it is open.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Update automatically'),
                    subtitle: Text(live.error != null
                        ? 'Last check failed: ${live.error}'
                        : live.lastOkAt == null
                            ? 'Waiting for the first update…'
                            : 'Last updated ${ago(live.lastOkAt)}'),
                    value: live.enabled,
                    onChanged: live.setEnabled,
                  ),
                  Row(children: [
                    const Text('Check every'),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: live.interval.inSeconds,
                      items: const [
                        DropdownMenuItem(value: 5, child: Text('5 seconds')),
                        DropdownMenuItem(value: 10, child: Text('10 seconds')),
                        DropdownMenuItem(value: 30, child: Text('30 seconds')),
                        DropdownMenuItem(value: 60, child: Text('1 minute')),
                      ],
                      onChanged: (v) => live.setInterval(Duration(seconds: v ?? 10)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Panel(
            title: 'Administrators',
            subtitle: 'Accounts that can open this portal. Change roles from the Users page.',
            child: AsyncPanel<Map<dynamic, dynamic>>(
              minHeight: 100,
              load: () => widget.api.adminGet('/api/admin/users', query: {'role': 'admin', 'page_size': 50}),
              builder: (context, r) {
                final admins = [for (final u in asMaps(r['users'])) PortalUser(u)];
                return Column(children: [
                  for (final a in admins)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Avatar(a),
                      title: Text(a.displayName),
                      subtitle: Text('${a.id} · last active ${ago(a.lastActiveAt)}'),
                      trailing: StatusPill(a),
                    ),
                ]);
              },
            ),
          ),
          const SizedBox(height: 14),
          const Panel(
            title: 'Security',
            child: Text(
              'Admin access is decided by the server on every request from the account\'s stored role, '
              'never by this screen. Suspending or demoting an admin takes effect immediately. '
              'Phone numbers are masked in tables and shown in full only on a user\'s detail page; '
              'opening a detail page is recorded in the audit log, as are all changes.',
              style: TextStyle(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
