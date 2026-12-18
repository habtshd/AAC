import 'dart:async';

import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

Color categoryColor(String category, String action) {
  if (action == 'admin_delete' ||
      action == 'admin_suspend' ||
      action == 'admin_denied' ||
      (action.startsWith('login_') && action != 'login_ok')) {
    return AdminColors.bad;
  }
  return switch (category) {
    'registration' => AdminColors.good,
    'login' => const Color(0xFF2563EB),
    'subscription' => AdminColors.pro,
    'security' => AdminColors.bad,
    'account' => AdminColors.brand,
    _ => AdminColors.free,
  };
}

/// One audit / activity entry, shown with who did it and to whom.
class ActivityTile extends StatelessWidget {
  const ActivityTile(this.entry, {super.key, this.timeOnly = false});
  final Map<String, dynamic> entry;

  /// Show just the clock time (used under a day heading).
  final bool timeOnly;

  @override
  Widget build(BuildContext context) {
    final action = '${entry['action']}';
    final actor = _who(entry['actor_name'], entry['actor_id']);
    final target = _who(entry['target_name'], entry['target']);
    final detail = '${entry['detail'] ?? ''}';
    final category = '${entry['category'] ?? ''}';
    final at = asIntOrNull(entry['at']);
    final color = categoryColor(category, action);
    final who = [
      if (actor.isNotEmpty) 'By $actor',
      if (target.isNotEmpty && target != actor) 'On $target',
    ].join('  ·  ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(actionIcon(category), size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(actionLabel(action),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                if (who.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(who,
                        style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
                  ),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail,
                        style: const TextStyle(fontSize: 12.5, color: AdminColors.muted)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: fmtDateTime(at),
            child: Text(at == null ? '' : (timeOnly ? fmtTime(at) : ago(at)),
                style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
          ),
        ],
      ),
    );
  }

  static String _who(Object? name, Object? id) {
    final n = '${name ?? ''}'.trim();
    final i = '${id ?? ''}'.trim();
    if (n.isNotEmpty) return i.isEmpty ? n : '$n ($i)';
    return i;
  }
}

class AdminActivityView extends StatefulWidget {
  const AdminActivityView({super.key, required this.api, required this.live});

  final AccountApi api;
  final AdminLive live;

  @override
  State<AdminActivityView> createState() => _AdminActivityViewState();
}

class _AdminActivityViewState extends State<AdminActivityView> {
  static const _pageSize = 30;
  static const _categories = [
    SegmentItem('all', 'All'),
    SegmentItem('registration', 'Registrations'),
    SegmentItem('login', 'Sign-ins'),
    SegmentItem('subscription', 'Subscriptions'),
    SegmentItem('account', 'Account changes'),
    SegmentItem('admin', 'Admin actions'),
    SegmentItem('security', 'Security'),
  ];

  String _category = 'all';
  String _query = '';
  int _page = 1;
  int _total = 0;
  List<Map<String, dynamic>> _entries = const [];
  bool _loading = true;
  String? _error;
  int _gen = 0;
  int _auditTick = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _auditTick = widget.live.auditTick;
    widget.live.addListener(_onLive);
    _load();
  }

  @override
  void dispose() {
    widget.live.removeListener(_onLive);
    _debounce?.cancel();
    super.dispose();
  }

  void _onLive() {
    if (widget.live.auditTick != _auditTick) {
      _auditTick = widget.live.auditTick;
      if (_page == 1) _load(silent: true);
    }
  }

  Future<void> _load({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) setState(() => _loading = true);
    try {
      final r = await widget.api.adminGet('/api/admin/activity', query: {
        'category': _category,
        'q': _query,
        'page': _page,
        'page_size': _pageSize,
      });
      if (!mounted || gen != _gen) return;
      setState(() {
        _entries = asMaps(r['entries']);
        _total = asInt(r['total']);
        _error = null;
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        if (!silent || _entries.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  String _dayHeading(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return fmtDate(ms);
  }

  Widget _list() {
    final rows = <Widget>[];
    String? lastDay;
    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final at = asIntOrNull(e['at']) ?? 0;
      final day = _dayHeading(at);
      if (day != lastDay) {
        lastDay = day;
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(16, rows.isEmpty ? 6 : 18, 16, 6),
          child: Text(day.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: AdminColors.muted)),
        ));
      }
      rows.add(ActivityTile(e, timeOnly: true));
    }
    return ListView(children: rows);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Activity logs',
            subtitle: 'Registrations, sign-ins, subscription changes and every admin action.',
            actions: [
              SquareIconButton(icon: Icons.refresh, tooltip: 'Refresh', onPressed: _load),
            ],
          ),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentTabs(
                items: _categories,
                selected: _category,
                onSelected: (id) {
                  setState(() {
                    _category = id;
                    _page = 1;
                  });
                  _load();
                },
              ),
              SizedBox(
                width: 260,
                height: 40,
                child: TextField(
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.search, size: 19),
                    hintText: 'Search activity',
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AdminColors.line)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AdminColors.line)),
                  ),
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 350), () {
                      if (!mounted || v.trim() == _query) return;
                      setState(() {
                        _query = v.trim();
                        _page = 1;
                      });
                      _load();
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Panel(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: _loading && _entries.isEmpty
                          ? const Center(child: CircularProgressIndicator())
                          : _error != null && _entries.isEmpty
                              ? ErrorState(_error!, onRetry: _load)
                              : _entries.isEmpty
                                  ? const EmptyState('No activity matches this filter.')
                                  : _list(),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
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
            ),
          ),
        ],
      ),
    );
  }
}
