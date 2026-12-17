import 'package:flutter/material.dart';

import '../services/account_api.dart';

/// Admin Portal: approve clinicians, manage roles, suspend accounts, review
/// the audit log and see usage totals. Every action is enforced and logged on
/// the server; this screen only calls the admin API.
class AdminPortalScreen extends StatelessWidget {
  const AdminPortalScreen({super.key, required this.api});

  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Portal'),
          bottom: const TabBar(
            tabs: [
              Tab(key: Key('admin_tab_accounts'), text: 'Accounts'),
              Tab(key: Key('admin_tab_audit'), text: 'Audit log'),
              Tab(key: Key('admin_tab_stats'), text: 'Overview'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _AccountsTab(api: api),
            _AuditTab(api: api),
            _StatsTab(api: api),
          ],
        ),
      ),
    );
  }
}

String _stamp(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// Loads data once and shows loading / error / content with a retry.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload) builder;

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    return widget.builder(context, _data as T, _reload);
  }
}

class _AccountsTab extends StatefulWidget {
  const _AccountsTab({required this.api});
  final AccountApi api;

  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  Future<void> _act(
    Future<void> Function() reload,
    String id,
    String action, {
    String? role,
  }) async {
    try {
      await widget.api.adminAction(id, action, role: role);
      await reload();
    } on AccountApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Loader<List<AccountInfo>>(
      load: widget.api.adminAccounts,
      builder: (context, accounts, reload) {
        if (accounts.isEmpty) {
          return const Center(child: Text('No accounts yet.'));
        }
        final pending = accounts.where((a) => a.isPending).length;
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (pending > 0)
                Card(
                  color: Colors.amber.shade100,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '$pending account(s) waiting for approval',
                      key: const Key('admin_pending_banner'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              for (final a in accounts)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.displayName.isEmpty ? a.id : a.displayName,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        Text('${a.id}  ·  ${a.phone}'),
                        Text('Joined ${_stamp(a.createdAt)}'
                            '${a.lastLoginAt == null ? '' : '  ·  last sign-in ${_stamp(a.lastLoginAt!)}'}'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(label: Text(a.role)),
                            Chip(
                              label: Text(a.status),
                              backgroundColor: switch (a.status) {
                                'pending' => Colors.amber.shade200,
                                'suspended' => Colors.red.shade100,
                                _ => Colors.green.shade100,
                              },
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (a.isPending)
                              FilledButton(
                                key: Key('admin_approve_${a.id}'),
                                onPressed: () => _act(reload, a.id, 'approve'),
                                child: const Text('Approve'),
                              ),
                            if (a.status == 'suspended')
                              OutlinedButton(
                                key: Key('admin_reactivate_${a.id}'),
                                onPressed: () =>
                                    _act(reload, a.id, 'reactivate'),
                                child: const Text('Reactivate'),
                              )
                            else
                              OutlinedButton(
                                key: Key('admin_suspend_${a.id}'),
                                onPressed: () => _act(reload, a.id, 'suspend'),
                                child: const Text('Suspend'),
                              ),
                            PopupMenuButton<String>(
                              key: Key('admin_role_${a.id}'),
                              tooltip: 'Change role',
                              onSelected: (r) =>
                                  _act(reload, a.id, 'set_role', role: r),
                              itemBuilder: (_) => [
                                for (final r in const [
                                  'caregiver',
                                  'clinical',
                                  'admin'
                                ])
                                  if (r != a.role)
                                    PopupMenuItem(
                                        value: r, child: Text('Make $r')),
                              ],
                              child: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Change role ▾'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AuditTab extends StatelessWidget {
  const _AuditTab({required this.api});
  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    return _Loader<List<AuditEntry>>(
      load: api.adminAudit,
      builder: (context, entries, reload) {
        if (entries.isEmpty) return const Center(child: Text('Nothing logged yet.'));
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final e = entries[i];
              return ListTile(
                dense: true,
                title: Text(e.action),
                subtitle: Text([
                  _stamp(e.at),
                  if (e.actorId.isNotEmpty) 'by ${e.actorId}',
                  if (e.target.isNotEmpty) 'on ${e.target}',
                  if (e.detail.isNotEmpty) e.detail,
                ].join('  ·  ')),
              );
            },
          ),
        );
      },
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.api});
  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    return _Loader<Map<dynamic, dynamic>>(
      load: api.adminStats,
      builder: (context, stats, reload) {
        final rows = (stats['accounts'] as List? ?? const [])
            .map((r) => r as Map)
            .toList();
        int total(bool Function(Map) test) => rows
            .where(test)
            .fold<int>(0, (s, r) => s + ((r['count'] as num?)?.toInt() ?? 0));
        Widget tile(String label, Object value) => Card(
              child: ListTile(
                title: Text(label),
                trailing: Text('$value',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 18)),
              ),
            );
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              tile('Signed-in accounts', total((_) => true)),
              tile('Caregivers', total((r) => r['role'] == 'caregiver')),
              tile('Clinicians (active)',
                  total((r) => r['role'] == 'clinical' && r['status'] == 'active')),
              tile('Waiting for approval', total((r) => r['status'] == 'pending')),
              tile('Suspended', total((r) => r['status'] == 'suspended')),
              tile('Admins', total((r) => r['role'] == 'admin')),
              tile('Signed in during last 7 days', stats['active_last_7_days'] ?? 0),
              tile('Anonymous devices (no account)', stats['devices'] ?? 0),
            ],
          ),
        );
      },
    );
  }
}
