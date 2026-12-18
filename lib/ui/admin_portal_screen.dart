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
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: scheme.surfaceContainerLowest,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Admin Portal',
              style: TextStyle(fontWeight: FontWeight.w800)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TabBar(
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w700),
                  tabs: const [
                    Tab(
                        key: Key('admin_tab_accounts'),
                        height: 40,
                        icon: null,
                        text: 'Accounts'),
                    Tab(key: Key('admin_tab_audit'), height: 40, text: 'Activity'),
                    Tab(key: Key('admin_tab_stats'), height: 40, text: 'Overview'),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: TabBarView(
              children: [
                _AccountsTab(api: api),
                _AuditTab(api: api),
                _StatsTab(api: api),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- helpers --

const _green = Color(0xFF2E7D32);
const _amber = Color(0xFFF9A825);
const _red = Color(0xFFD32F2F);
const _blue = Color(0xFF1565C0);

String _stamp(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String _ago(int ms) {
  final diff = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return _stamp(ms).split(' ').first;
}

Color _statusColor(String s) => switch (s) {
      'pending' => _amber,
      'suspended' => _red,
      _ => _green,
    };

Color _roleColor(String r) => switch (r) {
      'admin' => const Color(0xFF6A1B9A),
      'clinical' => _blue,
      _ => const Color(0xFF00897B),
    };

IconData _roleIcon(String r) => switch (r) {
      'admin' => Icons.admin_panel_settings_outlined,
      'clinical' => Icons.medical_services_outlined,
      _ => Icons.favorite_outline,
    };

Widget _pill(String text, Color color, {IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
          Text(text,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );

BoxDecoration _cardDecoration(ColorScheme scheme) => BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ],
    );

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
              const Icon(Icons.cloud_off_outlined, size: 40, color: _red),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    return widget.builder(context, _data as T, _reload);
  }
}

// --------------------------------------------------------------- accounts --

class _AccountsTab extends StatefulWidget {
  const _AccountsTab({required this.api});
  final AccountApi api;

  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  String _filter = 'all'; // all | pending | active | suspended
  String _query = '';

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(e.message),
      ));
    }
  }

  Future<void> _confirmSuspend(
      Future<void> Function() reload, AccountInfo a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Suspend this account?'),
        content: Text(
            '${a.displayName.isEmpty ? a.phone : a.displayName} will be signed out and can\'t sign in until you reactivate them.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: _red),
            child: const Text('Suspend'),
          ),
        ],
      ),
    );
    if (ok == true) await _act(reload, a.id, 'suspend');
  }

  Widget _filterChip(String value, String label, int count) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text('$label  $count'),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = value),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Loader<List<AccountInfo>>(
      load: widget.api.adminAccounts,
      builder: (context, accounts, reload) {
        final pending = accounts.where((a) => a.isPending).length;
        final active = accounts.where((a) => a.status == 'active').length;
        final suspended = accounts.where((a) => a.status == 'suspended').length;
        final q = _query.trim().toLowerCase();
        final shown = accounts.where((a) {
          if (_filter != 'all' && a.status != _filter) return false;
          if (q.isEmpty) return true;
          return a.displayName.toLowerCase().contains(q) ||
              a.phone.toLowerCase().contains(q) ||
              a.id.toLowerCase().contains(q);
        }).toList();

        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (pending > 0)
                Container(
                  key: const Key('admin_pending_banner'),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_outlined,
                          color: _amber),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '$pending account${pending == 1 ? '' : 's'} waiting for your approval',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _filter = 'pending'),
                        child: const Text('Review'),
                      ),
                    ],
                  ),
                ),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search name, phone or ID',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: scheme.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('all', 'All', accounts.length),
                    const SizedBox(width: 8),
                    _filterChip('pending', 'Pending', pending),
                    const SizedBox(width: 8),
                    _filterChip('active', 'Active', active),
                    const SizedBox(width: 8),
                    _filterChip('suspended', 'Suspended', suspended),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(Icons.people_outline, size: 44, color: scheme.outline),
                      const SizedBox(height: 8),
                      Text('No accounts here',
                          style: TextStyle(color: scheme.outline)),
                    ],
                  ),
                ),
              for (final a in shown) _accountCard(a, reload, scheme),
            ],
          ),
        );
      },
    );
  }

  Widget _accountCard(
      AccountInfo a, Future<void> Function() reload, ColorScheme scheme) {
    final title = a.displayName.isEmpty ? a.phone : a.displayName;
    final color = _roleColor(a.role);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Text(
                  title.characters.first.toUpperCase(),
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(a.phone,
                        style: TextStyle(color: scheme.outline, fontSize: 13)),
                  ],
                ),
              ),
              _pill(a.status, _statusColor(a.status)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _pill(a.role, color, icon: _roleIcon(a.role)),
              Text(
                'ID ${a.id}',
                style: TextStyle(color: scheme.outline, fontSize: 12),
              ),
              Text('·', style: TextStyle(color: scheme.outline)),
              Text(
                a.lastLoginAt == null
                    ? 'Never signed in'
                    : 'Active ${_ago(a.lastLoginAt!)}',
                style: TextStyle(color: scheme.outline, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (a.isPending)
                FilledButton.icon(
                  key: Key('admin_approve_${a.id}'),
                  onPressed: () => _act(reload, a.id, 'approve'),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Approve'),
                  style: FilledButton.styleFrom(backgroundColor: _green),
                ),
              if (a.status == 'suspended')
                OutlinedButton.icon(
                  key: Key('admin_reactivate_${a.id}'),
                  onPressed: () => _act(reload, a.id, 'reactivate'),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Reactivate'),
                )
              else
                OutlinedButton.icon(
                  key: Key('admin_suspend_${a.id}'),
                  onPressed: () => _confirmSuspend(reload, a),
                  icon: const Icon(Icons.block, size: 18),
                  label: const Text('Suspend'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _red,
                    side: BorderSide(color: _red.withValues(alpha: 0.4)),
                  ),
                ),
              PopupMenuButton<String>(
                key: Key('admin_role_${a.id}'),
                tooltip: 'Change role',
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                onSelected: (r) => _act(reload, a.id, 'set_role', role: r),
                itemBuilder: (_) => [
                  for (final r in const ['caregiver', 'clinical', 'admin'])
                    if (r != a.role)
                      PopupMenuItem(
                        value: r,
                        child: Row(children: [
                          Icon(_roleIcon(r), size: 18, color: _roleColor(r)),
                          const SizedBox(width: 10),
                          Text('Make $r'),
                        ]),
                      ),
                ],
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_horiz, size: 18),
                      SizedBox(width: 6),
                      Text('Role',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      Icon(Icons.arrow_drop_down, size: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- activity --

({IconData icon, Color color, String label}) _auditStyle(String action) {
  if (action.startsWith('login_ok')) {
    return (icon: Icons.login, color: _green, label: 'Signed in');
  }
  if (action == 'login_locked') {
    return (icon: Icons.lock_clock, color: _red, label: 'Account locked');
  }
  if (action.startsWith('login_failed') || action == 'login_unknown_phone') {
    return (icon: Icons.warning_amber_rounded, color: _amber, label: 'Failed sign-in');
  }
  if (action == 'login_blocked_suspended') {
    return (icon: Icons.block, color: _red, label: 'Suspended user blocked');
  }
  if (action == 'register_first_admin') {
    return (icon: Icons.verified_user_outlined, color: _blue, label: 'First admin created');
  }
  if (action.startsWith('register_bad_admin_code') ||
      action == 'register_admin_code_used_up') {
    return (icon: Icons.gpp_bad_outlined, color: _red, label: 'Admin code rejected');
  }
  if (action == 'register') {
    return (icon: Icons.person_add_alt_1_outlined, color: _blue, label: 'New account');
  }
  if (action == 'admin_denied') {
    return (icon: Icons.shield_outlined, color: _red, label: 'Admin access denied');
  }
  if (action.startsWith('admin_')) {
    final what = switch (action.substring(6)) {
      'approve' => 'Approved account',
      'suspend' => 'Suspended account',
      'reactivate' => 'Reactivated account',
      'set_role' => 'Changed role',
      final o => o,
    };
    return (icon: Icons.manage_accounts_outlined, color: const Color(0xFF6A1B9A), label: what);
  }
  if (action.startsWith('change_pin')) {
    return (
      icon: Icons.password,
      color: action.endsWith('failed') ? _amber : _blue,
      label: action.endsWith('failed') ? 'PIN change failed' : 'PIN changed',
    );
  }
  if (action == 'update_profile') {
    return (icon: Icons.edit_outlined, color: _blue, label: 'Profile updated');
  }
  return (icon: Icons.history, color: _blue, label: action);
}

class _AuditTab extends StatelessWidget {
  const _AuditTab({required this.api});
  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Loader<List<AuditEntry>>(
      load: api.adminAudit,
      builder: (context, entries, reload) {
        if (entries.isEmpty) {
          return Center(
              child: Text('Nothing logged yet.',
                  style: TextStyle(color: scheme.outline)));
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            itemCount: entries.length,
            itemBuilder: (_, i) {
              final e = entries[i];
              final s = _auditStyle(e.action);
              final meta = [
                if (e.actorId.isNotEmpty) 'by ${e.actorId}',
                if (e.target.isNotEmpty && e.target != e.actorId) e.target,
                if (e.detail.isNotEmpty) e.detail,
              ].join('  ·  ');
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: _cardDecoration(scheme),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: s.color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(s.icon, color: s.color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(s.label,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                              ),
                              Text(_ago(e.at),
                                  style: TextStyle(
                                      color: scheme.outline, fontSize: 12)),
                            ],
                          ),
                          if (meta.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(meta,
                                  style: TextStyle(
                                      color: scheme.outline, fontSize: 12.5)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------- overview --

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.api});
  final AccountApi api;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Loader<Map<dynamic, dynamic>>(
      load: api.adminStats,
      builder: (context, stats, reload) {
        final rows = (stats['accounts'] as List? ?? const [])
            .map((r) => r as Map)
            .toList();
        int total(bool Function(Map) test) => rows
            .where(test)
            .fold<int>(0, (s, r) => s + ((r['count'] as num?)?.toInt() ?? 0));

        Widget tile(String label, Object value, IconData icon, Color color) =>
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _cardDecoration(scheme),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$value',
                          style: const TextStyle(
                              fontSize: 28, fontWeight: FontWeight.w800)),
                      Text(label,
                          style: TextStyle(color: scheme.outline, fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
            );

        final tiles = [
          tile('Accounts', total((_) => true), Icons.people_alt_outlined, _blue),
          tile('Active this week', stats['active_last_7_days'] ?? 0,
              Icons.bolt_outlined, _green),
          tile('Waiting approval', total((r) => r['status'] == 'pending'),
              Icons.hourglass_top_rounded, _amber),
          tile('Suspended', total((r) => r['status'] == 'suspended'),
              Icons.block, _red),
          tile('Caregivers', total((r) => r['role'] == 'caregiver'),
              Icons.favorite_outline, const Color(0xFF00897B)),
          tile(
              'Clinicians',
              total((r) => r['role'] == 'clinical' && r['status'] == 'active'),
              Icons.medical_services_outlined,
              _blue),
          tile('Admins', total((r) => r['role'] == 'admin'),
              Icons.admin_panel_settings_outlined, const Color(0xFF6A1B9A)),
          tile('Devices (no account)', stats['devices'] ?? 0,
              Icons.devices_outlined, scheme.outline),
        ];

        return RefreshIndicator(
          onRefresh: reload,
          child: GridView.count(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: tiles,
          ),
        );
      },
    );
  }
}
