import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';
import 'feedback_view.dart';

/// Owner inbox for what users send from "Send Feedback" in the app.
///
/// Reads `/api/admin/feedback`; the server re-checks the admin role on every
/// call. Statuses: new (unread), read, resolved. The private note is never
/// shown to the sender.
class AdminFeedbackView extends StatefulWidget {
  const AdminFeedbackView({super.key, required this.api, required this.live});
  final AccountApi api;
  final AdminLive live;

  @override
  State<AdminFeedbackView> createState() => _AdminFeedbackViewState();
}

class _AdminFeedbackViewState extends State<AdminFeedbackView> {
  static const _pageSize = 25;
  final _search = TextEditingController();
  String _status = 'all';
  String _category = 'all';
  int _page = 1;
  int _gen = 0;
  int _seenNew = 0;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = const [];
  int _total = 0;
  Map<String, dynamic> _counts = const {};

  @override
  void initState() {
    super.initState();
    _seenNew = widget.live.feedbackNew;
    widget.live.addListener(_onLive);
    _load();
  }

  @override
  void dispose() {
    widget.live.removeListener(_onLive);
    _search.dispose();
    super.dispose();
  }

  /// A new message arrived while the page is open: refresh without a spinner.
  void _onLive() {
    final n = widget.live.feedbackNew;
    if (n == _seenNew) return;
    _seenNew = n;
    _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    final gen = ++_gen;
    if (!silent) setState(() => _loading = true);
    try {
      final r = await widget.api.adminGet('/api/admin/feedback', query: {
        if (_status != 'all') 'status': _status,
        if (_category != 'all') 'category': _category,
        'q': _search.text.trim(),
        'page': _page - 1,
      });
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = asMaps(r['items']);
        _total = asInt(r['total']);
        _counts = asMap(r['counts']);
        _error = null;
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        if (!silent || _items.isEmpty) _error = e.message;
        _loading = false;
      });
    }
  }

  void _filter(void Function() change) {
    setState(() {
      change();
      _page = 1;
    });
    _load();
  }

  Future<void> _update(Map<String, dynamic> item, {String? status, String? note}) async {
    try {
      await widget.api.adminPost('/api/admin/feedback/${item['id']}', {
        'action': 'update',
        if (status != null) 'status': status,
        if (note != null) 'note': note,
      });
      await _load(silent: true);
      await widget.live.poll(); // refresh the sidebar badge now
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _editNote(Map<String, dynamic> item) async {
    final c = TextEditingController(text: (item['admin_note'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Private note'),
        content: SizedBox(
          width: 420,
          child: TextField(
            key: const Key('admin_feedback_note'),
            controller: c,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: const InputDecoration(
                hintText: 'Only you can see this note.', border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final text = c.text.trim();
    c.dispose();
    if (ok == true) await _update(item, note: text);
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final yes = await confirmDialog(context,
        title: 'Delete this feedback?',
        message: 'It is removed permanently and cannot be recovered.',
        confirmLabel: 'Delete',
        destructive: true);
    if (!yes) return;
    try {
      await widget.api.adminPost('/api/admin/feedback/${item['id']}', {'action': 'delete'});
      if (mounted) toast(context, 'Feedback deleted');
      await _load(silent: true);
      await widget.live.poll();
    } on AccountApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  static Color _statusColor(String s) => switch (s) {
        'new' => AdminColors.warn,
        'resolved' => AdminColors.good,
        _ => AdminColors.muted,
      };

  static String _roleLabel(String kind, String role) {
    if (kind == 'device') return 'Device (no account)';
    return switch (role) {
      'admin' => 'Admin',
      'clinical' || 'org_admin' => 'Clinic admin',
      'org_caregiver' => 'Clinic caregiver',
      _ => 'Caregiver',
    };
  }

  Widget _stars(int rating) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 16, color: i <= rating ? const Color(0xFFF5A524) : AdminColors.line),
      ]);

  Widget _card(Map<String, dynamic> f) {
    final id = f['id'];
    final status = (f['status'] ?? 'new').toString();
    final sender = asMap(f['sender']);
    final kind = (sender['kind'] ?? '').toString();
    final name = (sender['name'] ?? '').toString();
    final who = name.isNotEmpty ? name : (sender['id'] ?? 'Unknown').toString();
    final category = (f['category'] ?? '').toString();
    final rating = asIntOrNull(f['rating']);
    final note = (f['admin_note'] ?? '').toString();
    final version = (f['app_version'] ?? '').toString();
    final details = [
      _roleLabel(kind, (sender['role'] ?? '').toString()),
      if ((sender['phone'] ?? '').toString().isNotEmpty) '${sender['phone']}',
      if (version.isNotEmpty) 'v$version',
      fmtDateTime(asInt(f['created_at'])),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        key: Key('admin_feedback_$id'),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(who, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            Pill(feedbackCategoryLabel(category),
                color: category == 'problem' ? AdminColors.bad : AdminColors.brand,
                icon: feedbackCategoryIcon(category)),
            Pill(status[0].toUpperCase() + status.substring(1),
                color: _statusColor(status), dot: true),
            if (rating != null) _stars(rating),
          ]),
          const SizedBox(height: 3),
          Text(details, style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          SelectableText((f['message'] ?? '').toString(),
              style: const TextStyle(fontSize: 14.5, height: 1.4)),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F4F8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('Note: $note',
                  style: const TextStyle(fontSize: 13, color: AdminColors.muted)),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (status != 'read')
              OutlinedButton.icon(
                key: Key('admin_feedback_${id}_read'),
                onPressed: () => _update(f, status: 'read'),
                icon: const Icon(Icons.drafts_outlined, size: 18),
                label: const Text('Mark read'),
              ),
            if (status != 'resolved')
              FilledButton.icon(
                key: Key('admin_feedback_${id}_resolve'),
                onPressed: () => _update(f, status: 'resolved'),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Resolve'),
              )
            else
              OutlinedButton.icon(
                key: Key('admin_feedback_${id}_reopen'),
                onPressed: () => _update(f, status: 'new'),
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Reopen'),
              ),
            OutlinedButton.icon(
              key: Key('admin_feedback_${id}_note'),
              onPressed: () => _editNote(f),
              icon: const Icon(Icons.edit_note, size: 18),
              label: Text(note.isEmpty ? 'Add note' : 'Edit note'),
            ),
            TextButton.icon(
              key: Key('admin_feedback_${id}_delete'),
              onPressed: () => _delete(f),
              style: TextButton.styleFrom(foregroundColor: AdminColors.bad),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete'),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _filters() {
    int c(String k) => asInt(_counts[k]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SegmentTabs(
        selected: _status,
        onSelected: (s) => _filter(() => _status = s),
        items: [
          SegmentItem('all', 'All', count: c('all')),
          SegmentItem('new', 'New', count: c('new')),
          SegmentItem('read', 'Read', count: c('read')),
          SegmentItem('resolved', 'Resolved', count: c('resolved')),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 300,
          height: 40,
          child: TextField(
            key: const Key('admin_feedback_search'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _filter(() {}),
            decoration: InputDecoration(
              hintText: 'Search messages and names',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _search.clear();
                        _filter(() {});
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AdminColors.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AdminColors.line),
              ),
            ),
          ),
        ),
        FilterMenu<String>(
          label: 'Type',
          icon: Icons.label_outline,
          value: _category,
          defaultValue: 'all',
          options: {
            'all': 'Any',
            for (final c in feedbackCategories) c.id: c.label,
          },
          onChanged: (v) => _filter(() => _category = v),
        ),
        SquareIconButton(
          icon: Icons.refresh,
          tooltip: 'Refresh',
          onPressed: () => _load(),
        ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final fresh = asInt(_counts['new']);
    final avg = _counts['average_rating'];
    final subtitle = _counts.isEmpty
        ? 'What users send from the app.'
        : [
            fresh == 0 ? 'No unread messages' : '$fresh unread',
            if (avg is num) 'average rating ${avg.toStringAsFixed(1)} / 5 from ${asInt(_counts['rated'])}',
          ].join(' · ');
    return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
      PageHeader(title: 'Feedback', subtitle: subtitle),
      _filters(),
      const SizedBox(height: 16),
      if (_loading && _items.isEmpty)
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null && _items.isEmpty)
        ErrorState(_error!, onRetry: _load)
      else if (_items.isEmpty)
        const Panel(
          child: EmptyState('No feedback here yet.', icon: Icons.forum_outlined),
        )
      else ...[
        for (final f in _items) _card(f),
        PagerBar(
          page: _page,
          pageSize: _pageSize,
          total: _total,
          onPage: (p) {
            setState(() => _page = p);
            _load();
          },
        ),
      ],
    ]);
  }
}
