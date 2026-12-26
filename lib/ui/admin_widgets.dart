import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/account_api.dart';

// ---------------------------------------------------------------------------
// Formatting helpers
// ---------------------------------------------------------------------------

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _two(int n) => n.toString().padLeft(2, '0');

String fmtDate(int? ms) {
  if (ms == null || ms <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  return '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

String fmtDateTime(int? ms) {
  if (ms == null || ms <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  return '${fmtDate(ms)} ${_two(d.hour)}:${_two(d.minute)}';
}

String fmtTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  return '${_two(d.hour)}:${_two(d.minute)}';
}

/// A reporting-day index (days since 1970-01-01, Ethiopia time) as a date.
DateTime dayToDate(int day) =>
    DateTime.utc(1970, 1, 1).add(Duration(days: day));

String fmtDay(int day) {
  final d = dayToDate(day);
  return '${_months[d.month - 1]} ${d.day}';
}

String fmtPercent(num part, num whole) {
  if (whole <= 0) return '—';
  final p = part / whole * 100;
  return '${p.toStringAsFixed(p >= 10 || p == 0 ? 0 : 1)}%';
}

String fmtCompact(num n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 10000) return '${(n / 1000).toStringAsFixed(0)}k';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return n % 1 == 0 ? n.toInt().toString() : n.toStringAsFixed(1);
}

String ago(int? ms) {
  if (ms == null || ms <= 0) return 'Never';
  final diff = DateTime.now().millisecondsSinceEpoch - ms;
  if (diff < 60000) return 'Just now';
  if (diff < 3600000) return '${diff ~/ 60000} min ago';
  if (diff < 86400000) return '${diff ~/ 3600000} h ago';
  if (diff < 30 * 86400000) return '${diff ~/ 86400000} d ago';
  return fmtDate(ms);
}

int asInt(Object? v, [int def = 0]) => v is num ? v.toInt() : def;
int? asIntOrNull(Object? v) => v is num ? v.toInt() : null;
Map<String, dynamic> asMap(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry(k.toString(), val)) : const {};
List<Map<String, dynamic>> asMaps(Object? v) =>
    v is List ? [for (final e in v) asMap(e)] : const [];

const _actionLabels = {
  'register': 'New registration',
  'register_first_admin': 'First admin registered',
  'login_ok': 'Signed in',
  'login_failed': 'Failed sign-in',
  'login_locked': 'Account locked after failed sign-ins',
  'login_blocked_suspended': 'Suspended account tried to sign in',
  'login_unknown_phone': 'Sign-in with unknown phone',
  'trial_started': 'Trial started',
  'trial_expired': 'Trial expired',
  'subscription_purchased': 'Subscription purchased',
  'subscription_expired': 'Subscription expired',
  'admin_grant_pro': 'PRO granted by admin',
  'admin_extend': 'Subscription extended by admin',
  'admin_terminate': 'Subscription ended by admin',
  'admin_suspend': 'Account suspended',
  'admin_reactivate': 'Account reactivated',
  'admin_approve': 'Account approved',
  'admin_set_role': 'Role changed',
  'admin_delete': 'Account deleted',
  'admin_view_user': 'Admin viewed a profile',
  'admin_denied': 'Blocked admin access attempt',
  'device_removed': 'Device removed by the owner',
  'admin_device_removed': 'Device removed by admin',
  'change_pin': 'PIN changed',
  'change_pin_failed': 'PIN change failed',
  'update_profile': 'Profile updated',
  'register_bad_admin_code': 'Wrong admin setup code',
  'register_admin_code_used_up': 'Admin setup code reused',
};

String actionLabel(String action) =>
    _actionLabels[action] ?? action.replaceAll('_', ' ');

IconData actionIcon(String category) => switch (category) {
      'registration' => Icons.person_add_alt_1_outlined,
      'login' => Icons.login,
      'subscription' => Icons.workspace_premium_outlined,
      'security' => Icons.shield_outlined,
      'account' => Icons.manage_accounts_outlined,
      _ => Icons.history,
    };

// ---------------------------------------------------------------------------
// Colours
// ---------------------------------------------------------------------------

class AdminColors {
  static const pro = Color(0xFF6D4AE0);
  static const trial = Color(0xFFD97706);
  static const free = Color(0xFF64748B);
  static const good = Color(0xFF16A34A);
  static const warn = Color(0xFFD97706);
  static const bad = Color(0xFFDC2626);
  static const brand = Color(0xFF0F766E);
  static const line = Color(0xFFE7EAEE);
  static const surface = Color(0xFFF5F7FA);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);

  static Color tier(String t) => switch (t) {
        'pro' => pro,
        'trial' => trial,
        _ => free,
      };

  static Color status(String s) => switch (s) {
        'active' => good,
        'pending' => warn,
        _ => bad,
      };
}

// ---------------------------------------------------------------------------
// Data model
// ---------------------------------------------------------------------------

class PortalUser {
  PortalUser(this.json)
      : id = (json['id'] ?? '').toString(),
        name = (json['name'] ?? '').toString(),
        phone = (json['phone'] ?? '').toString(),
        role = (json['role'] ?? 'caregiver').toString(),
        status = (json['status'] ?? 'active').toString(),
        tier = (json['tier'] ?? 'free').toString(),
        locked = json['locked'] == true,
        online = json['online'] == true,
        createdAt = asInt(json['created_at']),
        lastLoginAt = asIntOrNull(json['last_login_at']),
        lastActiveAt = asIntOrNull(json['last_active_at']),
        sub = json['subscription'] is Map ? asMap(json['subscription']) : null;

  final Map<String, dynamic> json;
  final String id;
  final String name;
  final String phone;
  final String role;
  final String status;
  final String tier; // pro | trial | free
  final bool locked;
  final bool online;
  final int createdAt;
  final int? lastLoginAt;
  final int? lastActiveAt;
  final Map<String, dynamic>? sub;

  String get displayName => name.isEmpty ? id : name;
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    final a = parts.first.isEmpty ? '?' : String.fromCharCode(parts.first.runes.first);
    final b = parts.length > 1 && parts.last.isNotEmpty
        ? String.fromCharCode(parts.last.runes.first)
        : '';
    return (a + b).toUpperCase();
  }

  String get planName {
    final p = sub?['plan']?.toString() ?? '';
    return switch (p) {
      'pro_trial' => 'Free trial',
      'pro_monthly' => 'PRO monthly',
      'pro_yearly' => 'PRO yearly',
      _ => p,
    };
  }

  int? get subStartedAt => asIntOrNull(sub?['started_at']);
  int? get subExpiresAt => asIntOrNull(sub?['expires_at']);
  int get daysLeft => asInt(sub?['days_left']);
  String get payment => (sub?['payment'] ?? '').toString();

  String get activityLabel {
    if (online) return 'Online now';
    final at = lastActiveAt;
    if (at == null) return 'Never active';
    final days = (DateTime.now().millisecondsSinceEpoch - at) ~/ 86400000;
    if (days < 1) return 'Active today';
    if (days < 7) return 'Active this week';
    if (days < 30) return 'Active this month';
    return 'Inactive ${days}d';
  }
}

class AdminCounts {
  AdminCounts(Map<String, dynamic> j)
      : total = asInt(j['total']),
        activeAccounts = asInt(j['active_accounts']),
        active30d = asInt(j['active_30d']),
        pending = asInt(j['pending']),
        suspended = asInt(j['suspended']),
        locked = asInt(j['locked']),
        newToday = asInt(j['new_today']),
        newWeek = asInt(j['new_week']),
        newMonth = asInt(j['new_month']),
        online = asInt(j['online']),
        pro = asInt(j['pro']),
        trial = asInt(j['trial']),
        free = asInt(j['free']);

  final int total, activeAccounts, active30d, pending, suspended, locked;
  final int newToday, newWeek, newMonth, online, pro, trial, free;
}

class AdminNotice {
  AdminNotice(this.user, this.at);
  final PortalUser user;
  final int at;
}

// ---------------------------------------------------------------------------
// Live updates (polling). The backend runs on Cloudflare Workers + Postgres,
// which has no push channel, so the portal asks `/api/admin/live` every few
// seconds while it is open.
// ---------------------------------------------------------------------------

class AdminLive extends ChangeNotifier {
  AdminLive(this.api);

  final AccountApi api;
  Timer? _timer;
  bool _disposed = false;
  bool _busy = false;
  bool _first = true;
  int _since = 0;
  int _auditLatest = 0;
  final Set<String> _seen = {};

  bool enabled = true;
  Duration interval = const Duration(seconds: 10);
  AdminCounts? counts;

  /// Feedback messages nobody has opened yet (sidebar badge).
  int feedbackNew = 0;
  String? error;
  int? lastOkAt;
  int unread = 0;
  final List<AdminNotice> notices = [];

  /// Bumped when new users arrive / when anything was logged, so views can
  /// refresh themselves without a page reload.
  int usersTick = 0;
  int auditTick = 0;
  List<PortalUser> lastNewUsers = const [];

  /// Called on the UI thread for each newly registered account.
  void Function(PortalUser user)? onNewUser;

  void start() {
    _timer?.cancel();
    poll();
    _timer = Timer.periodic(interval, (_) {
      if (enabled) poll();
    });
  }

  void setEnabled(bool v) {
    enabled = v;
    if (v) poll();
    notifyListeners();
  }

  void setInterval(Duration d) {
    interval = d;
    start();
    notifyListeners();
  }

  void markRead() {
    if (unread == 0) return;
    unread = 0;
    notifyListeners();
  }

  Future<void> poll() async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      final r = await api.adminGet('/api/admin/live', query: {
        if (!_first) 'since': _since,
        'audit_after': _auditLatest,
      });
      if (_disposed) return;
      counts = AdminCounts(asMap(r['counts']));
      feedbackNew = asInt(r['feedback_new']);
      _since = asInt(r['now'], _since);
      final latest = asInt(r['audit_latest_id']);
      final changed = !_first && latest > _auditLatest;
      _auditLatest = latest;
      final fresh = <PortalUser>[];
      for (final u in asMaps(r['new_users'])) {
        final user = PortalUser(u);
        if (_seen.add(user.id) && !_first) fresh.add(user);
      }
      _first = false;
      error = null;
      lastOkAt = DateTime.now().millisecondsSinceEpoch;
      if (fresh.isNotEmpty) {
        lastNewUsers = fresh;
        usersTick++;
        for (final u in fresh) {
          notices.insert(0, AdminNotice(u, u.createdAt));
          unread++;
          onNewUser?.call(u);
        }
        if (notices.length > 30) notices.removeRange(30, notices.length);
      }
      if (changed || fresh.isNotEmpty) auditTick++;
      notifyListeners();
    } on AccountApiException catch (e) {
      error = e.message;
      if (!_disposed) notifyListeners();
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Small widgets
// ---------------------------------------------------------------------------

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminColors.line),
        boxShadow: const [
          BoxShadow(color: Color(0x0A101828), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title!,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: AdminColors.ink)),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(subtitle!,
                                style: const TextStyle(
                                    fontSize: 12.5, color: AdminColors.muted)),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.hint,
    this.color,
    this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final String? hint;
  final Color? color;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AdminColors.brand;
    return Semantics(
      label: '$label: $value',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AdminColors.line),
              boxShadow: const [
                BoxShadow(color: Color(0x0A101828), blurRadius: 8, offset: Offset(0, 2)),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AdminColors.muted)),
                      ),
                    ),
                    if (icon != null)
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(icon, size: 17, color: accent),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value,
                          maxLines: 1,
                          style: const TextStyle(
                              fontSize: 28,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: AdminColors.ink)),
                    ),
                    if (hint != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(hint!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, color: AdminColors.muted)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays out children in equal-width columns that adapt to the width.
class CardGrid extends StatelessWidget {
  const CardGrid({
    super.key,
    required this.children,
    this.minWidth = 190,
    this.height = 136,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double minWidth;
  final double height;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = math.max(1, ((c.maxWidth + spacing) / (minWidth + spacing)).floor());
      final w = (c.maxWidth - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final ch in children) SizedBox(width: w, height: height, child: ch)],
      );
    });
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon, this.dot = false});
  final String text;
  final Color color;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

String tierLabel(String t) => switch (t) {
      'pro' => 'PRO',
      'trial' => 'Trial',
      _ => 'Free',
    };

class TierPill extends StatelessWidget {
  const TierPill(this.tier, {super.key});
  final String tier;
  @override
  Widget build(BuildContext context) =>
      Pill(tierLabel(tier), color: AdminColors.tier(tier));
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.user, {super.key});
  final PortalUser user;
  @override
  Widget build(BuildContext context) {
    if (user.locked && user.status == 'active') {
      return const Pill('Locked', color: AdminColors.warn, dot: true);
    }
    final s = user.status;
    return Pill('${s[0].toUpperCase()}${s.substring(1)}',
        color: AdminColors.status(s), dot: true);
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.user, {super.key, this.size = 34});
  final PortalUser user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AdminColors.tier(user.tier);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: size / 2,
          backgroundColor: c.withValues(alpha: 0.12),
          child: Text(user.initials,
              style: TextStyle(
                  fontSize: size * 0.36, fontWeight: FontWeight.w700, color: c)),
        ),
        if (user.online)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: AdminColors.good,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 32, color: AdminColors.muted),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AdminColors.muted)),
            ],
          ),
        ),
      );
}

class ErrorState extends StatelessWidget {
  const ErrorState(this.message, {super.key, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AdminColors.bad, size: 32),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}

/// Loads once (and again on [reloadKey] changes or [AsyncPanelState.reload]),
/// showing loading / error / content. Background reloads keep the old data on
/// screen instead of flashing a spinner.
class AsyncPanel<T> extends StatefulWidget {
  const AsyncPanel({
    super.key,
    required this.load,
    required this.builder,
    this.reloadKey,
    this.minHeight = 160,
  });

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Object? reloadKey;
  final double minHeight;

  @override
  State<AsyncPanel<T>> createState() => AsyncPanelState<T>();
}

class AsyncPanelState<T> extends State<AsyncPanel<T>> {
  T? _data;
  String? _error;
  bool _loading = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(covariant AsyncPanel<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadKey != widget.reloadKey) reload();
  }

  Future<void> reload() async {
    final gen = ++_gen;
    if (_data == null && mounted) setState(() => _loading = true);
    try {
      final d = await widget.load();
      if (!mounted || gen != _gen) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final box = BoxConstraints(minHeight: widget.minHeight);
    if (_data == null && _loading) {
      return ConstrainedBox(
        constraints: box,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_data == null && _error != null) {
      return ConstrainedBox(
        constraints: box,
        child: ErrorState(_error!, onRetry: reload),
      );
    }
    return widget.builder(context, _data as T);
  }
}

class PagerBar extends StatelessWidget {
  const PagerBar({
    super.key,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.onPage,
  });

  final int page;
  final int pageSize;
  final int total;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final pages = math.max(1, (total / pageSize).ceil());
    final from = total == 0 ? 0 : (page - 1) * pageSize + 1;
    final to = math.min(total, page * pageSize);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text('$from–$to of $total',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AdminColors.muted, fontSize: 13)),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: page > 1 ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text('Page $page of $pages', style: const TextStyle(fontSize: 13)),
          IconButton(
            tooltip: 'Next page',
            onPressed: page < pages ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Charts (no extra packages: drawn with CustomPainter)
// ---------------------------------------------------------------------------

class ChartSeries {
  const ChartSeries(this.name, this.color, this.values);
  final String name;
  final Color color;
  final List<double> values;
}

enum ChartKind { line, bar }

class AdminChart extends StatefulWidget {
  const AdminChart({
    super.key,
    required this.labels,
    required this.series,
    this.kind = ChartKind.line,
    this.height = 220,
    this.percent = false,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final ChartKind kind;
  final double height;
  final bool percent;

  @override
  State<AdminChart> createState() => _AdminChartState();
}

class _AdminChartState extends State<AdminChart> {
  int? _hover;

  static const _left = 36.0;
  static const _bottom = 22.0;
  static const _top = 8.0;

  int? _indexAt(double dx, double width) {
    final n = widget.labels.length;
    if (n == 0) return null;
    final plotW = width - _left - 6;
    final step = plotW / n;
    final i = ((dx - _left) / step).floor();
    return i < 0 || i >= n ? null : i;
  }

  String _fmt(double v) =>
      widget.percent ? '${v.toStringAsFixed(0)}%' : fmtCompact(v);

  @override
  Widget build(BuildContext context) {
    final n = widget.labels.length;
    final allZero = widget.series.every((s) => s.values.every((v) => v == 0));
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: n == 0
          ? const EmptyState('No data in this range.')
          : LayoutBuilder(builder: (context, c) {
              final i = _hover;
              final step = (c.maxWidth - _left - 6) / n;
              Widget tooltip = const SizedBox.shrink();
              if (i != null) {
                final x = _left + step * (i + 0.5);
                final flip = x > c.maxWidth * 0.6;
                tooltip = Positioned(
                  left: flip ? null : x + 10,
                  right: flip ? c.maxWidth - x + 10 : null,
                  top: 4,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AdminColors.ink,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(widget.labels[i],
                              style: const TextStyle(color: Colors.white70, fontSize: 11)),
                          for (final s in widget.series)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                        color: s.color, shape: BoxShape.circle)),
                                Text('${s.name}: ${_fmt(s.values[i])}',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12)),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return MouseRegion(
                onHover: (e) => setState(() => _hover = _indexAt(e.localPosition.dx, c.maxWidth)),
                onExit: (_) => setState(() => _hover = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => setState(() => _hover = _indexAt(d.localPosition.dx, c.maxWidth)),
                  onHorizontalDragUpdate: (d) => setState(() => _hover = _indexAt(d.localPosition.dx, c.maxWidth)),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ChartPainter(
                            labels: widget.labels,
                            series: widget.series,
                            kind: widget.kind,
                            hover: i,
                            percent: widget.percent,
                          ),
                        ),
                      ),
                      if (allZero)
                        const Center(
                          child: Text('No activity recorded in this range',
                              style: TextStyle(color: AdminColors.muted, fontSize: 12)),
                        ),
                      tooltip,
                    ],
                  ),
                ),
              );
            }),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.labels,
    required this.series,
    required this.kind,
    required this.hover,
    required this.percent,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final ChartKind kind;
  final int? hover;
  final bool percent;

  @override
  void paint(Canvas canvas, Size size) {
    const left = _AdminChartState._left;
    const bottom = _AdminChartState._bottom;
    const top = _AdminChartState._top;
    final plot = Rect.fromLTWH(left, top, size.width - left - 6, size.height - top - bottom);
    final n = labels.length;
    var maxV = 0.0;
    for (final s in series) {
      for (final v in s.values) {
        maxV = math.max(maxV, v);
      }
    }
    if (percent) {
      maxV = 100;
    } else if (maxV <= 0) {
      maxV = 4;
    } else {
      final pow10 = math.pow(10, (math.log(maxV) / math.ln10).floor()).toDouble();
      final m = maxV / pow10;
      maxV = (m <= 1 ? 1 : m <= 2 ? 2 : m <= 5 ? 5 : 10) * pow10;
      if (maxV < 4) maxV = 4;
    }

    final grid = Paint()
      ..color = AdminColors.line
      ..strokeWidth = 1;
    for (var g = 0; g <= 4; g++) {
      final y = plot.bottom - plot.height * g / 4;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(canvas, percent ? '${(maxV * g / 4).round()}%' : fmtCompact(maxV * g / 4),
          Offset(plot.left - 6, y), align: _Align.right);
    }

    final step = plot.width / n;
    final every = math.max(1, (n / 7).ceil());
    for (var i = 0; i < n; i += every) {
      _text(canvas, labels[i], Offset(plot.left + step * (i + 0.5), plot.bottom + 12),
          align: _Align.center);
    }

    double yOf(double v) => plot.bottom - plot.height * (v / maxV).clamp(0, 1);

    if (kind == ChartKind.bar) {
      final s = series.first;
      final barW = math.max(2.0, step * 0.68);
      for (var i = 0; i < n; i++) {
        final x = plot.left + step * (i + 0.5);
        final p = Paint()
          ..color = s.color.withValues(alpha: hover == null || hover == i ? 1 : 0.45);
        final y = yOf(s.values[i]);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x - barW / 2, y, x + barW / 2, plot.bottom),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          p,
        );
      }
    } else {
      for (final s in series) {
        final path = Path();
        for (var i = 0; i < n; i++) {
          final pt = Offset(plot.left + step * (i + 0.5), yOf(s.values[i]));
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        if (series.length == 1 && n > 1) {
          final area = Path.from(path)
            ..lineTo(plot.left + step * (n - 0.5), plot.bottom)
            ..lineTo(plot.left + step * 0.5, plot.bottom)
            ..close();
          canvas.drawPath(
              area,
              Paint()
                ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [s.color.withValues(alpha: 0.18), s.color.withValues(alpha: 0.0)],
                ).createShader(plot));
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeJoin = StrokeJoin.round,
        );
        if (n <= 40) {
          for (var i = 0; i < n; i++) {
            canvas.drawCircle(Offset(plot.left + step * (i + 0.5), yOf(s.values[i])), 2.4,
                Paint()..color = s.color);
          }
        }
      }
    }

    final h = hover;
    if (h != null) {
      final x = plot.left + step * (h + 0.5);
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom),
          Paint()..color = AdminColors.muted.withValues(alpha: 0.5));
      if (kind == ChartKind.line) {
        for (final s in series) {
          final pt = Offset(x, yOf(s.values[h]));
          canvas.drawCircle(pt, 5, Paint()..color = Colors.white);
          canvas.drawCircle(pt, 4, Paint()..color = s.color);
        }
      }
    }
  }

  void _text(Canvas canvas, String t, Offset at, {required _Align align}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: const TextStyle(fontSize: 10.5, color: AdminColors.muted)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      _Align.right => at.dx - tp.width,
      _Align.center => at.dx - tp.width / 2,
    };
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.hover != hover || old.series != series || old.labels != labels;
}

enum _Align { right, center }

class DonutSlice {
  const DonutSlice(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
}

class AdminDonut extends StatelessWidget {
  const AdminDonut(
      {super.key, required this.slices, this.size = 150, this.unit = 'accounts'});
  final List<DonutSlice> slices;
  final double size;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (s, e) => s + e.value);
    return Wrap(
      spacing: 24,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _DonutPainter(slices, total),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$total',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  Text(unit,
                      style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
                ],
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in slices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Text('${s.label}  ',
                        style: const TextStyle(fontSize: 13)),
                    Text('${s.value} · ${fmtPercent(s.value, total)}',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.slices, this.total);
  final List<DonutSlice> slices;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = size.width * 0.16;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AdminColors.line;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final s in slices) {
      if (s.value <= 0) continue;
      final sweep = math.pi * 2 * s.value / total;
      canvas.drawArc(
        r,
        start,
        math.max(0.01, sweep - 0.02),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = s.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.slices != slices || old.total != total;
}

/// Dialog helper: asks for a yes/no confirmation.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AdminColors.bad)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

void toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AdminColors.bad : null,
      behavior: SnackBarBehavior.floating,
      width: 440,
    ));
}
