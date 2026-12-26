import 'dart:async';

import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

/// User management table. [tab] is 'all', 'pro', 'trial' or 'free'.
class AdminUsersView extends StatefulWidget {
  const AdminUsersView({
    super.key,
    required this.api,
    required this.live,
    required this.tab,
    this.onNavigate,
  });

  final AccountApi api;
  final AdminLive live;
  final String tab;
  final ValueChanged<String>? onNavigate;

  @override
  State<AdminUsersView> createState() => _AdminUsersViewState();
}

class _AdminUsersViewState extends State<AdminUsersView> {
  static const _pageSize = 25;

  List<PortalUser> _users = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  String? _error;
  int _gen = 0;

  String _query = '';
  String _status = '';
  String _role = '';
  String _sort = 'created';
  DateTimeRange? _range;
  Timer? _debounce;

  final _search = TextEditingController();
  final Set<String> _fresh = {};
  int _usersTick = 0;
  int _auditTick = 0;
  int _missedNew = 0;

  bool get _filtered =>
      _query.isNotEmpty || _status.isNotEmpty || _role.isNotEmpty || _range != null;

  @override
  void initState() {
    super.initState();
    _usersTick = widget.live.usersTick;
    _auditTick = widget.live.auditTick;
    widget.live.addListener(_onLive);
    _load();
  }

  @override
  void dispose() {
    widget.live.removeListener(_onLive);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _queryParams => {
        'tab': widget.tab,
        'q': _query,
        'status': _status,
        'role': _role,
        'sort': _sort,
        'page': _page,
        'page_size': _pageSize,
        if (_range != null) 'from': _range!.start.millisecondsSinceEpoch,
        if (_range != null)
          'to': _range!.end.add(const Duration(days: 1)).millisecondsSinceEpoch,
      };

  Future<void> _load({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) setState(() => _loading = true);
    try {
      final r = await widget.api.adminGet('/api/admin/users', query: _queryParams);
      if (!mounted || gen != _gen) return;
      setState(() {
        _users = [for (final u in asMaps(r['users'])) PortalUser(u)];
        _total = asInt(r['total']);
        _error = null;
        _loading = false;
        _missedNew = 0;
      });
    } on AccountApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        if (!silent || _users.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  void _onLive() {
    final live = widget.live;
    final newUsers = live.usersTick != _usersTick;
    final audit = live.auditTick != _auditTick;
    _usersTick = live.usersTick;
    _auditTick = live.auditTick;
    if (!newUsers && !audit) return;
    if (newUsers) {
      final fresh = [
        for (final u in live.lastNewUsers)
          if (widget.tab == 'all' || u.tier == widget.tab) u
      ];
      final canInsert = _page == 1 && !_filtered && _sort == 'created';
      if (canInsert && fresh.isNotEmpty) {
        // Show new registrations immediately, newest first, then let the
        // silent reload below make the table authoritative.
        setState(() {
          final known = _users.map((u) => u.id).toSet();
          final add = fresh.where((u) => !known.contains(u.id)).toList().reversed.toList();
          _users = [...add, ..._users].take(_pageSize).toList();
          _total += add.length;
          _fresh.addAll(add.map((u) => u.id));
        });
        Timer(const Duration(seconds: 8), () {
          if (mounted) setState(_fresh.clear);
        });
      } else if (fresh.isNotEmpty) {
        setState(() => _missedNew += fresh.length);
        return;
      }
    }
    _load(silent: true);
  }

  void _setFilter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
    });
    _load();
  }

  void _clearFilters() => _setFilter(() {
        _query = '';
        _search.clear();
        _status = '';
        _role = '';
        _range = null;
      });

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now,
      initialDateRange: _range,
    );
    if (r != null) _setFilter(() => _range = r);
  }

  Future<void> _open(PortalUser u) async {
    await showDialog<void>(
      context: context,
      builder: (_) => UserDetailDialog(
          api: widget.api, userId: u.id, onChanged: () => _load(silent: true)),
    );
    if (mounted) _load(silent: true);
  }

  String get _title => switch (widget.tab) {
        'pro' => 'PRO users',
        'trial' => 'Trial users',
        'free' => 'Free users',
        _ => 'Users',
      };

  String get _subtitle => switch (widget.tab) {
        'pro' => 'Accounts with an active paid subscription.',
        'trial' => 'Accounts on a free trial recorded on the server.',
        'free' => 'Accounts with no active plan, including expired ones.',
        _ => 'Everyone who has registered, with their plan and activity.',
      };

  @override
  Widget build(BuildContext context) {
    final counts = widget.live.counts;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: _title,
            subtitle: _subtitle,
            actions: [
              if (widget.onNavigate != null)
                SegmentTabs(
                  selected: widget.tab == 'all' ? 'users' : widget.tab,
                  onSelected: widget.onNavigate!,
                  items: [
                    SegmentItem('users', 'All', count: counts?.total),
                    SegmentItem('pro', 'Pro', count: counts?.pro),
                    SegmentItem('trial', 'Trial', count: counts?.trial),
                    SegmentItem('free', 'Free', count: counts?.free),
                  ],
                ),
            ],
          ),
          if (counts != null && counts.pending > 0 && _status != 'pending')
            AttentionBanner(
              bannerKey: const Key('admin_pending_banner'),
              message: '${counts.pending} account(s) waiting for approval',
              actionLabel: 'Review',
              onAction: () => _setFilter(() => _status = 'pending'),
            ),
          _filters(),
          const SizedBox(height: 14),
          if (_missedNew > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.fiber_new, size: 18),
                  label: Text('$_missedNew new user(s) registered — show'),
                  onPressed: () => _setFilter(() {
                    _query = '';
                    _search.clear();
                    _status = '';
                    _role = '';
                    _range = null;
                    _sort = 'created';
                  }),
                ),
              ),
            ),
          Expanded(child: _table()),
        ],
      ),
    );
  }

  Widget _filters() {
    final sortOptions = <String, String>{
      'created': 'Newest',
      'created_asc': 'Oldest',
      'name': 'Name A–Z',
      'active': 'Last active',
      if (widget.tab == 'pro' || widget.tab == 'trial') 'expires': 'Expiring soon',
    };
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 320,
          height: 40,
          child: TextField(
            key: const Key('admin_user_search'),
            controller: _search,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, size: 19),
              hintText: 'Search name, phone or ID',
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AdminColors.line)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AdminColors.line)),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 17),
                      onPressed: () {
                        _search.clear();
                        _setFilter(() => _query = '');
                      },
                    ),
            ),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), () {
                if (mounted && v.trim() != _query) _setFilter(() => _query = v.trim());
              });
            },
          ),
        ),
        FilterMenu<String>(
          label: 'Status',
          icon: Icons.flag_outlined,
          value: _status,
          defaultValue: '',
          options: const {
            '': 'Any',
            'active': 'Active',
            'pending': 'Pending',
            'suspended': 'Suspended',
          },
          onChanged: (v) => _setFilter(() => _status = v),
        ),
        FilterMenu<String>(
          label: 'Role',
          icon: Icons.badge_outlined,
          value: _role,
          defaultValue: '',
          options: const {
            '': 'Any',
            'caregiver': 'Caregiver',
            'clinical': 'Clinical',
            'admin': 'Admin',
          },
          onChanged: (v) => _setFilter(() => _role = v),
        ),
        FilterMenu<String>(
          label: 'Sort',
          icon: Icons.swap_vert,
          value: sortOptions.containsKey(_sort) ? _sort : 'created',
          defaultValue: 'created',
          options: sortOptions,
          onChanged: (v) => _setFilter(() => _sort = v),
        ),
        ToolbarButton(
          icon: Icons.date_range,
          active: _range != null,
          label: _range == null
              ? 'Registered: any date'
              : '${fmtDate(_range!.start.millisecondsSinceEpoch)} – ${fmtDate(_range!.end.millisecondsSinceEpoch)}',
          onPressed: _pickRange,
        ),
        if (_filtered)
          TextButton.icon(
            onPressed: _clearFilters,
            icon: const Icon(Icons.filter_alt_off, size: 18),
            label: const Text('Clear'),
          ),
        SquareIconButton(icon: Icons.refresh, tooltip: 'Refresh', onPressed: _load),
      ],
    );
  }

  Widget _table() {
    if (_loading && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _users.isEmpty) {
      return ErrorState(_error!, onRetry: _load);
    }
    return Panel(
      padding: EdgeInsets.zero,
      child: Expanded(
        child: Column(
          children: [
            Expanded(
              child: _users.isEmpty
                  ? EmptyState(_filtered
                      ? 'No users match these filters.'
                      : 'No users in this category yet.')
                  : LayoutBuilder(builder: (context, c) {
                      return ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                        child: SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: c.maxWidth),
                              child: _dataTable(),
                            ),
                          ),
                        ),
                      );
                    }),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 6),
              child: PagerBar(
                page: _page,
                pageSize: _pageSize,
                total: _total,
                onPage: (p) {
                  setState(() => _page = p);
                  _load();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  DataCell _userCell(PortalUser u) => DataCell(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(u, size: 38),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(u.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              const SizedBox(height: 1),
              Text('${u.phone} · ${u.role}',
                  style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
            ],
          ),
        ],
      ));

  Widget _dataTable() {
    final tab = widget.tab;
    String col(PortalUser u, String what) => switch (what) {
          'registered' => fmtDate(u.createdAt),
          'active' => ago(u.lastActiveAt),
          'started' => fmtDate(u.subStartedAt),
          'expires' => fmtDate(u.subExpiresAt),
          'left' => '${u.daysLeft} day${u.daysLeft == 1 ? '' : 's'}',
          _ => '',
        };
    const cell = TextStyle(fontSize: 13.5, color: AdminColors.ink);
    final cols = <(String, DataCell Function(PortalUser))>[
      ('User', _userCell),
      if (tab == 'all' || tab == 'pro')
        ('Plan', (u) => DataCell(Row(children: [
              TierPill(u.tier),
              if (u.tier != 'free') ...[
                const SizedBox(width: 8),
                Text(u.planName, style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
              ],
            ]))),
      ('Status', (u) => DataCell(StatusPill(u))),
      if (tab == 'all' || tab == 'free')
        ('Registered', (u) => DataCell(Text(col(u, 'registered'), style: cell))),
      if (tab == 'pro') ('Started', (u) => DataCell(Text(col(u, 'started'), style: cell))),
      if (tab == 'pro') ('Expires', (u) => DataCell(Text(col(u, 'expires'), style: cell))),
      if (tab == 'pro')
        ('Payment', (u) => DataCell(Text(switch (u.payment) {
              'admin_grant' => 'Granted by admin',
              'reference_recorded' => 'Reference recorded',
              _ => '—',
            }, style: cell))),
      if (tab == 'trial')
        ('Trial started', (u) => DataCell(Text(col(u, 'started'), style: cell))),
      if (tab == 'trial')
        ('Trial expires', (u) => DataCell(Text(col(u, 'expires'), style: cell))),
      if (tab == 'trial')
        ('Days left', (u) => DataCell(Text(col(u, 'left'),
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: u.daysLeft <= 3 ? AdminColors.warn : AdminColors.ink)))),
      if (tab == 'trial')
        ('Trial status', (u) => DataCell(Pill(u.daysLeft <= 3 ? 'Ending soon' : 'Active',
            dot: true, color: u.daysLeft <= 3 ? AdminColors.warn : AdminColors.good))),
      ('Last active', (u) => DataCell(Text(col(u, 'active'), style: cell))),
      if (tab == 'all')
        ('Activity', (u) => DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
              if (u.online)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.circle, size: 8, color: AdminColors.good),
                ),
              Text(u.activityLabel,
                  style: TextStyle(
                      fontSize: 13.5,
                      color: u.online ? AdminColors.good : AdminColors.muted,
                      fontWeight: u.online ? FontWeight.w600 : FontWeight.w400)),
            ]))),
      if (tab == 'free')
        ('Note', (u) => DataCell(Text(
            u.sub == null ? 'Never subscribed' : 'Previous: ${u.planName} (${u.sub!['status']})',
            style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)))),
      ('', (u) => const DataCell(Icon(Icons.chevron_right, color: AdminColors.muted))),
    ];
    return DataTable(
      showCheckboxColumn: false,
      dataRowMinHeight: 64,
      dataRowMaxHeight: 68,
      headingRowHeight: 44,
      columnSpacing: 32,
      horizontalMargin: 20,
      dividerThickness: 0.7,
      headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
      headingTextStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AdminColors.muted),
      columns: [for (final c in cols) DataColumn(label: Text(c.$1.toUpperCase()))],
      rows: [
        for (final u in _users)
          DataRow(
            key: ValueKey(u.id),
            color: WidgetStateProperty.resolveWith((states) {
              if (_fresh.contains(u.id)) return const Color(0xFFE7F7EE);
              if (states.contains(WidgetState.hovered)) return const Color(0xFFF4F7FA);
              return null;
            }),
            onSelectChanged: (_) => _open(u),
            cells: [for (final c in cols) c.$2(u)],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// User detail dialog
// ---------------------------------------------------------------------------

class UserDetailDialog extends StatefulWidget {
  const UserDetailDialog({
    super.key,
    required this.api,
    required this.userId,
    this.onChanged,
  });

  final AccountApi api;
  final String userId;
  final VoidCallback? onChanged;

  @override
  State<UserDetailDialog> createState() => _UserDetailDialogState();
}

class _UserDetailDialogState extends State<UserDetailDialog> {
  final _panel = GlobalKey<AsyncPanelState<Map<dynamic, dynamic>>>();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      await action();
      widget.onChanged?.call();
      if (mounted && done != null) toast(context, done);
      await _panel.currentState?.reload();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _account(PortalUser u, String action, {String? role, String? done}) =>
      _run(() async {
        await widget.api.adminAction(u.id, action, role: role);
      }, done: done);

  Future<void> _sub(PortalUser u, Map<String, dynamic> body, String done) =>
      _run(() async {
        await widget.api.adminPost('/api/admin/users/${u.id}/subscription', body);
      }, done: done);

  Future<void> _removeDevice(PortalUser u, Map<String, dynamic> d) async {
    if (!await confirmDialog(context,
        title: 'Remove ${d['name']}?',
        message: 'It is signed out and loses PRO when it next goes online. '
            'Talking keeps working on it.',
        confirmLabel: 'Remove',
        destructive: true)) {
      return;
    }
    await _run(() async {
      await widget.api.adminPost('/api/admin/users/${u.id}/devices/${d['id']}/remove', {});
    }, done: 'Device removed.');
  }

  Future<void> _grant(PortalUser u) async {
    var plan = 'pro_monthly';
    final days = TextEditingController(text: '30');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Grant PRO'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: plan,
                decoration: const InputDecoration(labelText: 'Plan'),
                items: const [
                  DropdownMenuItem(value: 'pro_monthly', child: Text('PRO monthly')),
                  DropdownMenuItem(value: 'pro_yearly', child: Text('PRO yearly')),
                ],
                onChanged: (v) => set(() {
                  plan = v ?? plan;
                  days.text = plan == 'pro_yearly' ? '365' : '30';
                }),
              ),
              TextField(
                controller: days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Days of access (1–3650)'),
              ),
              const SizedBox(height: 8),
              const Text(
                'No payment is recorded. The grant is logged in the audit log under your account.',
                style: TextStyle(fontSize: 12, color: AdminColors.muted),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Grant')),
          ],
        ),
      ),
    );
    final d = int.tryParse(days.text.trim());
    days.dispose();
    if (ok != true || !mounted) return;
    if (d == null || d < 1 || d > 3650) {
      toast(context, 'Enter a number of days between 1 and 3650.', error: true);
      return;
    }
    await _sub(u, {'action': 'grant_pro', 'plan': plan, 'days': d}, 'PRO granted.');
  }

  Future<void> _extend(PortalUser u) async {
    final days = TextEditingController(text: '7');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(u.tier == 'trial' ? 'Extend trial' : 'Extend subscription'),
        content: TextField(
          controller: days,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Extra days (1–365)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Extend')),
        ],
      ),
    );
    final d = int.tryParse(days.text.trim());
    days.dispose();
    if (ok != true || !mounted) return;
    if (d == null || d < 1 || d > 365) {
      toast(context, 'Enter a number of days between 1 and 365.', error: true);
      return;
    }
    await _sub(u, {'action': 'extend', 'days': d}, 'Extended by $d day(s).');
  }

  Future<void> _terminate(PortalUser u) async {
    final what = u.tier == 'trial' ? 'trial' : 'PRO subscription';
    if (!await confirmDialog(context,
        title: 'End $what now?',
        message:
            '${u.displayName} loses PRO access immediately. This is recorded in the audit log.',
        confirmLabel: 'End $what',
        destructive: true)) {
      return;
    }
    await _sub(u, {'action': 'terminate'}, 'Ended.');
  }

  Future<void> _delete(PortalUser u) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Delete this account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${u.displayName} (${u.id}) will be removed and can no longer sign in. '
                  'Subscription and audit records are kept. This cannot be undone.'),
              const SizedBox(height: 12),
              TextField(
                key: const Key('admin_delete_confirm_field'),
                controller: c,
                autofocus: true,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(labelText: 'Type ${u.id} to confirm'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AdminColors.bad),
              onPressed: c.text.trim() == u.id ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Delete account'),
            ),
          ],
        ),
      ),
    );
    final typed = c.text.trim();
    c.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.adminPost('/api/admin/users/${u.id}/delete', {'confirm': typed});
      widget.onChanged?.call();
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'Account deleted.');
      }
    } on AccountApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Dialog(
      backgroundColor: AdminColors.surface,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 860, maxHeight: size.height - 48),
        child: Stack(
          children: [
            AsyncPanel<Map<dynamic, dynamic>>(
              key: _panel,
              minHeight: 300,
              load: () => widget.api.adminGet('/api/admin/users/${widget.userId}'),
              builder: (context, data) => _content(context, data),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            if (_busy)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x66FFFFFF),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 130,
                child: Text(k, style: const TextStyle(color: AdminColors.muted, fontSize: 13))),
            Expanded(child: SelectableText(v, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      );

  Widget _content(BuildContext context, Map<dynamic, dynamic> data) {
    final u = PortalUser(asMap(data['user']));
    final stats = asMap(data['stats']);
    final usage = stats['usage'] is Map ? asMap(stats['usage']) : null;
    final history = asMaps(data['history']);
    final trialHistory = history.where((h) => h['plan'] == 'pro_trial').toList();
    final subHistory = history.where((h) => h['plan'] != 'pro_trial').toList();
    final activity = asMaps(data['activity']);
    final devices = asMaps(data['devices']);
    final isPending = u.status == 'pending';
    final suspended = u.status == 'suspended';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 40),
            child: Row(
              children: [
                Avatar(u, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.displayName,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        TierPill(u.tier),
                        StatusPill(u),
                        Pill(u.role, color: AdminColors.muted),
                        if (u.online) const Pill('Online now', color: AdminColors.good, icon: Icons.circle),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Account actions',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (!u.role.startsWith('org_') && u.role != 'admin')
                FilledButton.icon(
                  key: Key('admin_grant_pro_${u.id}'),
                  onPressed: () => _grant(u),
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: const Text('Grant PRO'),
                ),
              if (isPending)
                FilledButton.icon(
                  key: Key('admin_approve_${u.id}'),
                  onPressed: () => _account(u, 'approve', done: 'Account approved.'),
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                ),
              if (suspended)
                OutlinedButton.icon(
                  key: Key('admin_reactivate_${u.id}'),
                  onPressed: () => _account(u, 'reactivate', done: 'Account reactivated.'),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Reactivate'),
                )
              else
                OutlinedButton.icon(
                  key: Key('admin_suspend_${u.id}'),
                  onPressed: () async {
                    if (await confirmDialog(context,
                        title: 'Suspend ${u.displayName}?',
                        message:
                            'They are signed out and cannot sign in until you reactivate the account.',
                        confirmLabel: 'Suspend',
                        destructive: true)) {
                      await _account(u, 'suspend', done: 'Account suspended.');
                    }
                  },
                  icon: const Icon(Icons.block),
                  label: const Text('Suspend'),
                ),
              PopupMenuButton<String>(
                key: Key('admin_role_${u.id}'),
                tooltip: 'Change role',
                onSelected: (r) async {
                  if (await confirmDialog(context,
                      title: 'Change role to $r?',
                      message: r == 'admin'
                          ? 'Admins can see and manage every account.'
                          : 'This changes what ${u.displayName} can access.',
                      confirmLabel: 'Change role')) {
                    await _account(u, 'set_role', role: r, done: 'Role changed to $r.');
                  }
                },
                itemBuilder: (_) => [
                  for (final r in const ['caregiver', 'clinical', 'admin'])
                    if (r != u.role) PopupMenuItem(value: r, child: Text('Make $r')),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.badge_outlined, size: 18),
                    SizedBox(width: 6),
                    Text('Change role'),
                    Icon(Icons.arrow_drop_down),
                  ]),
                ),
              ),
              OutlinedButton.icon(
                key: Key('admin_delete_${u.id}'),
                style: OutlinedButton.styleFrom(foregroundColor: AdminColors.bad),
                onPressed: () => _delete(u),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete account'),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 640;
            final personal = Panel(
              title: 'Personal information',
              child: Column(children: [
                _kv('Full name', u.displayName),
                _kv('Phone', u.phone),
                _kv('Account ID', u.id),
                _kv('Role', u.role),
                _kv('Registered', fmtDateTime(u.createdAt)),
                _kv('Last login', fmtDateTime(u.lastLoginAt)),
                _kv('Last activity', fmtDateTime(u.lastActiveAt)),
              ]),
            );
            final engagement = Panel(
              title: 'Usage & activity',
              subtitle: 'Counted from sign-ins and tracked active days.',
              child: Column(children: [
                _kv('Sessions (sign-ins)', '${asInt(stats['sessions'])}'),
                _kv('Failed sign-ins', '${asInt(stats['failed_logins'])}'),
                _kv('Active days', '${asInt(stats['active_days'])}'),
                _kv('First tracked day', fmtDate(asIntOrNull(stats['first_active_day']))),
                _kv('Last tracked day', fmtDate(asIntOrNull(stats['last_active_day']))),
                if (usage != null) ...[
                  const Divider(height: 20),
                  _kv('Custom words', _n(usage['custom_words'])),
                  _kv('Categories', _n(usage['categories'])),
                  _kv('Favorites', _n(usage['favorites'])),
                  _kv('Folders', _n(usage['folders'])),
                  _kv('Shared items', _n(usage['shared_items'])),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('No device data is linked to this account.',
                        style: TextStyle(fontSize: 12, color: AdminColors.muted)),
                  ),
              ]),
            );
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: personal),
                      const SizedBox(width: 12),
                      Expanded(child: engagement),
                    ],
                  )
                : Column(children: [personal, const SizedBox(height: 12), engagement]);
          }),
          if (data['device_limit'] != null && u.role != 'admin' && !u.role.startsWith('org_')) ...[
            const SizedBox(height: 12),
            Panel(
              title: 'PRO devices',
              subtitle: 'PRO works on ${data['device_limit']} devices per account.',
              child: devices.isEmpty
                  ? const Text('No device has used PRO on this account yet.')
                  : Column(children: [
                      for (final d in devices)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.devices_outlined),
                          title: Text('${d['name']}'),
                          subtitle: Text('Added ${fmtDate(asIntOrNull(d['first_seen_at']))}'
                              ' · last used ${fmtDateTime(asIntOrNull(d['last_seen_at']))}'),
                          trailing: OutlinedButton(
                            key: Key('admin_device_remove_${d['id']}'),
                            style: OutlinedButton.styleFrom(foregroundColor: AdminColors.bad),
                            onPressed: () => _removeDevice(u, d),
                            child: const Text('Remove'),
                          ),
                        ),
                    ]),
            ),
          ],
          const SizedBox(height: 12),
          Panel(
            title: 'Subscription',
            subtitle: 'Current plan and what you can change.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (u.sub == null)
                  const Text('This user has never started a trial or subscription.')
                else ...[
                  _kv('Plan', u.planName),
                  _kv('Status', u.tier == 'free' ? 'Not active (${u.sub!['status']})' : 'Active'),
                  _kv('Started', fmtDateTime(u.subStartedAt)),
                  _kv(u.tier == 'free' ? 'Ended' : 'Expires', fmtDateTime(u.subExpiresAt)),
                  if (u.tier != 'free') _kv('Days remaining', '${u.daysLeft}'),
                  if (u.tier == 'pro')
                    _kv(
                        'Payment',
                        u.payment == 'admin_grant'
                            ? 'Granted by an admin (no payment)'
                            : 'Payment reference recorded by the app (not independently verified)'),
                ],
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonalIcon(
                    key: const Key('admin_grant_pro_btn'),
                    onPressed: () => _grant(u),
                    icon: const Icon(Icons.workspace_premium_outlined),
                    label: const Text('Grant PRO'),
                  ),
                  if (u.sub != null)
                    OutlinedButton.icon(
                      key: const Key('admin_extend_btn'),
                      onPressed: () => _extend(u),
                      icon: const Icon(Icons.update),
                      label: Text(u.tier == 'trial' ? 'Extend trial' : 'Extend'),
                    ),
                  if (u.tier != 'free')
                    OutlinedButton.icon(
                      key: const Key('admin_terminate_btn'),
                      style: OutlinedButton.styleFrom(foregroundColor: AdminColors.bad),
                      onPressed: () => _terminate(u),
                      icon: const Icon(Icons.event_busy),
                      label: Text(u.tier == 'trial' ? 'End trial' : 'End subscription'),
                    ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 640;
            final a = Panel(
              title: 'Subscription history',
              child: _historyList(subHistory, 'No paid subscriptions recorded.'),
            );
            final b = Panel(
              title: 'Trial history',
              child: _historyList(trialHistory, 'No trials recorded.'),
            );
            return wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: a),
                    const SizedBox(width: 12),
                    Expanded(child: b),
                  ])
                : Column(children: [a, const SizedBox(height: 12), b]);
          }),
          const SizedBox(height: 12),
          Panel(
            title: 'Activity history',
            subtitle: 'Sign-ins and administrative changes involving this account.',
            child: activity.isEmpty
                ? const Text('Nothing logged yet.')
                : Column(children: [
                    for (final e in activity.take(40))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(actionLabel('${e['action']}')),
                        subtitle: Text([
                          fmtDateTime(asIntOrNull(e['at'])),
                          if ('${e['actor_id']}'.isNotEmpty && e['actor_id'] != u.id) 'by admin ${e['actor_id']}',
                          if ('${e['detail']}'.isNotEmpty) '${e['detail']}',
                        ].join(' · ')),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }

  String _n(Object? v) => v is num ? '${v.toInt()}' : '—';

  Widget _historyList(List<Map<String, dynamic>> rows, String empty) {
    if (rows.isEmpty) {
      return Text(empty, style: const TextStyle(color: AdminColors.muted));
    }
    String plan(String p) => switch (p) {
          'pro_trial' => 'Free trial',
          'pro_monthly' => 'PRO monthly',
          'pro_yearly' => 'PRO yearly',
          _ => p,
        };
    String event(String e) => switch (e) {
          'started' => 'Started',
          'purchased' => 'Purchased / renewed',
          'baseline' => 'Existing record',
          'modified' => 'Changed',
          _ => e,
        };
    return Column(children: [
      for (final h in rows.take(30))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('${plan('${h['plan']}')} · ${event('${h['event']}')}${h['by_admin'] == true ? ' (admin)' : ''}'),
          subtitle: Text(
              '${fmtDateTime(asIntOrNull(h['at']))} · until ${fmtDate(asIntOrNull(h['expires_at']))} · ${h['status']}'
              '${asInt(h['amount_birr']) > 0 ? ' · ${asInt(h['amount_birr'])} Birr' : ''}'),
        ),
    ]);
  }
}
